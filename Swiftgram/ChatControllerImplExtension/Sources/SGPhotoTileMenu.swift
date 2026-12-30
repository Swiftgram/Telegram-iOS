import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import ChatControllerInteraction
import ChatPresentationInterfaceState
import ChatSendAudioMessageContextPreview
import ChatSendMessageActionUI
import PresentationDataUtils
import SGPhotoPicker
import SGStrings

/// What the app's own photo picker offers for the selected media, on the tiles in the input field.
extension SGPhotoComposer {
    /// Returns what closes the menu, for the tile to be dragged by the same touch.
    func openTileMenu(id: String, sourceView: UIView) -> (() -> Void)? {
        guard let controller = self.controller, let peerId = controller.chatLocation.peerId, !self.isSending, self.attachments.items.contains(where: { $0.id == id }) else {
            return nil
        }
        let strings = controller.presentationData.strings
        let count = self.attachments.items.count
        let isPaid = self.draft.price != nil

        var itemActions: [ContextMenuItem] = []
        if peerId.namespace != Namespaces.Peer.SecretChat && !isPaid {
            let hasSpoiler = self.draft.hasSpoiler(id)
            itemActions.append(.action(ContextMenuActionItem(text: hasSpoiler ? strings.Attachment_DisableSpoiler : strings.Attachment_EnableSpoiler, icon: { _ in
                return nil
            }, iconAnimation: ContextMenuActionItem.IconAnimation(name: "anim_spoiler", loop: true), action: { [weak self] _, f in
                f(.default)
                self?.draft.setSpoiler(!hasSpoiler, id: id)
                self?.updateMarks()
            })))
        }
        if chatMediaGalleryHasTimer(peerId: peerId, accountPeerId: self.context.account.peerId) && !isPaid {
            let timer = self.draft.timer(id)
            let value = timer.flatMap { $0 == viewOnceTimeout ? strings.MediaPicker_Timer_ViewOnce : timeIntervalString(strings: strings, value: $0) }
            itemActions.append(.action(ContextMenuActionItem(text: strings.GlobalAutodeleteSettings_SetConfirmTitle, textLayout: value.flatMap { .secondLineWithValue($0) } ?? .singleLine, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Timer"), color: theme.contextMenu.primaryColor)
            }, action: { [weak self] c, _ in
                guard let self else {
                    return
                }
                c?.pushItems(items: .single(ContextController.Items(content: .list(self.timerItems(id: id, current: timer, strings: strings)))))
            })))
        }

