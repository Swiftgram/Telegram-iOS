import Foundation
import Photos
import SwiftSignalKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import UndoUI
import SGStrings
import ZXCOwnMedia

/// Whether this account keeps what it sends with a timer.
public func zxcSavesOwnTimedMedia(_ context: AccountContext) -> Bool {
    return ZXCOwnMediaSettings.shared.savesTimed(context.account.peerId.toInt64())
}

private func currentAccess() -> OwnMediaAccess {
    switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
    case .notDetermined:
        return .notDetermined
    case .authorized:
        return .full
    case .limited:
        return .limited
    default:
        return .denied
    }
}

private func saveToLibrary(_ file: OwnMediaFile, completion: @escaping (Bool) -> Void) {
    let isCreated = Atomic<Bool>(value: false)
    let url = URL(fileURLWithPath: file.path)
    PHPhotoLibrary.shared().performChanges({
        let request: PHAssetChangeRequest?
        switch file.kind {
        case .photo:
            request = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
        case .video:
            request = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
        // A file that Photos cannot read gives no request, and the change then "succeeds" with nothing in it.
        let _ = isCreated.swap(request != nil)
    }, completionHandler: { success, _ in
        completion(success && isCreated.with { $0 })
    })
}

/// Saves to Photos and tells about a failure. `savedText`: also tells about the success. `completion` runs on the main
/// queue whatever the result.
public func zxcSaveOwnMedia(context: AccountContext, files: [OwnMediaFile], savedText: String? = nil, completion: @escaping () -> Void = {}) {
    saveOwnMedia(files, access: currentAccess, request: { completion in
        PHPhotoLibrary.requestAuthorization(for: .readWrite, handler: { _ in
            completion()
        })
    }, save: saveToLibrary, remove: { path in
        let _ = try? FileManager.default.removeItem(atPath: path)
    }, completion: { result in
        Queue.mainQueue().async {
            showResult(context: context, result: result, savedText: savedText)
            completion()
        }
    })
}

private func showResult(context: AccountContext, result: OwnMediaSaveResult, savedText: String?) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
    let content: UndoOverlayContent
    switch result {
    case .saved:
        guard let savedText else {
            return
        }
        content = .mediaSaved(text: savedText)
    case .denied:
        content = .info(title: nil, text: i18n("ZXC.OwnMedia.Denied", lang), timeout: nil, customUndoText: nil)
    case let .failed(count):
        content = .info(title: nil, text: i18n("ZXC.OwnMedia.Failed", lang, "\(count)"), timeout: nil, customUndoText: nil)
    }
    context.sharedContext.presentGlobalController(UndoOverlayController(presentationData: presentationData, content: content, action: { _ in return false }), nil)
}

/// Media of the user's own message with a timer, still on this device.
public enum ZXCOwnTimedMedia {
    case photo(TelegramMediaImage, TelegramMediaResource)
    case video(TelegramMediaFile)
    /// Photos holds no sound: it goes to Files.
    case voice(TelegramMediaFile)
}

/// nil for everything that somebody else sent, whatever the settings.
public func zxcOwnTimedMedia(context: AccountContext, message: EngineMessage, isProtected: Bool) -> ZXCOwnTimedMedia? {
    let accountPeerId = context.account.peerId
    guard canSaveOwnTimedMessage(
        isOn: zxcSavesOwnTimedMedia(context),
        isOwn: message.author?.id == accountPeerId && !message.effectivelyIncoming(accountPeerId),
        isForwarded: message.forwardInfo != nil,
        isTimed: message.containsSecretMedia,
        isSecretChat: message.id.peerId.namespace == Namespaces.Peer.SecretChat,
        isProtected: isProtected
    ) else {
        return nil
    }
    func isOnDevice(_ resource: TelegramMediaResource) -> Bool {
        return context.engine.resources.completedResourceStoragePath(id: EngineMediaResource.Id(resource.id)) != nil
    }
    for media in message.media {
        if let image = media as? TelegramMediaImage, let resource = largestImageRepresentation(image.representations)?.resource, isOnDevice(resource) {
            return .photo(image, resource)
        } else if let file = media as? TelegramMediaFile, isOnDevice(file.resource) {
            if file.isVideo {
                return .video(file)
            } else if file.isVoice {
                return .voice(file.withUpdatedAttributes(file.attributes.filter { attribute in
                    if case .FileName = attribute {
                        return false
                    }
                    return true
                } + [.FileName(fileName: "voice.ogg")]))
            }
        }
    }
    return nil
}

public func zxcSaveOwnPhoto(context: AccountContext, resource: TelegramMediaResource) {
    let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
    let _ = (context.engine.resources.data(resource: EngineMediaResource(resource))
    |> take(1)).startStandalone(next: { data in
        saveCopy(context: context, data: data, kind: .photo, savedText: strings.Gallery_ImageSaved)
    })
}

public func zxcSaveOwnVideo(context: AccountContext, file: TelegramMediaFile) {
    let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
    let _ = (context.engine.resources.data(resource: EngineMediaResource(file.resource))
    |> take(1)).startStandalone(next: { data in
        saveCopy(context: context, data: data, kind: .video, savedText: strings.Gallery_VideoSaved)
    })
}

private func saveCopy(context: AccountContext, data: EngineMediaResource.ResourceData, kind: OwnMediaFile.Kind, savedText: String?) {
    let path = NSTemporaryDirectory() + "own-media-\(UUID().uuidString)." + (kind == .video ? "mp4" : "jpg")
    // Without a copy the saving fails on the missing file, and the user is told.
    if data.isComplete {
        data.export(to: path)
    }
    zxcSaveOwnMedia(context: context, files: [OwnMediaFile(kind: kind, path: path, isTemporary: true)], savedText: savedText)
}

/// A round video that the user has just sent for one view. It may still be put together from its parts: the upload waits
/// for the same file.
public func zxcSaveSentRoundVideo(context: AccountContext, message: EnqueueMessage) {
    guard zxcSavesOwnTimedMedia(context), case let .message(_, attributes, _, mediaReference, _, _, _, _, _, _) = message, let mediaReference, let file = mediaReference.media as? TelegramMediaFile, file.isInstantVideo else {
        return
    }
    guard attributes.contains(where: { $0 is AutoremoveTimeoutMessageAttribute }) else {
        return
    }
    let complete = Signal<EngineMediaResource.ResourceData, NoError> { subscriber in
        let fetched = context.engine.resources.fetch(reference: mediaReference.resourceReference(file.resource), userLocation: .other, userContentType: .video).start()
        let data = context.engine.resources.data(resource: EngineMediaResource(file.resource)).start(next: { data in
            if data.isComplete {
                subscriber.putNext(data)
                subscriber.putCompletion()
            }
        })
        return ActionDisposable {
            fetched.dispose()
            data.dispose()
        }
    }
    let _ = (complete
    |> take(1)).startStandalone(next: { data in
        saveCopy(context: context, data: data, kind: .video, savedText: nil)
    })
}
