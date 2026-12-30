import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import ChatControllerInteraction
import ChatPresentationInterfaceState
import ChatSendMessageActionUI
import LegacyComponents
import LegacyMediaPickerUI
import PresentationDataUtils
import ChatMediaSend
import ChatMediaEditorScreen
import TelegramPresentationData
import TextFormat
import TelegramUIPreferences
import SGSimpleSettings
import MediaEditor
import SGPhotoPicker

/// The messages come from the input field, which is emptied before they are laid out in the chat, not after.
struct SGPreparedMediaSendOptions {
    var repeatPeriod: Int32?
}

/// The photos and videos of the message being written in a chat: picked in the system picker in place of the keyboard,
/// shown in the input field, edited in the app's media editor and sent with the field's text as their caption.
final class SGPhotoComposer {
    enum SendMode: Equatable {
        case media
        case highQualityMedia
        case ungroupedMedia
        case files(convertsHeic: Bool)

        var isFiles: Bool {
            if case .files = self {
                return true
            }
            return false
        }
    }

    struct SendOptions {
        var silentPosting: Bool
        var scheduleTime: Int32?
        var repeatPeriod: Int32?
        var effect: ChatSendMessageEffect?
        var mode: SendMode = .media
        /// Called once the messages are on their way.
        var completion: (() -> Void)?
    }

    /// The most that can be sold together.
    static let paidSelectionLimit = 10

    private(set) weak var controller: ChatControllerImpl?
    let context: AccountContext

    private(set) var draft = SGPhotoDraft()
    private var draftKey: SGPhotoDraft.Key?
    var attachments: SGPhotoAttachments {
        return self.draft.attachments
    }
    private var session: ChatMediaEditorCaptureSession {
        return self.draft.session
    }
    private var strip: SGAttachmentStripView?
    private weak var editor: ChatMediaEditorScreen?

    private(set) var picker: SGPhotoPickerInputNode?
    /// The process of the picker outlives the picker itself.
    private(set) static var isPickerProcessStarted = false

    /// Send was pressed while some of the files were still being copied out of the picker.
    private var pendingSend: SendOptions? {
        didSet {
            self.updateRetainedController()
        }
    }
    private var sendAttempt = 0
    private(set) var isSending = false {
        didSet {
            self.updateRetainedController()
        }
    }
    /// The chat may be left before the message is ready, which is sent all the same.
    private var retainedController: ChatControllerImpl?
    /// The rest of the message is sent after the photos.
    private var isSendingRest = false
    /// Taken from the field when it is emptied.
    private var flyingTiles: [String: SGFlyingTileView] = [:]
    private let sendDisposable = MetaDisposable()

    init(controller: ChatControllerImpl) {
        self.controller = controller
        self.context = controller.context

        self.draftKey = SGPhotoComposer.draftKey(controller: controller, threadId: controller.chatLocation.threadId)
        self.draft = SGPhotoDraft.take(for: self.draftKey, owner: self)

        let strip = SGAttachmentStripView(attachments: self.attachments, remove: { [weak self] id in
            self?.remove(ids: [id])
        }, open: { [weak self] id in
            self?.openEditor(id: id)
        }, openMenu: { [weak self] id, sourceView in
            return self?.openTileMenu(id: id, sourceView: sourceView)
        }, reordered: { [weak self] in
            guard let self else {
                return
            }
            self.picker?.reorder(ids: self.attachments.items.map(\.id))
        })
        self.strip = strip
        controller.chatDisplayNode.textInputPanelNode?.sgAttachmentStrip = strip

        self.draftTaken()
    }

    deinit {
        self.sendDisposable.dispose()
    }

    // MARK: Draft

    static func draftKey(controller: ChatControllerImpl, threadId: Int64?) -> SGPhotoDraft.Key? {
        guard let peerId = controller.chatLocation.peerId else {
            return nil
        }
        return SGPhotoDraft.Key(accountId: controller.context.account.peerId, peerId: peerId, threadId: threadId, isScheduled: controller.presentationInterfaceState.subject == .scheduledMessages)
    }