        var messageActions: [ContextMenuItem] = []
        if self.canSendAsFiles {
            messageActions.append(.action(ContextMenuActionItem(text: count > 1 ? strings.Attachment_SendAsFiles : strings.Attachment_SendAsFile, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/File"), color: theme.contextMenu.primaryColor)
            }, action: { [weak self] _, f in
                f(.default)
                self?.sendAsFiles()
            })))
        }
        if !isPaid {
            messageActions.append(.action(ContextMenuActionItem(text: strings.Attachment_SendInHd, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/QualityHd"), color: theme.contextMenu.primaryColor)
            }, action: { [weak self] _, f in
                f(.default)
                self?.send(mode: .highQualityMedia)
            })))
            if count > 1 {
                messageActions.append(.action(ContextMenuActionItem(text: strings.Attachment_SendWithoutGrouping, icon: { theme in
                    return generateTintedImage(image: UIImage(bundleImageName: "Media Grid/GroupingOff"), color: theme.contextMenu.primaryColor)
                }, action: { [weak self] _, f in
                    f(.default)
                    self?.send(mode: .ungroupedMedia)
                })))
            }
        }
        if self.hasCaption {
            let isAbove = self.draft.isCaptionAbove
            messageActions.append(.action(ContextMenuActionItem(text: isAbove ? strings.Chat_SendMessageMenu_MoveCaptionDown : strings.Chat_SendMessageMenu_MoveCaptionUp, icon: { _ in
                return nil
            }, iconAnimation: ContextMenuActionItem.IconAnimation(name: isAbove ? "message_preview_sort_below" : "message_preview_sort_above"), action: { [weak self] _, f in
                f(.default)
                self?.draft.isCaptionAbove = !isAbove
            })))
        }
        if self.canBePaid {
            let price = self.draft.price
            messageActions.append(.action(ContextMenuActionItem(text: price != nil ? strings.Attachment_Paid_EditPrice : strings.Attachment_Paid_Create, textLayout: price.flatMap { .secondLineWithValue(strings.Attachment_Paid_EditPrice_Stars(Int32(clamping: $0))) } ?? .twoLinesMax, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Media Grid/Paid"), color: theme.contextMenu.primaryColor)
            }, action: { [weak self] _, f in
                f(.default)
                self?.editPrice()
            })))
        }

        var items = itemActions
        items.append(.action(ContextMenuActionItem(text: strings.Common_Delete, textColor: .destructive, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Delete"), color: theme.contextMenu.destructiveColor)
        }, action: { [weak self] _, f in
            f(.default)
            self?.remove(ids: [id])
        })))
        if !messageActions.isEmpty {
            items.append(.separator)
            items.append(contentsOf: messageActions)
        }

        let menu = makeContextController(
            presentationData: controller.presentationData,
            source: .reference(SGQuickAttachmentMenuReferenceSource(sourceView: sourceView)),
            items: .single(ContextController.Items(content: .list(items))),
            gesture: nil
        )
        controller.presentInGlobalOverlay(menu)
        return { [weak menu] in
            menu?.dismiss(completion: nil)
        }
    }

    // MARK: What can be done with the message

    var hasCaption: Bool {
        let length = self.controller?.presentationInterfaceState.interfaceState.effectiveInputState.inputText.length ?? 0
        return length != 0 && length <= Int(self.context.userLimits.maxCaptionLength)
    }

    var hasTimers: Bool {
        return self.attachments.items.contains(where: { self.draft.timer($0.id) != nil })
    }

    private var hasTelescope: Bool {
        return self.attachments.items.contains(where: { self.draft.isTelescope($0.id) })
    }

    /// Neither a spoiler nor a timer nor a price can be set for a file.
    private var canSendAsFiles: Bool {
        guard let controller = self.controller, self.draft.price == nil, !self.hasTimers, !self.attachments.items.contains(where: { self.draft.hasSpoiler($0.id) }) else {
            return false
        }
        switch controller.presentationInterfaceState.renderedPeer?.peer {
        case let channel as TelegramChannel:
            return channel.hasBannedPermission(.banSendFiles, ignoreDefault: canBypassRestrictions(chatPresentationInterfaceState: controller.presentationInterfaceState)) == nil
        case let group as TelegramGroup:
            return !group.hasBannedPermission(.banSendFiles)
        default:
            return true
        }
    }

    var canBePaid: Bool {
        guard let cachedData = self.controller?.contentData?.state.peerView?.cachedData as? CachedChannelData else {
            return false
        }
        return cachedData.flags.contains(.paidMediaAllowed) && self.attachments.items.count <= SGPhotoComposer.paidSelectionLimit
    }

    private func send(mode: SendMode) {
        guard let controller = self.controller else {
            return
        }
        let effect = controller.presentationInterfaceState.interfaceState.sendMessageEffect.flatMap { ChatSendMessageEffect(id: $0) }
        let _ = self.send(SendOptions(silentPosting: false, effect: effect, mode: mode))
    }

    private func sendAsFiles() {
        guard self.hasHeicFiles, let controller = self.controller else {
            self.send(mode: .files(convertsHeic: false))
            return
        }
        let strings = controller.presentationData.strings
        controller.present(textAlertController(context: self.context, title: nil, text: strings.MediaPicker_JpegConversionText, actions: [
            TextAlertAction(type: .defaultAction, title: strings.MediaPicker_KeepHeic, action: { [weak self] in
                self?.send(mode: .files(convertsHeic: false))
            }),
            TextAlertAction(type: .genericAction, title: strings.MediaPicker_ConvertToJpeg, action: { [weak self] in
                self?.send(mode: .files(convertsHeic: true))
            })
        ], actionLayout: .vertical), in: .window(.root))
    }

    /// The same choice as in the photo editor.
    private func timerItems(id: String, current: Int32?, strings: PresentationStrings) -> [ContextMenuItem] {
        var items: [ContextMenuItem] = [
            .action(ContextMenuActionItem(text: strings.Common_Back, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Back"), color: theme.contextMenu.primaryColor)
            }, iconPosition: .left, action: { c, _ in
                c?.popItems()
            })),
            .separator
        ]
        let choices: [(title: String, value: Int32?)] = [
            (strings.MediaPicker_Timer_ViewOnce, viewOnceTimeout),
            (strings.MediaPicker_Timer_Seconds(3), 3),
            (strings.MediaPicker_Timer_Seconds(10), 10),
            (strings.MediaPicker_Timer_Seconds(30), 30),
            (strings.MediaPicker_Timer_DoNotDelete, nil)
        ]
        for choice in choices {
            items.append(.action(ContextMenuActionItem(text: choice.title, icon: { theme in
                return choice.value == current ? generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Check"), color: theme.contextMenu.primaryColor) : UIImage()
            }, action: { [weak self] _, f in
                f(.default)
                self?.draft.setTimer(choice.value, id: id)
                self?.updateMarks()
            })))
        }
        return items
    }

    private func editPrice() {
        guard !self.hasTelescope else {
            self.presentTelescopeNotice()
            return
        }
        self.controller?.push(self.context.sharedContext.makeStarsAmountScreen(context: self.context, initialValue: self.draft.price, completion: { [weak self] amount in
            self?.updatePrice(amount)
        }))
    }

    /// Zero takes the price off.
    func updatePrice(_ amount: Int64) {
        if amount > 0 && self.hasTelescope {
            self.presentTelescopeNotice()
        } else {
            self.setPrice(amount)
        }
    }

    private func presentTelescopeNotice() {
        guard let controller = self.controller else {
            return
        }
        let strings = controller.presentationData.strings
        controller.present(textAlertController(context: self.context, title: nil, text: i18n("Telescope.PaidMediaConflict", strings.baseLanguageCode), actions: [
            TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})
        ]), in: .window(.root))
    }

    // MARK: Menu of the send button

    /// The album as it is shown over the menu of the send button. As many as fit into one message.
    func makeSendPreview() -> ChatSendMessageContextScreenMediaPreview? {
        guard let controller = self.controller else {
            return nil
        }
        let accountPeerId = self.context.account.peerId
        let messages = self.attachments.items.prefix(10).enumerated().compactMap { index, item -> EngineMessage? in
            guard let thumbnail = item.thumbnail else {
                return nil
            }
            let representation = sgPhotoRepresentation(context: self.context, image: thumbnail, maxSide: 800.0)
            let image = TelegramMediaImage(imageId: EngineMedia.Id(namespace: Namespaces.Media.LocalImage, id: Int64(index)), representations: [representation], immediateThumbnailData: nil, reference: nil, partialReference: nil, flags: [])
            return EngineMessage(
                stableId: UInt32(index + 1),
                stableVersion: 0,
                id: EngineMessage.Id(peerId: accountPeerId, namespace: Namespaces.Message.Local, id: Int32(index + 1)),
                globallyUniqueId: nil,
                groupingKey: nil,
                groupInfo: nil,
                threadId: nil,
                timestamp: 0,
                flags: [],
                tags: [],
                globalTags: [],
                localTags: [],
                customTags: [],
                forwardInfo: nil,
                author: nil,
                text: "",
                attributes: self.draft.hasSpoiler(item.id) ? [MediaSpoilerMessageAttribute()] : [],
                media: [.image(image)],
                peers: [:],
                associatedMessages: [:],
                associatedMessageIds: [],
                associatedMedia: [:],
                associatedThreadInfo: nil,
                associatedStories: [:]
            )
        }
        guard !messages.isEmpty else {
            return nil
        }
        return ChatSendGroupMediaMessageContextPreview(context: self.context, presentationData: controller.presentationData, wallpaperBackgroundNode: controller.chatDisplayNode.backgroundNode, messages: messages)
    }
}
