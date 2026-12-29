/// Whether a message that the server deleted stays on this device.
struct ZXCDeletedMessageRule {
    struct Message {
        /// Kept by an earlier decision.
        var isKept: Bool = false
        /// A sent message of a private chat, a group or a channel: not a secret chat's, not a scheduled one.
        var isRegular: Bool = true
        /// One-time, self-destructing, or under a chat's auto-delete timer.
        var hasTimer: Bool = false
        /// "X joined the group", or media that has already expired.
        var isService: Bool = false
        var isInBotChat: Bool = false
    }

    var savesDeleted: Bool
    var savesInBotChats: Bool

    func keeps(_ message: Message) -> Bool {
        // A timer is the sender's choice made in advance: such a message always goes.
        guard message.isRegular && !message.hasTimer else {
            return false
        }
        // Only the user removes a kept message, whatever the settings are now.
        if message.isKept {
            return true
        }
        return self.savesDeleted && !message.isService && (self.savesInBotChats || !message.isInBotChat)
    }
}
