import Foundation
import SwiftSignalKit

/// The ghost mode's settings, the same for every account. Nothing leaves the device.
public final class ZXCGhost {
    public static let shared = ZXCGhost()

    private static let untilKey = "zxcGhostUntil"
    private static let chatsKey = "zxcGhostChats"

    private let lock = NSLock()
    private var value: GhostSettings
    private var untilValue: Double?
    private var chatsValue: GhostChats
    private let promise: ValuePromise<GhostSettings>
    private let changesPipe = ValuePipe<Void>()

    private init() {
        let defaults = UserDefaults.standard
        let on = GhostToggle.allCases.filter { defaults.bool(forKey: $0.rawValue) }
        self.value = GhostSettings(on: Set(on))
        self.untilValue = defaults.object(forKey: ZXCGhost.untilKey) as? Double
        self.chatsValue = GhostChats(stored: defaults.dictionary(forKey: ZXCGhost.chatsKey) as? [String: Int] ?? [:])
        if GhostTimer.isOver(until: self.untilValue, now: Date().timeIntervalSince1970) {
            self.value = self.value.setting(.enabled, false)
            self.untilValue = nil
            defaults.set(false, forKey: GhostToggle.enabled.rawValue)
            defaults.removeObject(forKey: ZXCGhost.untilKey)
        }
        self.promise = ValuePromise(self.value, ignoreRepeated: true)
        if let until = self.untilValue {
            self.scheduleEnd(until: until)
        }
    }

    public var current: GhostSettings {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return self.value
    }

    /// The settings in one chat (`EnginePeer.Id.toInt64()`).
    public func current(for peerId: Int64) -> GhostSettings {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return self.value.applying(self.chatsValue[peerId])
    }

    public var signal: Signal<GhostSettings, NoError> {
        return self.promise.get()
    }

    /// Every change, without the current value.
    public var changes: Signal<Void, NoError> {
        return self.changesPipe.signal()
    }

    /// When the ghost mode turns off by itself.
    public var until: Date? {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return self.untilValue.map { Date(timeIntervalSince1970: $0) }
    }

    /// Switching the mode by hand also drops its timer.
    public func set(_ toggle: GhostToggle, _ value: Bool) {
        self.update(toggle, value, until: toggle == .enabled ? .some(nil) : nil)
    }

    public func enable(for duration: Double) {
        let until = Date().timeIntervalSince1970 + duration
        self.update(.enabled, true, until: until)
        self.scheduleEnd(until: until)
    }

    /// `until`: nil keeps the timer, `.some(nil)` drops it.
    private func update(_ toggle: GhostToggle, _ value: Bool, until: Double??) {
        self.lock.lock()
        self.value = self.value.setting(toggle, value)
        if let until {
            self.untilValue = until
        }
        let updated = self.value
        let updatedUntil = self.untilValue
        self.lock.unlock()
        let defaults = UserDefaults.standard
        for toggle in GhostToggle.allCases {
            defaults.set(updated.isOn(toggle), forKey: toggle.rawValue)
        }
        if let updatedUntil {
            defaults.set(updatedUntil, forKey: ZXCGhost.untilKey)
        } else {
            defaults.removeObject(forKey: ZXCGhost.untilKey)
        }
        self.promise.set(updated)
        self.changesPipe.putNext(Void())
    }

    /// By the wall clock: while the app sleeps the time goes on, and the end comes when it wakes up.
    private func scheduleEnd(until: Double) {
        let deadline = DispatchWallTime.now() + max(0.0, until - Date().timeIntervalSince1970)
        DispatchQueue.main.asyncAfter(wallDeadline: deadline) { [weak self] in
            guard let self else {
                return
            }
            self.lock.lock()
            let isCurrent = self.untilValue == until
            self.lock.unlock()
            // Another timer, or none, was set since.
            if isCurrent {
                self.set(.enabled, false)
            }
        }
    }

    public func mode(for peerId: Int64) -> GhostChatMode? {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return self.chatsValue[peerId]
    }

    public func setMode(_ mode: GhostChatMode?, for peerId: Int64) {
        self.lock.lock()
        self.chatsValue[peerId] = mode
        let stored = self.chatsValue.stored
        self.lock.unlock()
        UserDefaults.standard.set(stored, forKey: ZXCGhost.chatsKey)
        self.changesPipe.putNext(Void())
    }
}
