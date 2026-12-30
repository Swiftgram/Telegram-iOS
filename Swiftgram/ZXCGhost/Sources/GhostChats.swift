/// A chat's own choice, over the main settings.
public enum GhostChatMode: Int {
    case always = 1
    case never = 2
}

/// The chats that do not follow the main settings, by peer id.
public struct GhostChats: Equatable {
    private var modes: [Int64: GhostChatMode]

    public init() {
        self.modes = [:]
    }

    /// From what `stored` gave; anything unknown is left out.
    public init(stored: [String: Int]) {
        self.modes = [:]
        for (key, value) in stored {
            if let peerId = Int64(key), let mode = GhostChatMode(rawValue: value) {
                self.modes[peerId] = mode
            }
        }
    }

    public var stored: [String: Int] {
        return Dictionary(uniqueKeysWithValues: self.modes.map { (String($0.key), $0.value.rawValue) })
    }

    public subscript(peerId: Int64) -> GhostChatMode? {
        get {
            return self.modes[peerId]
        }
        set {
            self.modes[peerId] = newValue
        }
    }
}

public extension GhostSettings {
    private static let perChat: [GhostToggle] = [.hideReads, .hideTyping, .hideStoryViews]

    /// The settings in a chat with this mode. Online is one for the whole account, so no chat changes it.
    func applying(_ mode: GhostChatMode?) -> GhostSettings {
        var result = self
        switch mode {
        case nil:
            break
        case .always:
            if !self.isEnabled {
                // Only this chat's hiding turns on, not what the main switch would add.
                result = result.setting(.hideOnline, false).setting(.offlineAfterSending, false)
            }
            for toggle in GhostSettings.perChat {
                result = result.setting(toggle, true)
            }
            result = result.setting(.enabled, true)
        case .never:
            for toggle in GhostSettings.perChat {
                result = result.setting(toggle, false)
            }
        }
        return result
    }
}

/// The ghost mode for a limited time.
public enum GhostTimer {
    /// `until` and `now` in seconds since 1970; `until` nil: no limit.
    public static func isOver(until: Double?, now: Double) -> Bool {
        guard let until else {
            return false
        }
        return now >= until
    }
}
