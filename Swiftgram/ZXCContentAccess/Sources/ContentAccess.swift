public enum ContentAction: CaseIterable {
    /// Text only. Copying a picture is `save`.
    case copy
    /// Inside Telegram.
    case forward
    /// To Photos, to a file or as a picture to the clipboard, by the user's own tap.
    case save
    /// To Photos, without a tap.
    case autosave
    /// To another app.
    case share
    /// Screenshot and screen recording.
    case capture
}

/// Whose limit it is.
public enum ContentOrigin {
    /// The user's own switch, the only one they can turn off here.
    case me
    /// The other side of the chat, the chat's owner or the sender.
    case owner
    /// The server's mark or Telegram's own rule.
    case telegram
}

/// The user's own switch is last, so it is named only when nothing else forbids.
public enum ContentReason: CaseIterable {
    case message
    case group
    case channel
    case peer
    case secretChat
    case timer
    case paid
    case verificationCodes
    case me

    public var origin: ContentOrigin {
        switch self {
        case .me:
            return .me
        case .peer, .group, .channel, .timer:
            return .owner
        case .message, .secretChat, .paid, .verificationCodes:
            return .telegram
        }
    }

    /// The same as Telegram's own checks in the message menu, the gallery and the chat.
    func denies(_ action: ContentAction) -> Bool {
        switch self {
        case .message, .group, .channel, .peer, .me:
            return true
        case .secretChat:
            return action == .forward || action == .autosave || action == .capture
        case .timer:
            return action != .copy
        case .paid:
            return action != .copy && action != .forward
        case .verificationCodes:
            return action == .capture
        }
    }

    /// nil: not known yet.
    func holds(in facts: ContentFacts) -> Bool? {
        switch self {
        case .message:
            return facts.message
        case .group:
            return facts.group
        case .channel:
            return facts.channel
        case .peer:
            return facts.peer
        case .secretChat:
            return facts.secretChat
        case .timer:
            return facts.timer
        case .paid:
            return facts.paid
        case .verificationCodes:
            return facts.verificationCodes
        case .me:
            return facts.me
        }
    }
}

public enum ContentDecision: Equatable {
    /// Nothing the client knows forbids it. The server may still refuse.
    case allowed
    case denied(ContentReason)
    /// The chat's data is not loaded. Not a permission.
    case unknown
}

/// Every known limit on the action, the user's own one last.
public func contentDenials(_ action: ContentAction, facts: ContentFacts) -> [ContentReason] {
    return ContentReason.allCases.filter { $0.denies(action) && $0.holds(in: facts) == true }
}

public func contentDecision(_ action: ContentAction, facts: ContentFacts) -> ContentDecision {
    if let reason = contentDenials(action, facts: facts).first {
        return .denied(reason)
    }
    let isIncomplete = ContentReason.allCases.contains { $0.denies(action) && $0.holds(in: facts) == nil }
    return isIncomplete ? .unknown : .allowed
}
