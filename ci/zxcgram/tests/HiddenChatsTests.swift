@main
struct HiddenChatsTests {
    static func main() {
        var chats = HiddenChats(stored: ["5", "-7", "rubbish"])
        precondition(chats.ids == [5, -7])
        precondition(chats.needsUnlock(5) && !chats.needsUnlock(6))

        chats.unlock()
        precondition(!chats.needsUnlock(5))
        chats.lock()
        precondition(chats.needsUnlock(5))

        chats.set(6, isHidden: true)
        chats.set(5, isHidden: false)
        precondition(!chats.needsUnlock(5) && chats.needsUnlock(6))
        precondition(chats.stored == ["-7", "6"])
        precondition(HiddenChats(stored: chats.stored) == chats)
        print("Hidden chats: ok")
    }
}
