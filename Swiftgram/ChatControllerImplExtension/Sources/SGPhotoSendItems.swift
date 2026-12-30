import Foundation
import UIKit
import ImageIO
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import LocalMediaResources
import MediaEditor
import ChatMediaSend
import SGPhotoPicker

/// Reads the still of a Live Photo from the file that was picked: the app's own renderer reads it from the photo library,
/// which the system picker needs no access to.
struct SGPhotoRenderer: ChatMediaSendRendering {
    let base: ChatMediaSendRendering
    let files: [String: SGPhotoAttachments.File]

    func renderPhoto(item: ChatMediaSendItem, forceHd: Bool) -> Signal<ChatMediaSendRenderEvent, NoError> {
        var item = item
        if case let .livePhoto(identifier, _, _) = item.source, let file = self.files[identifier] {
            item.source = .imageFile(path: file.path, dimensions: PixelDimensions(file.dimensions))
        }
        return self.base.renderPhoto(item: item, forceHd: forceHd)
    }

    func exportAnimatedPhoto(item: ChatMediaSendItem) -> Signal<ChatMediaSendPreparedAnimatedPhoto?, NoError> {
        return self.base.exportAnimatedPhoto(item: item)
    }
}

/// One of the picked, on its way to be sent as a file: not compressed, under its own name.
struct SGPhotoFile {
    var item: SGPhotoAttachments.Item
    var file: SGPhotoAttachments.File
    /// With the edits, if there are any: these are sent with the file.
    var editedItem: ChatMediaSendItem?

    var isHeic: Bool {
        return self.editedItem == nil && UTType(filenameExtension: (self.file.name as NSString).pathExtension)?.conforms(to: .heic) == true
    }

    fileprivate func fileName(extension fileExtension: String) -> String {
        return ((self.file.name as NSString).deletingPathExtension as NSString).appendingPathExtension(fileExtension) ?? self.file.name
    }
}

func sgPhotoRepresentation(context: AccountContext, image: UIImage, maxSide: CGFloat) -> TelegramMediaImageRepresentation {
    let size = image.size.aspectFitted(CGSize(width: maxSide, height: maxSide))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = true
    let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.4) { _ in
        image.draw(in: CGRect(origin: CGPoint(), size: size))
    }
    let resource = LocalFileMediaResource(fileId: Int64.random(in: Int64.min ... Int64.max))
    context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data)
    return TelegramMediaImageRepresentation(dimensions: PixelDimensions(size), resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false)
}

func sgPhotoFileSendItems(context: AccountContext, files: [SGPhotoFile], convertsHeic: Bool) -> Signal<[ChatMediaSendItem], NoError> {
    let signals = files.map { file -> Signal<ChatMediaSendItem, NoError> in
        return sgPhotoFileMedia(context: context, file: file, convertsHeic: convertsHeic)
        |> map { media in
            if let media, let thumbnail = file.item.thumbnail {
                let representation = sgPhotoRepresentation(context: context, image: thumbnail, maxSide: 320.0)
                return ChatMediaSendItem(uniqueId: file.item.id, source: .prebuilt(media: media.withUpdatedPreviewRepresentations([representation])), options: ChatMediaSendItemOptions())
            }
            // Reported as one that could not be sent.
            return ChatMediaSendItem(uniqueId: file.item.id, source: .prebuilt(media: media), options: ChatMediaSendItemOptions())
        }
    }
    // One by one: each of the edited is as large in memory as the original.
    return signals.reduce(.single([])) { items, signal in
        return items
        |> mapToSignal { items in
            return signal
            |> map { items + [$0] }
        }
    }
}

private func sgPhotoFileMedia(context: AccountContext, file: SGPhotoFile, convertsHeic: Bool) -> Signal<TelegramMediaFile?, NoError> {
    if let editedItem = file.editedItem, let values = editedItem.values {
        switch editedItem.source {
        case let .tempVideo(path, _, _):
            guard let adjustments = chatMediaEditorVideoAdjustments(values: values) else {
                return .single(nil)
            }
            let resource = LocalFileVideoMediaResource(randomId: Int64.random(in: Int64.min ... Int64.max), path: path, adjustments: adjustments)
            return .single(sgPhotoFileMedia(resource: resource, size: nil, name: file.fileName(extension: "mp4")))
        default:
            return ChatMediaSendDefaultRenderer(context: context).renderPhoto(item: editedItem, forceHd: true)
            |> mapToSignal { event -> Signal<UIImage?, NoError> in
                if case let .result(image) = event {
                    return .single(image)
                }
                return .complete()
            }
            |> take(1)
            |> deliverOn(Queue.concurrentDefaultQueue())
            |> map { image -> TelegramMediaFile? in
                return image?.jpegData(compressionQuality: 0.95).flatMap { sgPhotoFileMedia(data: $0, name: file.fileName(extension: "jpg"), nextTo: file.file.path) }
            }
        }
    }
    return Signal { subscriber in
        if convertsHeic && file.isHeic {
            subscriber.putNext(sgJpegData(path: file.file.originalPath).flatMap { sgPhotoFileMedia(data: $0, name: file.fileName(extension: "jpg"), nextTo: file.file.path) })
        } else {
            subscriber.putNext(sgPhotoFileMedia(path: file.file.originalPath, name: file.file.name))
        }
        subscriber.putCompletion()
        return EmptyDisposable
    }
    |> runOn(Queue.concurrentDefaultQueue())
}

/// The file is moved from where it is once it is being uploaded.
private func sgPhotoFileMedia(path: String, name: String) -> TelegramMediaFile? {
    guard let size = engineFileSize(path) else {
        return nil
    }
    let resource = LocalFileReferenceMediaResource(localFilePath: path, randomId: Int64.random(in: Int64.min ... Int64.max), isUniquelyReferencedTemporaryFile: true, size: size)
    return sgPhotoFileMedia(resource: resource, size: size, name: name)
}

private func sgPhotoFileMedia(data: Data, name: String, nextTo path: String) -> TelegramMediaFile? {
    let url = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent(UUID().uuidString).appendingPathExtension((name as NSString).pathExtension)
    guard (try? data.write(to: url)) != nil else {
        return nil
    }
    return sgPhotoFileMedia(path: url.path, name: name)
}

private func sgPhotoFileMedia(resource: TelegramMediaResource, size: Int64?, name: String) -> TelegramMediaFile {
    var attributes: [TelegramMediaFileAttribute] = [.FileName(fileName: name)]
    if let size, size > 10 * 1024 * 1024 {
        attributes.append(.hintFileIsLarge)
    }
    let mimeType = UTType(filenameExtension: (name as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    return TelegramMediaFile(fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: Int64.random(in: Int64.min ... Int64.max)), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: mimeType, size: size, attributes: attributes, alternativeRepresentations: [])
}

/// As large as the original, with its date, place and orientation.
private func sgJpegData(path: String) -> Data? {
    let data = NSMutableData()
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil), let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
        return nil
    }
    CGImageDestinationAddImageFromSource(destination, source, 0, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
}
