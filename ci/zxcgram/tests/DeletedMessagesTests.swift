// Compiled together with ZXCDeletedMessageRule.swift by the checks job.
@main
struct DeletedMessagesTests {
    typealias Message = ZXCDeletedMessageRule.Message

    static func main() {
        let off = ZXCDeletedMessageRule(savesDeleted: false, savesInBotChats: false)
        let on = ZXCDeletedMessageRule(savesDeleted: true, savesInBotChats: false)
        let withBots = ZXCDeletedMessageRule(savesDeleted: true, savesInBotChats: true)

        precondition(!off.keeps(Message()))
        precondition(on.keeps(Message()))
        precondition(!on.keeps(Message(isService: true)))

        precondition(!on.keeps(Message(isInBotChat: true)))
        precondition(withBots.keeps(Message(isInBotChat: true)))
        // The switch for bots does nothing alone.
        precondition(!ZXCDeletedMessageRule(savesDeleted: false, savesInBotChats: true).keeps(Message(isInBotChat: true)))

        // Turning the settings off does not lose what was kept.
        precondition(off.keeps(Message(isKept: true)))
        precondition(off.keeps(Message(isKept: true, isInBotChat: true)))

        // One-time and self-destructing messages and secret chats: never, even if marked.
        for isKept in [false, true] {
            precondition(!withBots.keeps(Message(isKept: isKept, hasTimer: true)))
            precondition(!withBots.keeps(Message(isKept: isKept, isRegular: false)))
        }
        print("DeletedMessagesTests passed")
    }
}
