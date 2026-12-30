@main
struct EditHistoryTests {
    static func main() {
        let on = ZXCEditHistoryRule(savesEdits: true)
        let first = ZXCMessageVersion(text: "one", date: 10)
        let second = ZXCMessageVersion(text: "two", date: 20)

        precondition(on.versions(stored: [], previous: first, updatedText: "two", hasTimer: false, isFromBot: false) == [first])
        precondition(on.versions(stored: [first], previous: second, updatedText: "three", hasTimer: false, isFromBot: false) == [first, second])

        // The text is the same: a reaction, a link preview or a view counter changed.
        precondition(on.versions(stored: [first], previous: second, updatedText: "two", hasTimer: false, isFromBot: false) == [first])
        // A caption was added to a photo: there was no text before.
        precondition(on.versions(stored: [], previous: ZXCMessageVersion(text: "", date: 10), updatedText: "two", hasTimer: false, isFromBot: false).isEmpty)
        precondition(on.versions(stored: [], previous: first, updatedText: "two", hasTimer: false, isFromBot: true).isEmpty)

        // Nothing stays of a message with a timer, whatever was stored.
        precondition(on.versions(stored: [first], previous: second, updatedText: "three", hasTimer: true, isFromBot: false).isEmpty)

        // Turned off: nothing new, and what was kept stays.
        let off = ZXCEditHistoryRule(savesEdits: false)
        precondition(off.versions(stored: [first], previous: second, updatedText: "three", hasTimer: false, isFromBot: false) == [first])

        let many = (0 ..< Int32(ZXCEditHistoryRule.limit)).map { ZXCMessageVersion(text: "\($0)", date: $0) }
        let capped = on.versions(stored: many, previous: second, updatedText: "three", hasTimer: false, isFromBot: false)
        precondition(capped.count == ZXCEditHistoryRule.limit && capped.first == many[1] && capped.last == second)
        print("Edit history: ok")
    }
}
