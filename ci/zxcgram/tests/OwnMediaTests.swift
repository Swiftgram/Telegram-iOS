import Foundation

// Compiled together with the files of Swiftgram/ZXCOwnMedia by the checks job.
@main
struct OwnMediaTests {
    static let viewOnce = Int32.max

    static func capture(_ id: String, _ kind: OwnMediaFile.Kind, _ timer: Int32?) -> OwnCapture {
        return OwnCapture(id: id, file: OwnMediaFile(kind: kind, path: "/\(id)", isTemporary: false), timer: timer)
    }

    static func edited(_ id: String) -> OwnMediaFile {
        return OwnMediaFile(kind: .photo, path: "/\(id)-edited", isTemporary: true)
    }

    static func main() {
        testRule()
        testFiles()
        testMessages()
        testSaving()
        testSettings()
        print("OwnMediaTests passed")
    }

    static func testRule() {
        // Without the setting everything is as in Telegram.
        precondition(savesOwnCapture(savesCaptures: true, isSecretChat: false, timer: nil, savesTimed: false))
        precondition(savesOwnCapture(savesCaptures: true, isSecretChat: false, timer: 0, savesTimed: false))
        precondition(!savesOwnCapture(savesCaptures: true, isSecretChat: false, timer: 10, savesTimed: false))
        precondition(!savesOwnCapture(savesCaptures: true, isSecretChat: false, timer: viewOnce, savesTimed: false))

        // With it, a timer no longer matters.
        for timer in [nil, 0, 10, viewOnce] as [Int32?] {
            precondition(savesOwnCapture(savesCaptures: true, isSecretChat: false, timer: timer, savesTimed: true))
            // It never turns saving on by itself, nor in a secret chat.
            precondition(!savesOwnCapture(savesCaptures: false, isSecretChat: false, timer: timer, savesTimed: true))
            precondition(!savesOwnCapture(savesCaptures: true, isSecretChat: true, timer: timer, savesTimed: true))
        }
    }

    static func testFiles() {
        precondition(!hasTimedMedia([]) && !hasTimedMedia([nil, 0]))
        precondition(hasTimedMedia([nil, 10]) && hasTimedMedia([viewOnce]))

        let captures = [capture("plain", .photo, nil), capture("edited", .photo, nil), capture("timed", .photo, 10), capture("once", .photo, viewOnce), capture("video", .video, viewOnce)]
        let edits = ["edited": edited("edited"), "once": edited("once")]
        // What was sent with a timer is saved once, as it was sent. Without a timer Telegram also keeps the original.
        precondition(ownMediaFiles(captures: captures, edited: edits, isSecretChat: false).map { $0.path } == ["/plain", "/edited", "/edited-edited", "/timed", "/once-edited", "/video"])
        precondition(ownMediaFiles(captures: [capture("video", .video, 10)], edited: [:], isSecretChat: false) == [OwnMediaFile(kind: .video, path: "/video", isTemporary: false)])
        precondition(ownMediaFiles(captures: captures, edited: edits, isSecretChat: true).isEmpty)
        // The same capture is not saved twice.
        precondition(ownMediaFiles(captures: [captures[0], captures[0]], edited: [:], isSecretChat: false).count == 1)
    }

    static func testMessages() {
        func canSave(isOn: Bool = true, isOwn: Bool = true, isForwarded: Bool = false, isTimed: Bool = true, isSecretChat: Bool = false, isProtected: Bool = false) -> Bool {
            return canSaveOwnTimedMessage(isOn: isOn, isOwn: isOwn, isForwarded: isForwarded, isTimed: isTimed, isSecretChat: isSecretChat, isProtected: isProtected)
        }
        precondition(canSave())
        precondition(!canSave(isOn: false))
        // Never what somebody else sent.
        precondition(!canSave(isOwn: false))
        precondition(!canSave(isForwarded: true))
        precondition(!canSave(isTimed: false))
        precondition(!canSave(isSecretChat: true))
        precondition(!canSave(isProtected: true))
    }

    static func save(_ files: [OwnMediaFile], access: OwnMediaAccess, afterRequest: OwnMediaAccess = .denied, failing: Set<String> = []) -> (result: OwnMediaSaveResult?, saved: [OwnMediaFile], removed: [String]) {
        var current = access
        var saved: [OwnMediaFile] = []
        var removed: [String] = []
        var result: OwnMediaSaveResult?
        saveOwnMedia(files, access: { current }, request: { completion in
            current = afterRequest
            completion()
        }, save: { file, completion in
            if failing.contains(file.path) {
                completion(false)
            } else {
                saved.append(file)
                completion(true)
            }
        }, remove: { removed.append($0) }, completion: {
            precondition(result == nil)
            result = $0
        })
        return (result, saved, removed)
    }

    static func testSaving() {
        let photo = OwnMediaFile(kind: .photo, path: "/photo", isTemporary: true)
        let video = OwnMediaFile(kind: .video, path: "/video", isTemporary: false)
        let files = [photo, video]

        // Access to a part of the library is enough to add to it.
        for access in [OwnMediaAccess.full, .limited] {
            let outcome = save(files, access: access)
            precondition(outcome.result == .saved && outcome.saved == files)
            // Only our own copies are removed.
            precondition(outcome.removed == ["/photo"])
        }

        let denied = save(files, access: .denied)
        precondition(denied.result == .denied && denied.saved.isEmpty && denied.removed == ["/photo"])

        precondition(save(files, access: .notDetermined, afterRequest: .limited).result == .saved)
        precondition(save(files, access: .notDetermined, afterRequest: .denied).result == .denied)

        // One failure does not stop the rest.
        let failed = save(files, access: .full, failing: ["/photo"])
        precondition(failed.result == .failed(1) && failed.saved == [video] && failed.removed == ["/photo"])
        precondition(save(files, access: .full, failing: ["/photo", "/video"]).result == .failed(2))

        // Nothing to save asks for nothing.
        let empty = save([], access: .notDetermined)
        precondition(empty.result == .saved)
    }

    static func testSettings() {
        let name = "OwnMediaTests"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let settings = ZXCOwnMediaSettings(defaults: defaults)
        precondition(!settings.savesTimed(1) && !settings.savesTimed(2))
        settings.setSavesTimed(1, true)
        precondition(settings.savesTimed(1) && !settings.savesTimed(2))
        settings.setSavesTimed(2, true)
        settings.setSavesTimed(1, false)
        precondition(!settings.savesTimed(1) && settings.savesTimed(2))
        // Read again after a restart.
        precondition(ZXCOwnMediaSettings(defaults: defaults).savesTimed(2))
        defaults.removePersistentDomain(forName: name)
    }
}
