import Foundation
import UIKit
import AVFoundation
import ImageIO
import Photos
import PhotosUI
import UniformTypeIdentifiers

/// The photos and videos picked for the message being written in a chat: each is copied out of the picker as soon as it
/// is picked, so that sending does not wait for it. Used on the main thread only.
public final class SGPhotoAttachments {
    public struct File {
        public let path: String
        /// What was picked, as it is in the library: another file than `path` for a GIF, which is converted.
        public let originalPath: String
        /// The name it has in the library.
        public let name: String
        /// In pixels, as displayed (the orientation is applied).
        public let dimensions: CGSize
        /// Zero for a photo.
        public let duration: Double
    }

    public enum State {
        case loading
        case ready(File)
        case failed
    }

    /// What was set for the item in the chat, shown on its tile.
    public struct Marks: Equatable {
        public enum Timer: Equatable {
            case viewOnce
            /// How long the item is kept once it is opened.
            case interval(String)
        }

        public var hasSpoiler: Bool
        public var timer: Timer?
        /// A Live Photo that is sent with its video.
        public var isLive: Bool
        /// In stars, for all of the items together.
        public var price: Int64?

        public init(hasSpoiler: Bool = false, timer: Timer? = nil, isLive: Bool = false, price: Int64? = nil) {
            self.hasSpoiler = hasSpoiler
            self.timer = timer
            self.isLive = isLive
            self.price = price
        }
    }

    public struct Item {
        public let id: String
        public fileprivate(set) var isVideo: Bool
        /// A GIF, converted to a video without sound.
        public fileprivate(set) var isAnimation: Bool
        /// A Live Photo whose video is ready, too.
        public fileprivate(set) var isLivePhoto = false
        public fileprivate(set) var marks = Marks()
        public fileprivate(set) var state: State
        public fileprivate(set) var thumbnail: UIImage?
        fileprivate var isShown = false

        public var isLoading: Bool {
            if case .loading = self.state {
                return true
            }
            return false
        }

        /// Width over height, once known.
        var aspectRatio: CGFloat? {
            if let size = self.thumbnail?.size, size.width > 0.0, size.height > 0.0 {
                return size.width / size.height
            }
            return nil
        }
    }

    /// How long an item waits for its picture before it is shown without one. A photo that is on the device takes less.
    private static let showDelay: Double = 0.35

    public private(set) var items: [Item] = []
    /// Without the items whose picture is about to be ready.
    var shownItems: [Item] {
        return self.items.filter(\.isShown)
    }
    /// The items were changed by the picker, by `remove` or by an item's file getting ready.
    public var updated: (() -> Void)?

    private var loading: [String: Progress] = [:]
    private var originalThumbnails: [String: UIImage] = [:]

    /// Writes the GIF to the path as an MP4 and reports, on any queue, whether it could.
    private let convertGif: (Data, String, @escaping (Bool) -> Void) -> Void
    /// Where the video of the Live Photo with this id is to be.
    private let livePhotoVideoPath: (String) -> String

    public init(convertGif: @escaping (Data, String, @escaping (Bool) -> Void) -> Void, livePhotoVideoPath: @escaping (String) -> String) {
        self.convertGif = convertGif
        self.livePhotoVideoPath = livePhotoVideoPath
        let _ = SGPhotoAttachments.deleteOldFiles
    }

    deinit {
        for progress in self.loading.values {
            progress.cancel()
        }
        SGPhotoAttachments.deleteFiles(of: self.items)
    }

    /// Takes over the picker's whole selection: what is in it already is kept with its file and in its place, which may
    /// be another than in the picker, and what is new follows.
    public func update(selection: [PHPickerResult]) {
        let currentIds = Set(self.items.map(\.id))
        var newItems: [Item] = []
        var added: [(id: String, provider: NSItemProvider, type: UTType)] = []
        var livePhotos: [(id: String, provider: NSItemProvider)] = []
        var ids = Set<String>()
        for result in selection {
            let id = result.assetIdentifier ?? "\(result.hashValue)"
            guard ids.insert(id).inserted else {
                continue
            }
            if !currentIds.contains(id) {
                let provider = result.itemProvider
                // A Live Photo is sent as its still unless its video is turned on in the media editor.
                let isLivePhoto = provider.canLoadObject(ofClass: PHLivePhoto.self)
                if isLivePhoto {
                    livePhotos.append((id, provider))
                }
                let isVideo = provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) && !isLivePhoto
                let isAnimation = !isVideo && provider.hasItemConformingToTypeIdentifier(UTType.gif.identifier)
                newItems.append(Item(id: id, isVideo: isVideo || isAnimation, isAnimation: isAnimation, state: .loading, thumbnail: nil))
                added.append((id, provider, isAnimation ? .gif : (isVideo ? .movie : .image)))
            }
        }
        let removed = self.items.filter { !ids.contains($0.id) }
        guard !newItems.isEmpty || !removed.isEmpty else {
            return
        }
        self.items = self.items.filter { ids.contains($0.id) } + newItems
        self.discard(removed)
        for (id, provider, type) in added {
            self.load(id: id, provider: provider, type: type)
        }
        for (id, provider) in livePhotos {
            self.loadLivePhotoVideo(id: id, provider: provider)
        }
        self.updated?()

