/// What the client knows about a message's protection. Every fact can only forbid; none gives permission.
public struct ContentFacts: Equatable {
    /// The server marked this message.
    public var message: Bool
    /// The switch of the basic group.
    public var group: Bool
    /// The switch of the channel or supergroup.
    public var channel: Bool
    /// The other side's switch in a private chat; nil while the chat's data is not loaded. False in other chats.
    public var peer: Bool?
    /// The user's own switch in a private chat; nil while the chat's data is not loaded. False in other chats.
    public var me: Bool?
    public var secretChat: Bool
    /// View-once or self-destructing media.
    public var timer: Bool
    public var paid: Bool
    /// Telegram's own chat with login codes.
    public var verificationCodes: Bool

    public init(message: Bool, group: Bool, channel: Bool, peer: Bool?, me: Bool?, secretChat: Bool, timer: Bool, paid: Bool, verificationCodes: Bool) {
        self.message = message
        self.group = group
        self.channel = channel
        self.peer = peer
        self.me = me
        self.secretChat = secretChat
        self.timer = timer
        self.paid = paid
        self.verificationCodes = verificationCodes
    }
}
