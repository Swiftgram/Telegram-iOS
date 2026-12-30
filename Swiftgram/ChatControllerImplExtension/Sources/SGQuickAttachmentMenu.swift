import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AttachmentUI
import ContextUI
import PhotoResources
import ChatControllerInteraction
import ChatPresentationInterfaceState
import SGPhotoPicker
import SGSimpleSettings

/// What the attach button does with "Quick Attachment Menu" on in Swiftgram's settings, in place of opening the sheet.
enum SGQuickAttachmentAction {
    /// The compact menu of the kinds the sheet offers in this chat, each opening the sheet on its own tab.
    case menu
    /// The system photo picker in place of the keyboard.
    case photoPicker
}

extension ChatControllerImpl {
    /// Nil opens the sheet as usual.
    func sgQuickAttachmentAction(subject: AttachMenuSubject, initialButton: AttachmentButtonType?) -> SGQuickAttachmentAction? {
        guard SGSimpleSettings.shared.quickAttachmentMenu, case .default = subject else {
            return nil
        }
        // A suggested post takes a single photo, which the sheet sees to.
        guard self.presentationInterfaceState.interfaceState.postSuggestionState == nil else {
            return nil
        }
        switch initialButton {
        case nil:
            // The menu grows out of the attach button; without it on screen the sheet opens as usual.
            return self.chatDisplayNode.getAttachmentButton()?.window != nil ? .menu : nil
        case .gallery:
            return SGPhotoPickerInputNode.isSupported ? .photoPicker : nil
        default:
            return nil
        }
    }

    /// Returns false when the sheet has to be opened after all. What the chat allows is decided by `presentAttachmentMenu`.
    func sgPerformQuickAttachmentAction(_ action: SGQuickAttachmentAction, buttons: [AttachmentButtonType], canSendPhotos: Bool, canSendVideos: Bool) -> Bool {
        var content: SGPhotoPickerInputNode.Content = []
        if canSendPhotos {
            content.insert(.photos)
        }
        if canSendVideos {
            content.insert(.videos)
        }
        switch action {
        case .menu:
            self.sgPresentQuickAttachmentMenu(buttons: buttons, content: content)
            return true
        case .photoPicker:
            return self.sgOpenPhotoPicker(content: content)
        }
    }

    /// Has the photo picker ready by the time it is opened: it takes a quarter of a second to load, and over a second when
    /// its process is not running. The process outlives the picker, so it is started once, with the first chat.
    func sgPreparePhotoPickerAhead(attachmentButton: UIControl) {
        guard SGSimpleSettings.shared.quickAttachmentMenu, SGPhotoPickerInputNode.isSupported else {
            return
        }
        // Once the chat's node is there: what was picked here and not sent is back in the field.
        Queue.mainQueue().justDispatch { [weak self] in
            guard let self, SGPhotoDraft.exists(for: SGPhotoComposer.draftKey(controller: self, threadId: self.chatLocation.threadId)) else {
                return
            }
            let _ = self.sgPhotoComposer
        }
        attachmentButton.addAction(UIAction { [weak self] _ in
            self?.sgPhotoComposer.preparePickerAhead()
        }, for: .touchDown)

        Queue.mainQueue().after(1.0) { [weak self] in
            guard !SGPhotoComposer.isPickerProcessStarted, let self, self.isNodeLoaded, self.view.window != nil else {
                return
            }
            self.sgPhotoComposer.preparePickerAhead()
        }
    }

    func sgAttachmentButtonLongPressed() {
        guard SGSimpleSettings.shared.quickAttachmentMenu else {
            return
        }
        let state = self.presentationInterfaceState
        if state.interfaceState.editMessage != nil || (state.slowmodeState != nil && state.subject != .scheduledMessages) {
            // Nothing new can be sent now; a tap handles both.
            self.chatDisplayNode.displayAttachmentMenu()
        } else {
            self.presentAttachmentMenu(subject: .default, sgInitialButton: .gallery)
        }
    }

