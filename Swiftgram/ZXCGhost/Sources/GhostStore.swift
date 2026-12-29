import Foundation
import SwiftSignalKit

/// The ghost mode's settings, the same for every account. Nothing leaves the device.
public final class ZXCGhost {
    public static let shared = ZXCGhost()

    private let lock = NSLock()
    private var value: GhostSettings
    private let promise: ValuePromise<GhostSettings>
    private let changesPipe = ValuePipe<Void>()

    private init() {
        let on = GhostToggle.allCases.filter { UserDefaults.standard.bool(forKey: $0.rawValue) }
        self.value = GhostSettings(on: Set(on))
        self.promise = ValuePromise(self.value, ignoreRepeated: true)
    }

    public var current: GhostSettings {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return self.value
    }

    public var signal: Signal<GhostSettings, NoError> {
        return self.promise.get()
    }

    /// Every change, without the current value.
    public var changes: Signal<Void, NoError> {
        return self.changesPipe.signal()
    }

    public func set(_ toggle: GhostToggle, _ value: Bool) {
        self.lock.lock()
        self.value = self.value.setting(toggle, value)
        let updated = self.value
        self.lock.unlock()
        for toggle in GhostToggle.allCases {
            UserDefaults.standard.set(updated.isOn(toggle), forKey: toggle.rawValue)
        }
        self.promise.set(updated)
        self.changesPipe.putNext(Void())
    }
}