        if !added.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + SGPhotoAttachments.showDelay) { [weak self] in
                self?.show(ids: Set(added.map(\.id)))
            }
        }
    }

    private func show(ids: Set<String>) {
        var isUpdated = false
        for i in 0 ..< self.items.count where ids.contains(self.items[i].id) && !self.items[i].isShown {
            self.items[i].isShown = true
            isUpdated = true
        }
        if isUpdated {
            self.updated?()
        }
    }

    /// Puts the item at the index, among the items as they are without it.
    public func move(id: String, to index: Int) {
        guard let current = self.items.firstIndex(where: { $0.id == id }), current != index else {
            return
        }
        let item = self.items.remove(at: current)
        self.items.insert(item, at: max(0, min(self.items.count, index)))
        self.updated?()
    }

    public func setMarks(_ marks: [String: Marks]) {
        var isUpdated = false
        for i in 0 ..< self.items.count {
            if let value = marks[self.items[i].id], self.items[i].marks != value {
                self.items[i].marks = value
                isUpdated = true
            }
        }
        if isUpdated {
            self.updated?()
        }
    }

    /// Whose files are left to whoever reads them from now on.
    public enum KeptFiles {
        case none
        case videos
        case all
    }

    public func remove(ids: [String], keeping keptFiles: KeptFiles = .none) {
        let removed = self.items.filter { ids.contains($0.id) }
        guard !removed.isEmpty else {
            return
        }
        self.items.removeAll(where: { ids.contains($0.id) })
        self.discard(removed, keeping: keptFiles)
        self.updated?()
    }

    /// Nil when the item is back to what was picked.
    public func setEditedThumbnail(_ image: UIImage?, id: String) {
        guard let index = self.items.firstIndex(where: { $0.id == id }) else {
            return
        }
        if self.originalThumbnails[id] == nil {
            guard image != nil else {
                return
            }
            self.originalThumbnails[id] = self.items[index].thumbnail
        }
        self.items[index].thumbnail = image ?? self.originalThumbnails[id]
        self.updated?()
    }

    private func discard(_ items: [Item], keeping keptFiles: KeptFiles = .none) {
        for item in items {
            self.loading.removeValue(forKey: item.id)?.cancel()
            self.originalThumbnails.removeValue(forKey: item.id)
        }
        switch keptFiles {
        case .none:
            SGPhotoAttachments.deleteFiles(of: items)
        case .videos:
            SGPhotoAttachments.deleteFiles(of: items.filter { !$0.isVideo })
            for case let .ready(file) in items.filter(\.isVideo).map(\.state) where file.originalPath != file.path {
                SGPhotoAttachments.deleteFiles(atPaths: [file.originalPath])
            }
        case .all:
            break
        }
    }

    private func load(id: String, provider: NSItemProvider, type: UTType) {
        let convertGif = self.convertGif
        let suggestedName = provider.suggestedName
        // The picker's file is gone once the handler returns, so it is copied there.
        self.loading[id] = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { [weak self] url, _ in
            guard let url, let originalPath = SGPhotoAttachments.copy(url) else {
                self?.loaded(id: id, content: nil, isVideo: type == .movie)
                return
            }
            let stem = suggestedName ?? url.deletingPathExtension().lastPathComponent
            let name = url.pathExtension.isEmpty || (stem as NSString).pathExtension.lowercased() == url.pathExtension.lowercased() ? stem : "\(stem).\(url.pathExtension)"
            let read: (String, Bool) -> Void = { path, isVideo in
                let content = (isVideo ? SGPhotoAttachments.readVideo(path: path) : SGPhotoAttachments.readImage(path: path)).flatMap { content in
                    return (file: File(path: path, originalPath: originalPath, name: name, dimensions: content.dimensions, duration: content.duration), thumbnail: content.thumbnail)
                }
                if let self, content != nil {
                    self.loaded(id: id, content: content, isVideo: isVideo)
                } else {
                    SGPhotoAttachments.deleteFiles(atPaths: [path, originalPath])
                    self?.loaded(id: id, content: nil, isVideo: isVideo)
                }
            }
            if type == .gif, let data = try? Data(contentsOf: URL(fileURLWithPath: originalPath)) {
                let videoPath = (originalPath as NSString).deletingPathExtension + ".mp4"
                convertGif(data, videoPath, { isConverted in
                    DispatchQueue.global(qos: .userInitiated).async {
                        // One of a single frame is not converted.
                        read(isConverted ? videoPath : originalPath, isConverted)
                    }
                })
            } else {
                read(originalPath, type == .movie)
            }
        }
    }

    private func loadLivePhotoVideo(id: String, provider: NSItemProvider) {
        let targetPath = self.livePhotoVideoPath(id)
        let completion: () -> Void = { [weak self] in
            DispatchQueue.main.async {
                guard let self, FileManager.default.fileExists(atPath: targetPath), let index = self.items.firstIndex(where: { $0.id == id }), !self.items[index].isLivePhoto else {
                    return
                }
                self.items[index].isLivePhoto = true
                self.updated?()
            }
        }
        guard !FileManager.default.fileExists(atPath: targetPath) else {
            completion()
            return
        }
        let _ = provider.loadObject(ofClass: PHLivePhoto.self, completionHandler: { object, _ in
            guard let livePhoto = object as? PHLivePhoto else {
                return
            }
            let resources = PHAssetResource.assetResources(for: livePhoto)
            guard let resource = resources.first(where: { $0.type == .fullSizePairedVideo }) ?? resources.first(where: { $0.type == .pairedVideo }) else {
                return
            }
            let partialPath = targetPath + ".\(UUID().uuidString).part"
            let options = PHAssetResourceRequestOptions()
            options.isNetworkAccessAllowed = true
            PHAssetResourceManager.default().writeData(for: resource, toFile: URL(fileURLWithPath: partialPath), options: options, completionHandler: { error in
                if error == nil {
                    try? FileManager.default.moveItem(atPath: partialPath, toPath: targetPath)
                }
                try? FileManager.default.removeItem(atPath: partialPath)
                completion()
            })
        })
    }

    /// Called on any queue. Nil content is that of an item that could not be read.
    private func loaded(id: String, content: (file: File, thumbnail: UIImage?)?, isVideo: Bool) {
        DispatchQueue.main.async {
            // Removed while it was loading (and possibly picked again since, which loads it anew).
            guard self.loading[id] != nil, let index = self.items.firstIndex(where: { $0.id == id }), case .loading = self.items[index].state else {
                if let content {
                    SGPhotoAttachments.deleteFiles(atPaths: [content.file.path, content.file.originalPath])
                }
                return
            }
            self.loading.removeValue(forKey: id)
            self.items[index].isVideo = isVideo
            self.items[index].isAnimation = isVideo && self.items[index].isAnimation
            self.items[index].state = content.flatMap { .ready($0.file) } ?? .failed
            self.items[index].thumbnail = content?.thumbnail
            self.items[index].isShown = true
            self.updated?()
        }
    }

    private static func deleteFiles(of items: [Item]) {
        for item in items {
            if case let .ready(file) = item.state {
                SGPhotoAttachments.deleteFiles(atPaths: [file.path, file.originalPath])
            }
        }
    }

    private static func deleteFiles(atPaths paths: [String]) {
        for path in Set(paths) {
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    private static let directory = FileManager.default.temporaryDirectory.appendingPathComponent("sg-attachments", isDirectory: true)

    /// A sent video is read from its file until it is uploaded, which is not reported here, and the app may be closed with
    /// anything picked: the files are deleted once they are too old for either.
    private static let fileLifetime: Double = 3.0 * 24.0 * 60.0 * 60.0

    private static let deleteOldFiles: Void = {
        DispatchQueue.global(qos: .utility).async {
            let files = (try? FileManager.default.contentsOfDirectory(at: SGPhotoAttachments.directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files {
                if let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, date.timeIntervalSinceNow < -SGPhotoAttachments.fileLifetime {
                    try? FileManager.default.removeItem(at: file)
                }
            }
        }
    }()

    private static func copy(_ url: URL) -> String? {
        let target = SGPhotoAttachments.directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
        do {
            try FileManager.default.createDirectory(at: SGPhotoAttachments.directory, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: url, to: target)
            // The copy has the date of the original.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: target.path)
            return target.path
        } catch {
            return nil
        }
    }

    private static func readImage(path: String) -> (dimensions: CGSize, duration: Double, thumbnail: UIImage?)? {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat, let height = properties[kCGImagePropertyPixelHeight] as? CGFloat, width > 0.0, height > 0.0 else {
            return nil
        }
        var dimensions = CGSize(width: width, height: height)
        if let orientation = properties[kCGImagePropertyOrientation] as? UInt32, orientation >= 5 {
            dimensions = CGSize(width: height, height: width)
        }
        let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: SGPhotoAttachments.thumbnailMaxSide
        ] as [CFString: Any] as CFDictionary)
        return (dimensions, 0.0, thumbnail.flatMap { UIImage(cgImage: $0) })
    }

    private static func readVideo(path: String) -> (dimensions: CGSize, duration: Double, thumbnail: UIImage?)? {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        guard let track = asset.tracks(withMediaType: .video).first else {
            return nil
        }
        let size = CGRect(origin: CGPoint(), size: track.naturalSize).applying(track.preferredTransform).size
        let dimensions = CGSize(width: abs(size.width), height: abs(size.height))
        guard dimensions.width > 0.0, dimensions.height > 0.0 else {
            return nil
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let maxSide = SGPhotoAttachments.thumbnailMaxSide
        generator.maximumSize = CGSize(width: maxSide, height: maxSide)
        let thumbnail = try? generator.copyCGImage(at: .zero, actualTime: nil)
        return (dimensions, max(0.0, CMTimeGetSeconds(asset.duration)), thumbnail.flatMap { UIImage(cgImage: $0) })
    }

    /// Enough for a tile and for the first frame of the media editor.
    private static let thumbnailMaxSide: CGFloat = 800.0
}