    /// Sends what is picked in the photo picker, with the text as its caption. False when nothing is picked.
    func sgSendPhotos(silentPosting: Bool? = nil, scheduleTime: Int32? = nil, repeatPeriod: Int32? = nil, effect: ChatSendMessageEffect? = nil, completion: (() -> Void)? = nil) -> Bool {
        guard SGSimpleSettings.shared.quickAttachmentMenu else {
            return false
        }
        return self.sgPhotoComposer.send(SGPhotoComposer.SendOptions(silentPosting: silentPosting ?? false, scheduleTime: scheduleTime, repeatPeriod: repeatPeriod, effect: effect, completion: completion))
    }

    /// Another topic is opened in the same screen: each has its own photos. With `takesItems` they go to the new one.
    func sgOpenPhotosThread(threadId: Int64?, takesItems: Bool) {
        if SGSimpleSettings.shared.quickAttachmentMenu && SGPhotoPickerInputNode.isSupported {
            self.sgPhotoComposer.openThread(threadId: threadId, takesItems: takesItems)
        }
    }

    /// What is picked in the photo picker, for the menu of the send button. Nil when nothing is.
    var sgPhotosBeingSent: SGPhotoComposer? {
        guard SGSimpleSettings.shared.quickAttachmentMenu, self.presentationInterfaceState.interfaceState.editMessage == nil, !self.sgPhotoComposer.attachments.items.isEmpty else {
            return nil
        }
        return self.sgPhotoComposer
    }

    private func sgOpenPhotoPicker(content: SGPhotoPickerInputNode.Content) -> Bool {
        guard self.sgPhotoComposer.preparePicker(content: content) else {
            return false
        }
        self.interfaceInteraction?.updateInputModeAndDismissedButtonKeyboardMessageId({ state in
            return (.media(mode: .sgPhotos, expanded: nil, focused: false), state.interfaceState.messageActionsState.closedButtonKeyboardMessageId)
        })
        return true
    }

    private func sgPresentQuickAttachmentMenu(buttons: [AttachmentButtonType], content: SGPhotoPickerInputNode.Content) {
        guard let sourceView = self.chatDisplayNode.getAttachmentButton() else {
            return
        }
        let strings = self.presentationData.strings

        var items: [ContextMenuItem] = []
        if !content.isEmpty {
            items.append(.action(ContextMenuActionItem(text: strings.Attachment_Camera, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Camera"), color: theme.contextMenu.primaryColor)
            }, action: { [weak self] _, f in
                f(.default)
                self?.chatDisplayNode.dismissInput()
                self?.openCamera(entry: .attachMenu)
            })))
        }

        var hasBots = false
        for button in buttons {
            guard let (title, icon) = sgQuickAttachmentMenuContent(button: button, strings: strings) else {
                continue
            }
            var iconSource: ContextMenuActionItemIconSource?
            if case let .app(bot) = button {
                if !hasBots {
                    hasBots = true
                    if !items.isEmpty {
                        items.append(.separator)
                    }
                }
                iconSource = self.sgAttachmentBotIconSource(bot: bot)
            }
            items.append(.action(ContextMenuActionItem(text: title, icon: { theme in
                return icon.flatMap { generateTintedImage(image: UIImage(bundleImageName: $0), color: theme.contextMenu.primaryColor) }
            }, iconSource: iconSource, action: { [weak self] _, f in
                f(.default)
                guard let self else {
                    return
                }
                if case .gallery = button, self.sgOpenPhotoPicker(content: content) {
                    return
                }
                self.sgOpenAttachment(button: button)
            })))
        }

        let controller = makeContextController(
            presentationData: self.presentationData,
            source: .reference(SGQuickAttachmentMenuReferenceSource(sourceView: sourceView)),
            items: .single(ContextController.Items(content: .list(items))),
            gesture: nil
        )
        self.presentInGlobalOverlay(controller)

