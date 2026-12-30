/// Whether a photo or a video that the user took with the chat camera is saved to Photos when it is sent.
/// `savesTimed`: the user also keeps what they send with a timer or for one view.
public func savesOwnCapture(savesCaptures: Bool, isSecretChat: Bool, timer: Int32?, savesTimed: Bool) -> Bool {
    guard savesCaptures && !isSecretChat else {
        return false
    }
    return savesTimed || (timer ?? 0) == 0
}

/// A batch without a timer is left to Telegram, whatever the setting.
public func hasTimedMedia(_ timers: [Int32?]) -> Bool {
    return timers.contains(where: { ($0 ?? 0) != 0 })
}

public struct OwnMediaFile: Equatable {
    public enum Kind {
        case photo
        case video
    }

    public let kind: Kind
    public let path: String
    /// A copy made for saving, removed afterwards.
    public let isTemporary: Bool

    public init(kind: Kind, path: String, isTemporary: Bool) {
        self.kind = kind
        self.path = path
        self.isTemporary = isTemporary
    }
}

public struct OwnCapture {
    public let id: String
    public let file: OwnMediaFile
    public let timer: Int32?

    public init(id: String, file: OwnMediaFile, timer: Int32?) {
        self.id = id
        self.file = file
        self.timer = timer
    }
}

/// What to save of a sent batch when the setting is on. `edited`: the edited copies by the capture's id.
/// Something sent with a timer is saved once, as it was sent; the rest as in Telegram, the original and the edited copy.
public func ownMediaFiles(captures: [OwnCapture], edited: [String: OwnMediaFile], isSecretChat: Bool) -> [OwnMediaFile] {
    var files: [OwnMediaFile] = []
    var seen = Set<String>()
    for capture in captures where savesOwnCapture(savesCaptures: true, isSecretChat: isSecretChat, timer: capture.timer, savesTimed: true) {
        guard seen.insert(capture.id).inserted else {
            continue
        }
        let copy = edited[capture.id]
        if copy == nil || (capture.timer ?? 0) == 0 {
            files.append(capture.file)
        }
        if let copy {
            files.append(copy)
        }
    }
    return files
}

/// Whether the message menu offers to save media with a timer: only the user's own, never what somebody else sent.
public func canSaveOwnTimedMessage(isOn: Bool, isOwn: Bool, isForwarded: Bool, isTimed: Bool, isSecretChat: Bool, isProtected: Bool) -> Bool {
    return isOn && isOwn && !isForwarded && isTimed && !isSecretChat && !isProtected
}

public enum OwnMediaAccess {
    case notDetermined
    case full
    case limited
    case denied
}

public enum OwnMediaSaveResult: Equatable {
    case saved
    case denied
    /// How many files were not saved.
    case failed(Int)
}

/// Saves the files one after another. `completion` runs once, on the queue of the last callback.
public func saveOwnMedia(_ files: [OwnMediaFile], access: @escaping () -> OwnMediaAccess, request: (@escaping () -> Void) -> Void, save: @escaping (OwnMediaFile, @escaping (Bool) -> Void) -> Void, remove: @escaping (String) -> Void, completion: @escaping (OwnMediaSaveResult) -> Void) {
    if files.isEmpty {
        completion(.saved)
        return
    }
    let start = {
        switch access() {
        case .full, .limited:
            saveOwnMediaFiles(files[...], failures: 0, save: save, remove: remove, completion: completion)
        case .denied, .notDetermined:
            for file in files where file.isTemporary {
                remove(file.path)
            }
            completion(.denied)
        }
    }
    if case .notDetermined = access() {
        request(start)
    } else {
        start()
    }
}

private func saveOwnMediaFiles(_ files: ArraySlice<OwnMediaFile>, failures: Int, save: @escaping (OwnMediaFile, @escaping (Bool) -> Void) -> Void, remove: @escaping (String) -> Void, completion: @escaping (OwnMediaSaveResult) -> Void) {
    guard let file = files.first else {
        completion(failures == 0 ? .saved : .failed(failures))
        return
    }
    save(file, { isSaved in
        if file.isTemporary {
            remove(file.path)
        }
        saveOwnMediaFiles(files.dropFirst(), failures: failures + (isSaved ? 0 : 1), save: save, remove: remove, completion: completion)
    })
}