    private func draftTaken() {
        self.strip?.attachments = self.attachments
        self.attachments.updated = { [weak self] in
            self?.attachmentsUpdated()
        }
        if !self.attachments.items.isEmpty {
            // What was still being copied when the chat was closed may be ready by now.
            self.attachmentsUpdated()
        }
    }

    /// Another topic is opened in the same chat screen. `takesItems` is for a topic that was made for this very message.
    func openThread(threadId: Int64?, takesItems: Bool) {
        guard let controller = self.controller else {
            return
        }
        let key = SGPhotoComposer.draftKey(controller: controller, threadId: threadId)
        if takesItems {
            self.draft.release(movedFrom: self.draftKey)
            self.draftKey = key
            self.draft.keep(for: key)
            return
        }

        // It would go to the topic that is open by the time it is ready.
        self.sendDisposable.set(nil)
        self.isSending = false
        self.pendingSend = nil

        let previous = self.draft
        previous.leave()
        self.draftKey = key
        self.draft = SGPhotoDraft.take(for: key, owner: self)
        guard !previous.attachments.items.isEmpty || !self.draft.attachments.items.isEmpty else {
            self.draftTaken()
            return
        }
        if let picker = self.picker {
            // Its selection is that of the other topic.
            picker.detach()
            self.picker = nil
            let _ = self.preparePicker(content: picker.content)
        }
        self.draftTaken()
        controller.requestLayout(transition: .animated(duration: 0.4, curve: .spring))
    }

    // MARK: Picker

    private var selectionLimit: Int {
        return self.draft.price != nil ? SGPhotoComposer.paidSelectionLimit : SGPhotoPickerInputNode.selectionLimit
    }

    /// Before it is known what can be sent here: a picker of something else is replaced when it is opened.
    func preparePickerAhead() {
        if self.picker == nil, self.controller?.presentationInterfaceState.interfaceState.editMessage == nil {
            let _ = self.preparePicker(content: [.photos, .videos])
        }
    }

