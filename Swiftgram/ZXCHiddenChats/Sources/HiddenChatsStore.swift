import Foundation
import UIKit
import LocalAuthentication
import SwiftSignalKit

/// The hidden chats, the same for every account. They are hidden on this device only: nothing is encrypted, and Telegram
/// on other devices shows them.
public final class ZXCHiddenChats {
    public static let shared = ZXCHiddenChats()

    private static let key = "zxcHiddenChats"

    private let lock = NSLock()
    private var value: HiddenChats
    private let promise: ValuePromise<Set<Int64>>
    private var onLock: [() -> Void] = []

    private init() {
        self.value = HiddenChats(stored: UserDefaults.standard.stringArray(forKey: ZXCHiddenChats.key) ?? [])
        self.promise = ValuePromise(self.value.ids, ignoreRepeated: true)
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.relock()
        }
    }

    private func with<T>(_ f: (inout HiddenChats) -> T) -> T {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return f(&self.value)
    }

    public var ids: Set<Int64> {
        return self.with { $0.ids }
    }

    public var signal: Signal<Set<Int64>, NoError> {
        return self.promise.get()
    }

    public func isHidden(_ id: Int64) -> Bool {
        return self.with { $0.ids.contains(id) }
    }

    /// Whether opening the chat has to ask for Face ID first.
    public func needsUnlock(_ id: Int64) -> Bool {
        return self.with { $0.needsUnlock(id) }
    }

    public func set(_ id: Int64, isHidden: Bool) {
        let value = self.with { value -> HiddenChats in
            value.set(id, isHidden: isHidden)
            return value
        }
        UserDefaults.standard.set(value.stored, forKey: ZXCHiddenChats.key)
        self.promise.set(value.ids)
    }

    /// Face ID, Touch ID or the device's passcode. Without a passcode there is nothing to ask.
    public var canAuthenticate: Bool {
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// Main queue. Asks once until the app goes to the background. `completion` runs only when the owner is confirmed.
    public func unlock(reason: String, completion: @escaping () -> Void) {
        if self.with({ $0.isUnlocked }) || !self.canAuthenticate {
            self.with { $0.unlock() }
            completion()
            return
        }
        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { [weak self] success, _ in
            DispatchQueue.main.async {
                // A context that is gone cancels its question.
                context.invalidate()
                guard let self, success else {
                    return
                }
                self.with { $0.unlock() }
                completion()
            }
        }
    }

    /// Main queue. `f` runs once, when the app next goes to the background: it closes what was opened.
    public func whenLocked(_ f: @escaping () -> Void) {
        self.onLock.append(f)
    }

    private func relock() {
        self.with { $0.lock() }
        let actions = self.onLock
        self.onLock = []
        for action in actions {
            action()
        }
    }
}
