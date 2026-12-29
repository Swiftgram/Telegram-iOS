/// The ghost mode's switches. The names are the UserDefaults keys.
public enum GhostToggle: String, CaseIterable {
    case enabled = "zxcGhostEnabled"
    case hideReads = "zxcGhostHideReads"
    case hideOnline = "zxcGhostHideOnline"
    case hideTyping = "zxcGhostHideTyping"
    case hideStoryViews = "zxcGhostHideStoryViews"
    case offlineAfterSending = "zxcGhostOfflineAfterSending"
    case readOnReply = "zxcGhostReadOnReply"

    /// What the main switch turns on when nothing was chosen before.
    static let hiding: [GhostToggle] = [.hideReads, .hideOnline, .hideTyping, .hideStoryViews]
}

public struct GhostSettings: Equatable {
    private var on: Set<GhostToggle>

    public init(on: Set<GhostToggle> = []) {
        self.on = on
    }

    /// The position of a switch in the settings, whether or not the main one is on.
    public func isOn(_ toggle: GhostToggle) -> Bool {
        return self.on.contains(toggle)
    }

    public func setting(_ toggle: GhostToggle, _ value: Bool) -> GhostSettings {
        var on = self.on
        if value {
            on.insert(toggle)
            if toggle == .enabled && on.isDisjoint(with: GhostToggle.hiding) {
                on.formUnion(GhostToggle.hiding)
            }
        } else {
            on.remove(toggle)
        }
        return GhostSettings(on: on)
    }

    private func applies(_ toggle: GhostToggle) -> Bool {
        return self.on.contains(.enabled) && self.on.contains(toggle)
    }

    public var isEnabled: Bool { return self.on.contains(.enabled) }
    public var hidesReads: Bool { return self.applies(.hideReads) }
    public var hidesOnline: Bool { return self.applies(.hideOnline) }
    public var hidesTyping: Bool { return self.applies(.hideTyping) }
    public var hidesStoryViews: Bool { return self.applies(.hideStoryViews) }
    public var goesOfflineAfterSending: Bool { return self.applies(.offlineAfterSending) }
    public var readsOnReply: Bool { return self.hidesReads && self.applies(.readOnReply) }

    /// Playing a voice or video message tells its sender. One-time and self-destructing media always tells: the ghost
    /// mode must not help to keep it.
    public func hidesPlayback(isSelfDestructing: Bool) -> Bool {
        return self.hidesReads && !isSelfDestructing
    }
}
