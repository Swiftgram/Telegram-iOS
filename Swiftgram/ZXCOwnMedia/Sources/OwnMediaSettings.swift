import Foundation

/// The accounts that keep what they send with a timer, by `EnginePeer.Id.toInt64()`. Off for a new account. Nothing
/// leaves the device.
public final class ZXCOwnMediaSettings {
    public static let shared = ZXCOwnMediaSettings(defaults: .standard)

    private static let key = "zxcOwnTimedMediaAccounts"

    private let defaults: UserDefaults
    private let lock = NSLock()

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    private var accounts: Set<String> {
        return Set(self.defaults.stringArray(forKey: ZXCOwnMediaSettings.key) ?? [])
    }

    public func savesTimed(_ account: Int64) -> Bool {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return self.accounts.contains(String(account))
    }

    public func setSavesTimed(_ account: Int64, _ value: Bool) {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        var accounts = self.accounts
        if value {
            accounts.insert(String(account))
        } else {
            accounts.remove(String(account))
        }
        self.defaults.set(accounts.sorted(), forKey: ZXCOwnMediaSettings.key)
    }
}
