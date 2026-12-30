/// A text that a message had before it was edited.
public struct ZXCMessageVersion: Equatable {
    public let text: String
    /// When the message got this text.
    public let date: Int32

    public init(text: String, date: Int32) {
        self.text = text
        self.date = date
    }
}

/// What to remember when the server replaces a message.
struct ZXCEditHistoryRule {
    /// A message edited all the time (a counter, a live score) keeps only its last versions.
    static let limit = 50

    var savesEdits: Bool

    /// The versions to store on the updated message, the oldest first.
    func versions(stored: [ZXCMessageVersion], previous: ZXCMessageVersion, updatedText: String, hasTimer: Bool, isFromBot: Bool) -> [ZXCMessageVersion] {
        // One-time, self-destructing and auto-deleted messages leave nothing behind.
        guard !hasTimer else {
            return []
        }
        guard self.savesEdits && !isFromBot && !previous.text.isEmpty && previous.text != updatedText else {
            return stored
        }
        return Array((stored + [previous]).suffix(ZXCEditHistoryRule.limit))
    }
}
