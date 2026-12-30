import Foundation
import UIKit
import TelegramCore
import LegacyComponents
import ChatMediaSend
import ChatMediaEditorScreen
import SGPhotoPicker

/// What is picked for the message being written in one chat or topic, with the edits. It is there when the chat is opened
/// again, like the text, until the app is closed.
final class SGPhotoDraft {
    struct Key: Hashable {
        var accountId: EnginePeer.Id
        var peerId: EnginePeer.Id
        var threadId: Int64?
        var isScheduled: Bool
    }

    let attachments = SGPhotoAttachments(convertGif: { data, path, completion in
        let _ = chatMediaSendConvertGifData(data, outputPath: path).startStandalone(next: { result in
            completion(result != nil)
        })
    }, livePhotoVideoPath: { id in
        // Where the app looks for it first, before the photo library.
        return chatMediaSendLivePhotoPairedVideoPath(identifier: id)
    })
    /// Holds the edits, as it does for what is captured in the chat's camera.
    let session = ChatMediaEditorCaptureSession(selectionLimit: SGPhotoPickerInputNode.selectionLimit, allowsGrouping: true, editingContext: TGMediaEditingContext())
    var isCaptionAbove = false
    /// In stars, for all of the items together.
    var price: Int64?

    private weak var owner: AnyObject?

    private static var drafts: [Key: SGPhotoDraft] = [:]

    static func exists(for key: Key?) -> Bool {
        return key.flatMap { SGPhotoDraft.drafts[$0] } != nil
    }

    /// The one kept for the chat, unless the same chat is open elsewhere and has it, or an empty one.
    static func take(for key: Key?, owner: AnyObject) -> SGPhotoDraft {
        let draft: SGPhotoDraft
        if let key, let current = SGPhotoDraft.drafts[key], current.owner == nil || current.owner === owner {
            draft = current
        } else {
            draft = SGPhotoDraft()
        }
        draft.owner = owner
        return draft
    }

    /// Called after each change.
    func keep(for key: Key?) {
        guard let key else {
            return
        }
        if let current = SGPhotoDraft.drafts[key], current !== self, current.owner != nil {
            return
        }
        SGPhotoDraft.drafts[key] = self.attachments.items.isEmpty ? nil : self
    }

    func release(movedFrom key: Key?) {
        if let key, SGPhotoDraft.drafts[key] === self {
            SGPhotoDraft.drafts[key] = nil
        }
    }

    func leave() {
        self.attachments.updated = nil
        self.owner = nil
    }

    // MARK: Options of an item

    private func legacyItem(_ id: String) -> (NSObject & TGMediaEditableItem)? {
        return self.session.legacyItem(uniqueId: id) as? (NSObject & TGMediaEditableItem)
    }

    func hasSpoiler(_ id: String) -> Bool {
        return self.legacyItem(id).flatMap { self.session.editingContext?.spoiler(for: $0) } ?? false
    }

    func setSpoiler(_ value: Bool, id: String) {
        if let item = self.legacyItem(id) {
            self.session.editingContext?.setSpoiler(value, for: item)
        }
    }

    func timer(_ id: String) -> Int32? {
        return self.session.timer(uniqueId: id)
    }

    func setTimer(_ value: Int32?, id: String) {
        if let item = self.legacyItem(id) {
            self.session.editingContext?.setTimer(value.flatMap { $0 == 0 ? nil : NSNumber(value: $0) }, for: item)
        }
    }

    func livePhotoMode(_ item: SGPhotoAttachments.Item) -> ChatMediaSendLivePhotoMode {
        guard item.isLivePhoto, let legacyItem = self.legacyItem(item.id), let editingContext = self.session.editingContext else {
            return .off
        }
        let stored = editingContext.livePhotoMode(for: legacyItem).flatMap { TGMediaLivePhotoMode(rawValue: $0.uintValue) }.flatMap { ChatMediaSendLivePhotoMode(legacy: $0) }
        return chatMediaSendResolvedLivePhotoMode(stored: stored, isLiveAsset: true, forceLivePhotoEnabled: editingContext.isForceLivePhotoEnabled())
    }

    func isTelescope(_ id: String) -> Bool {
        return mediaPickerChatMediaSendEditedValues(store: self.session.store, uniqueId: id)?.sgSendAsTelescope == true
    }

    /// Picked again, it is as it is in the library.
    func reset(_ id: String) {
        if let item = self.legacyItem(id), let editingContext = self.session.editingContext {
            editingContext.setSpoiler(false, for: item)
            editingContext.setTimer(nil, for: item)
            editingContext.setCover(nil, position: nil, for: item)
            editingContext.setLivePhotoMode(.off, for: item)
        }
        self.session.remove(uniqueId: id)
        self.session.store.update(id, { $0 = ChatMediaEditorItemStore.Entry() })
    }
}