    /// False when there is no picker to show: nothing it offers can be sent here, or the system is too old.
    func preparePicker(content: SGPhotoPickerInputNode.Content) -> Bool {
        guard !content.isEmpty, let controller = self.controller else {
            return false
        }
        if self.picker?.content != content {
            self.picker?.detach()
            self.picker = SGPhotoPickerInputNode(parentController: controller, content: content, selected: self.attachments.items.map(\.id), selectionLimit: self.selectionLimit)
            self.picker?.selectionUpdated = { [weak self] selection in
                self?.attachments.update(selection: selection)
            }
            if let layout = controller.validLayout {
                SGPhotoComposer.isPickerProcessStarted = true
                self.picker?.load(size: CGSize(width: layout.size.width, height: layout.standardInputHeight), leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
            }
        }
        return self.picker != nil
    }

    private func attachmentsUpdated() {
        let ids = Set(self.attachments.items.map(\.id))
        for item in self.session.items where !ids.contains(item.uniqueId) {
            self.draft.reset(item.uniqueId)
        }
        if self.attachments.items.isEmpty {
            self.draft.isCaptionAbove = false
            self.setPrice(nil)
        }
        self.draft.keep(for: self.draftKey)
        if self.session.items.isEmpty {
            self.session.editingContext?.setHighQualityPhoto(chatMediaSendInitialHighQualityPhoto() || SGSimpleSettings.shared.sendLargePhotos)
        }
        var isLoading = false
        for item in self.attachments.items {
            switch item.state {
            case .loading:
                isLoading = true
            case let .ready(file):
                if !self.session.contains(uniqueId: item.id) {
                    let dimensions = PixelDimensions(file.dimensions)
                    let content: ChatMediaEditorCapturedContent = item.isVideo ? .video(path: file.path, dimensions: dimensions, duration: file.duration, mirror: false) : .image(path: file.path, dimensions: dimensions)
                    self.session.add(ChatMediaEditorCapturedItem(uniqueId: item.id, content: content, thumbnail: item.thumbnail))
                }
            case .failed:
                break
            }
        }
        // Those of an item that has just got ready, too.
        self.updateMarks()
        if self.isSending {
            // With the message, which the chat lays out next.
            self.controller?.chatDisplayNode.textInputPanelNode?.updateHeight(true)
        } else {
            self.controller?.requestLayout(transition: .animated(duration: 0.4, curve: .spring))
        }

        if let pendingSend = self.pendingSend, !isLoading {
            self.pendingSend = nil
            let _ = self.send(pendingSend)
        }
    }

    func remove(ids: [String]) {
        // Not the message that was to be sent any more.
        self.pendingSend = nil
        self.attachments.remove(ids: ids)
        self.picker?.deselect(ids: ids)
    }

    // MARK: Options

    func updateMarks() {
        var marks: [String: SGPhotoAttachments.Marks] = [:]
        let strings = self.context.sharedContext.currentPresentationData.with { $0 }.strings
        for item in self.attachments.items {
            var value = SGPhotoAttachments.Marks()
            value.hasSpoiler = self.draft.hasSpoiler(item.id)
            value.timer = self.draft.timer(item.id).flatMap { timer in
                return timer == viewOnceTimeout ? .viewOnce : .interval(shortTimeIntervalString(strings: strings, value: timer))
            }
            value.isLive = self.draft.livePhotoMode(item) != .off
            value.price = self.draft.price
            marks[item.id] = value
        }
        self.attachments.setMarks(marks)
    }

    func setPrice(_ price: Int64?) {
        let price = price.flatMap { $0 > 0 ? $0 : nil }
        guard self.draft.price != price else {
            return
        }
        self.draft.price = price
        self.picker?.update(selectionLimit: self.selectionLimit)
        self.updateMarks()
    }

    // MARK: Editing

    private func openEditor(id: String) {
        guard let controller = self.controller, self.editor == nil, !self.isSending, let editingContext = self.session.editingContext else {
            return
        }
        // In the order they are picked and sent.
        let items = self.attachments.items.compactMap { attachment -> ChatMediaEditorItem? in
            guard let item = self.session.editorItem(uniqueId: attachment.id) else {
                return nil
            }
            var editorItem = ChatMediaEditorItem(uniqueId: item.uniqueId, source: item.source, isAnimation: attachment.isAnimation, isMirrored: item.isMirrored, thumbnail: item.thumbnail)
            editorItem.sgIsLivePhoto = attachment.isLivePhoto
            return editorItem
        }
        guard let index = items.firstIndex(where: { $0.uniqueId == id }) else {
            return
        }
        // Where the tile is seen now, for as long as the field is on its way down with the keyboard.
        var openedFrom: UIView?
        if case .text = controller.presentationInterfaceState.inputMode {
            openedFrom = self.strip?.transitionView(id: id)
            // The keyboard would stay over the editor, which must be laid out without it from the start.
            controller.chatDisplayNode.dismissInput()
            controller.view.window?.layoutIfNeeded()
        }
        let resolver = self.session.makeResolver()
        var gallery = ChatMediaEditorGalleryConfiguration(
            doneButton: chatMediaEditorGalleryDoneButton(isScheduledMessages: false, isActionButtonDone: true),
            hasSendMenu: false,
            hasCoverButton: chatMediaGalleryHasCoverButton(peer: controller.presentationInterfaceState.renderedPeer?.peer.flatMap(EnginePeer.init), accountPeerId: self.context.account.peerId),
            covers: ChatMediaEditorLegacyCoverAdapter(editingContext: editingContext, resolver: resolver),
            editCover: { [weak controller] dimensions, completion, dismissed in
                controller?.presentAttachmentCoverEditor(dimensions: dimensions, inOverlay: true, completion: completion, dismissed: dismissed)
            },
            hasLivePhotoButton: chatMediaGalleryHasLivePhotoButton(peerId: controller.chatLocation.peerId),
            livePhotos: ChatMediaEditorLegacyLivePhotoAdapter(editingContext: editingContext, resolver: resolver),
            sendWhenOnlineAvailable: .single(false),
            sendInProgress: .single(false),
            keepsDeselectedItems: true,
            immediateThumbnail: self.attachments.items.first(where: { $0.id == id })?.thumbnail,
            transitionHostView: {
                return nil
            },
            transitionView: { [weak self] id in
                if let view = openedFrom {
                    openedFrom = nil
                    return view
                }
                return self?.strip?.transitionView(id: id)
            },
            updateHiddenMedia: { [weak self] id in
                self?.strip?.hiddenId = id
                if id == nil {
                    self?.updateMarks()
                }
            },
            finishedTransitionIn: {
            },
            willTransitionOut: { [weak self] in
                self?.updateMarks()
            },
            send: { [weak self] _, _, _, _ in
                // The check: the edits are kept by now, and the message is sent from the chat.
                self?.editor?.dismissGallery()
                return true
            },
            dismissAll: {
            }
        )
        gallery.sgCaptionIsWrittenInChat = true
        let editor = ChatMediaEditorScreen(
            context: self.context,
            itemsSource: ChatMediaEditorListSource(items: items),
            initialIndex: index,
            store: self.session.store,
            selection: nil,
            captions: SGPhotoComposerCaptions(base: ChatMediaEditorLegacyCaptionAdapter(editingContext: editingContext, resolver: resolver), thumbnailUpdated: { [weak self] image, id in
                self?.attachments.setEditedThumbnail(image, id: id)
            }),
            recipientName: nil,
            getCaptionPanelView: {
                // The caption is written in the chat's own field.
                return nil
            },
            hasSilentPosting: false,
            hasSchedule: false,
            reminder: false,
            presentSchedulePicker: { _ in
            },
            gallery: gallery,
            sgCanShowTelescope: self.context.currentAppConfiguration.with { $0 }.sgWebSettings.global.canShowTelescope,
            sgCanSendTelescope: self.context.currentAppConfiguration.with { $0 }.sgWebSettings.user.canSendTelescope,
            sgHasPaidMedia: { [weak self] _ in
                return self?.draft.price != nil
            },
            completion: { _, _, _, _ in
            }
        )
        self.editor = editor
        controller.present(editor, in: .window(.root))
    }

    // MARK: Sending

    /// False when nothing is picked and the text is to be sent as usual.
    func send(_ options: SendOptions) -> Bool {
        guard let controller = self.controller, !self.attachments.items.isEmpty, !self.isSendingRest else {
            return false
        }
        let state = controller.presentationInterfaceState
        guard state.interfaceState.editMessage == nil else {
            return false
        }
        if self.isSending {
            return true
        }
        if state.slowmodeState != nil, state.subject != .scheduledMessages, options.scheduleTime == nil {
            if let rect = controller.chatDisplayNode.frameForInputActionButton() {
                controller.interfaceInteraction?.displaySlowmodeTooltip(controller.chatDisplayNode.view, rect)
            }
            return true
        }
        if self.attachments.items.contains(where: { $0.isLoading }) {
            self.pendingSend = options
            return true
        }
        let inputText = state.interfaceState.effectiveInputState.inputText
        let text = expandedInputStateAttributedString(inputText)
        if let file = self.lockedPremiumEmoji(in: text) {
            self.presentLockedPremiumEmoji(file)
            return true
        }
        // What could not be read stays in the field, marked.
        let peerId = controller.chatLocation.peerId ?? self.context.account.peerId
        let context = self.context
        let ids: [String]
        let itemsSignal: Signal<[ChatMediaSendItem], NoError>
        var livePhotoFiles: [String: SGPhotoAttachments.File] = [:]
        if case let .files(convertsHeic) = options.mode {
            let files = self.files(peerId: peerId)
            ids = files.map(\.item.id)
            itemsSignal = sgPhotoFileSendItems(context: context, files: files, convertsHeic: convertsHeic)
        } else {
            let items = self.attachments.items.compactMap { self.sendItem($0, peerId: peerId) }
            ids = items.map(\.uniqueId)
            itemsSignal = .single(items)
            for attachment in self.attachments.items where attachment.isLivePhoto {
                if case let .ready(file) = attachment.state {
                    livePhotoFiles[attachment.id] = file
                }
            }
        }
        guard !ids.isEmpty else {
            self.presentUnavailable()
            return true
        }

        let isCaption = text.length != 0 && text.length <= Int(self.context.userLimits.maxCaptionLength)
        let forceHd = options.mode == .highQualityMedia || self.session.editingContext?.isHighQualityPhoto() ?? false
        // The picker needs no access to the library, so sending does not ask for it either.
        let canSaveToLibrary = chatMediaSendPhotoLibraryHasFullAccess() && !options.mode.isFiles
        let isSecretChat = peerId.namespace == Namespaces.Peer.SecretChat
        let renderer = SGPhotoRenderer(base: ChatMediaSendDefaultRenderer(context: context), files: livePhotoFiles)

        self.isSending = true
        let hasOutcome = Atomic<Bool>(value: false)
        self.sendDisposable.set((context.sharedContext.accountManager.transaction { transaction -> Bool in
            let settings = transaction.getSharedData(ApplicationSpecificSharedDataKeys.generatedMediaStoreSettings)?.get(GeneratedMediaStoreSettings.self) ?? GeneratedMediaStoreSettings.defaultSettings
            return canSaveToLibrary && chatMediaSendSavesEditedPhotos(saveEditedPhotos: settings.storeEditedPhotos, isSecretChat: isSecretChat, isPasteboard: false)
        }
        |> mapToSignal { savesEditedPhotos -> Signal<ChatMediaSendEvent, NoError> in
            let global = ChatMediaSendGlobalOptions(grouping: options.mode != .ungroupedMedia, forcedCaption: isCaption ? text : nil, forceHd: forceHd, saveEditedPhotosToCameraRoll: savesEditedPhotos)
            return itemsSignal
            |> mapToSignal { items in
                return chatMediaSendMessages(context: context, items: items, global: global, renderer: renderer)
            }
        }
        |> deliverOnMainQueue).startStrict(next: { [weak self] event in
            guard let self, case let .outcome(outcome) = event else {
                return
            }
            let _ = hasOutcome.swap(true)
            self.enqueue(outcome, ids: ids, options: options, caption: isCaption ? inputText : nil)
        }, completed: { [weak self] in
            if !hasOutcome.with({ $0 }) {
                self?.isSending = false
            }
        }))
        return true
    }

    private func sendItem(_ attachment: SGPhotoAttachments.Item, peerId: EnginePeer.Id) -> ChatMediaSendItem? {
        guard var item = self.session.sendItem(uniqueId: attachment.id, peerId: peerId) else {
            return nil
        }
        // One for all of the items, also in the draft of a chat that is opened again.
        item.options.price = self.draft.price
        let livePhotoMode = chatMediaSendEffectiveLivePhotoMode(resolved: self.draft.livePhotoMode(attachment), hasAnimatedPainting: item.options.hasAnimatedPainting)
        if livePhotoMode != .off, case let .ready(file) = attachment.state {
            item.source = .livePhoto(identifier: attachment.id, pixelSize: file.dimensions, mode: livePhotoMode)
            // Without any, the still would be read from the photo library.
            item.values = item.values ?? chatMediaEditorValues(peerId: peerId, originalDimensions: PixelDimensions(file.dimensions), qualityPreset: .compressedVeryHigh)
            item.options.livePhotoLoopOrBounce = livePhotoMode.isLoopOrBounce
            item.options.isLivePhoto = livePhotoMode == .live
        }
        if attachment.isAnimation, case let .ready(file) = attachment.state {
            // As a GIF from the app's own photo picker: a looped video without sound, and the only one left out of the
            // album. A muted item would leave everything out of it.
            let values = item.values ?? chatMediaEditorValues(peerId: peerId, originalDimensions: PixelDimensions(file.dimensions), qualityPreset: .animation)
            item.values = values.withUpdatedQualityPreset(.animation).withUpdatedVideoIsMuted(true)
            item.options.isMuted = false
            item.options.excludedFromGrouping = true
        }
        return item
    }

    private func files(peerId: EnginePeer.Id) -> [SGPhotoFile] {
        return self.attachments.items.compactMap { item in
            guard case let .ready(file) = item.state else {
                return nil
            }
            let isEdited = mediaPickerChatMediaSendEditedValues(store: self.session.store, uniqueId: item.id) != nil
            return SGPhotoFile(item: item, file: file, editedItem: isEdited ? self.session.sendItem(uniqueId: item.id, peerId: peerId) : nil)
        }
    }

    var hasHeicFiles: Bool {
        return self.files(peerId: self.context.account.peerId).contains(where: \.isHeic)
    }

    private func enqueue(_ outcome: ChatMediaSendOutcome, ids: [String], options: SendOptions, caption: NSAttributedString?) {
        guard let controller = self.controller, !outcome.messages.isEmpty else {
            chatMediaSendDiscardCameraRollImages(outcome.cameraRollImagePaths)
            self.presentUnavailable()
            self.isSending = false
            return
        }
        let dropped = Set(outcome.droppedUniqueIds)
        let sent = ids.filter { !dropped.contains($0) }

        self.sendAttempt += 1
        let attempt = self.sendAttempt
        var isCompleted = false
        let parameters = ChatSendMessageActionSheetController.SendParameters(effect: options.effect.flatMap { ChatSendMessageActionSheetController.SendParameters.Effect(id: $0.id) }, textIsAboveMedia: self.draft.isCaptionAbove && caption != nil && !options.mode.isFiles)
        // The chat may be showing another topic by the time they are sent.
        let draft = self.draft
        let draftKey = self.draftKey
        let messages = outcome.messages.map { message in
            return LegacyAssetPickerEnqueueMessage(message: message.message, uniqueId: message.uniqueId, isFile: message.isFile || options.mode.isFiles)
        }
        controller.enqueuePreparedMediaMessages(
            .single(messages),
            count: Int32(messages.count),
            silentPosting: options.silentPosting,
            scheduleTime: options.scheduleTime,
            replyToSubject: nil,
            parameters: parameters,
            getAnimatedTransitionSource: { [weak self] id in
                return self?.flyingTiles.removeValue(forKey: id)
            },
            sgOptions: SGPreparedMediaSendOptions(repeatPeriod: options.repeatPeriod),
            completion: { [weak self] in
                // It is called twice for some of the scheduled messages.
                guard let self, !isCompleted else {
                    return
                }
                isCompleted = true
                chatMediaSendSaveToCameraRoll(paths: outcome.cameraRollImagePaths)
                guard self.draft === draft else {
                    draft.attachments.remove(ids: sent, keeping: options.mode.isFiles ? .all : .videos)
                    draft.keep(for: draftKey)
                    return
                }
                self.isSending = true
                for id in sent {
                    self.flyingTiles[id] = self.strip?.flyingTile(id: id)
                }
                self.strip?.isLeaving = sent.count == self.attachments.items.count
                // What was written since is kept.
                if let caption, let controller = self.controller, controller.presentationInterfaceState.interfaceState.effectiveInputState.inputText == caption {
                    // Before the tiles go, for the caret to stay at the bottom of the shrinking field.
                    controller.clearInputText()
                }
                // A video or a file is read while it is being uploaded.
                self.attachments.remove(ids: sent, keeping: options.mode.isFiles ? .all : .videos)
                self.strip?.isLeaving = false
                self.picker?.deselect(ids: sent)

                Queue.mainQueue().justDispatch {
                    self.flyingTiles.removeAll()
                    self.sendRest(options: options, hasText: caption == nil)
                    options.completion?()
                    self.isSending = false
                }
            }
        )
        // The chat may refuse the messages or the user the price of them, and neither is reported.
        Queue.mainQueue().after(1.5) { [weak self] in
            guard let self, self.sendAttempt == attempt else {
                return
            }
            self.isSending = false
        }
    }

    /// A text too long for a caption and the messages being forwarded follow as messages of their own.
    private func sendRest(options: SendOptions, hasText: Bool) {
        guard let controller = self.controller else {
            return
        }
        let state = controller.presentationInterfaceState
        guard (hasText && !state.interfaceState.effectiveInputState.isEmpty) || state.interfaceState.forwardMessageIds?.isEmpty == false else {
            return
        }
        self.isSendingRest = true
        if state.sendPaidMessageStars != nil {
            // Asks for the price of these, too.
            controller.chatDisplayNode.textInputPanelNode?.sendMessage()
        } else {
            controller.chatDisplayNode.sendCurrentMessage(silentPosting: options.silentPosting, scheduleTime: options.scheduleTime, repeatPeriod: options.repeatPeriod)
        }
        self.isSendingRest = false
    }

    /// The first of the text's emoji that only a subscriber can send here.
    private func lockedPremiumEmoji(in text: NSAttributedString) -> TelegramMediaFile? {
        guard let controller = self.controller, !controller.presentationInterfaceState.isPremium, controller.chatLocation.peerId != self.context.account.peerId else {
            return nil
        }
        let groupPackId = (controller.contentData?.state.peerView?.cachedData as? CachedChannelData)?.emojiPack?.id.id
        var result: TelegramMediaFile?
        text.enumerateAttribute(ChatTextInputAttributes.customEmoji, in: NSRange(location: 0, length: text.length), using: { value, _, stop in
            guard let file = (value as? ChatTextInputTextCustomEmojiAttribute)?.file, file.isPremiumEmoji else {
                return
            }
            for case let .CustomEmoji(_, _, _, .id(id, _)) in file.attributes where id == groupPackId {
                return
            }
            result = file
            stop.pointee = true
        })
        return result
    }

    private func presentLockedPremiumEmoji(_ file: TelegramMediaFile) {
        let context = self.context
        let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
        self.controller?.controllerInteraction?.displayUndo(.sticker(context: context, file: file, loop: true, title: nil, text: strings.EmojiInput_PremiumEmojiToast_Text, undoText: strings.EmojiInput_PremiumEmojiToast_Action, customAction: { [weak self] in
            guard let controller = self?.controller else {
                return
            }
            controller.chatDisplayNode.dismissInput()
            controller.push(context.sharedContext.makePremiumIntroController(context: context, source: .animatedEmoji, forceDark: false, dismissed: nil))
        }))
    }

    private func presentUnavailable() {
        guard let controller = self.controller else {
            return
        }
        controller.present(textAlertController(context: self.context, title: nil, text: controller.presentationData.strings.Story_Editor_MediaUnavailable, actions: [
            TextAlertAction(type: .defaultAction, title: controller.presentationData.strings.Common_OK, action: {})
        ]), in: .window(.root))
    }

    private func updateRetainedController() {
        self.retainedController = self.isSending || self.pendingSend != nil ? self.controller : nil
    }
}

/// The caption is the chat's own field; what is left are the thumbnails of the edited items.
private final class SGPhotoComposerCaptions: ChatMediaEditorCaptionAdapter {
    private let base: ChatMediaEditorLegacyCaptionAdapter
    private let thumbnailUpdated: (UIImage?, String) -> Void

    init(base: ChatMediaEditorLegacyCaptionAdapter, thumbnailUpdated: @escaping (UIImage?, String) -> Void) {
        self.base = base
        self.thumbnailUpdated = thumbnailUpdated
    }

    var isForced: Bool {
        return self.base.isForced
    }

    func caption(for uniqueId: String) -> NSAttributedString? {
        return nil
    }

    func setCaption(_ caption: NSAttributedString?, for uniqueId: String) {
    }

    var captionAbove: Bool {
        get {
            return self.base.captionAbove
        }
        set {
            self.base.captionAbove = newValue
        }
    }

    var isHighQualityPhoto: Bool {
        get {
            return self.base.isHighQualityPhoto
        }
        set {
            self.base.isHighQualityPhoto = newValue
            chatMediaSendPersistHighQualityPhoto(newValue)
        }
    }

    func setEditedThumbnail(_ image: UIImage?, for uniqueId: String) {
        self.base.setEditedThumbnail(image, for: uniqueId)
        self.thumbnailUpdated(image, uniqueId)
    }
}