        if buttons.contains(.gallery) {
            // Ready by the time it is chosen.
            let _ = self.sgPhotoComposer.preparePicker(content: content)
        }
    }

    private func sgOpenAttachment(button: AttachmentButtonType) {
        if case .todo = button, !self.context.isPremium {
            // The sheet's checklist tab only opens this demo over the tab it was on; there is no such tab here.
            let context = self.context
            var replaceImpl: ((ViewController) -> Void)?
            let demoController = context.sharedContext.makePremiumDemoController(context: context, subject: .todo, forceDark: false, action: {
                replaceImpl?(context.sharedContext.makePremiumIntroController(context: context, source: .todo, forceDark: false, dismissed: nil))
            }, dismissed: nil)
            replaceImpl = { [weak demoController] controller in
                demoController?.replace(with: controller)
            }
            self.chatDisplayNode.dismissInput()
            self.push(demoController)
            return
        }
        self.presentAttachmentMenu(subject: .default, sgInitialButton: button)
    }

    private func sgAttachmentBotIconSource(bot: AttachMenuBot) -> ContextMenuActionItemIconSource? {
        guard let file = bot.icons[.iOSStatic] ?? bot.icons[.default], let peer = PeerReference(bot.peer) else {
            return nil
        }
        let size = CGSize(width: 24.0, height: 24.0)
        let color = self.presentationData.theme.contextMenu.primaryColor
        let fileReference: FileMediaReference = .attachBot(peer: peer, media: file)
        let account = self.context.account
        let icon = svgIconImageFile(account: account, fileReference: fileReference)
        |> map { generate -> UIImage? in
            let arguments = TransformImageArguments(corners: ImageCorners(), imageSize: size, boundingSize: size, intrinsicInsets: UIEdgeInsets())
            return generateTintedImage(image: generate(arguments)?.generateImage(), color: color)
        }
        let signal = Signal<UIImage?, NoError> { subscriber in
            let fetch = freeMediaFileInteractiveFetched(account: account, userLocation: .other, fileReference: fileReference).startStrict()
            let image = icon.startStrict(next: { subscriber.putNext($0) })
            return ActionDisposable {
                fetch.dispose()
                image.dispose()
            }
        }
        return ContextMenuActionItemIconSource(size: size, signal: signal |> deliverOnMainQueue)
    }
}

/// The title and icon of a kind of attachment, or nil for the ones the chat's sheet never offers.
private func sgQuickAttachmentMenuContent(button: AttachmentButtonType, strings: PresentationStrings) -> (title: String, icon: String?)? {
    switch button {
    case .gallery:
        return (strings.Attachment_Gallery, "Chat/Context Menu/Image")
    case .file:
        return (strings.Attachment_File, "Chat/Context Menu/File")
    case .money:
        return (strings.Attachment_Money, "Chat/Context Menu/Ton")
    case .location:
        return (strings.Attachment_Location, "Media Editor/LocationSmall")
    case .todo:
        return (strings.Attachment_Todo, "Chat/Context Menu/FormatChecklist")
    case .quickReply:
        return (strings.Attachment_Reply, "Chat/Context Menu/Reply")
    case .contact:
        return (strings.Attachment_Contact, "Chat/Context Menu/User")
    case .poll:
        return (strings.Attachment_Poll, "Chat/Context Menu/Statistics")
    case .gift:
        return (strings.Attachment_Gift, "Chat/Context Menu/Gift")
    case .audio:
        return (strings.Attachment_Audio, "Chat/Context Menu/AddMusic")
    case .richText:
        return (strings.Attachment_Article, "Chat/Context Menu/FormatText")
    case let .app(bot):
        return (bot.shortName, nil)
    case .sticker, .emoji, .link, .standalone:
        return nil
    }
}

final class SGQuickAttachmentMenuReferenceSource: ContextReferenceContentSource {
    private let sourceView: UIView

    /// The menu opens over the keyboard and leaves it up.
    let forceDisplayBelowKeyboard = true

    init(sourceView: UIView) {
        self.sourceView = sourceView
    }

    func transitionInfo() -> ContextControllerReferenceViewInfo? {
        return ContextControllerReferenceViewInfo(
            referenceView: self.sourceView,
            contentAreaInScreenSpace: mainWindowScreenBounds,
            actionsPosition: .top,
            morphedActionsAlignment: .leading
        )
    }
}
