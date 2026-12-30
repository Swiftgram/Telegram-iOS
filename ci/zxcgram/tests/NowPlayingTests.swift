import Foundation

@main
struct NowPlayingTests {
    static func main() {
        answers()
        lines()
        about()
        print("Now playing: ok")
    }

    static func parse(_ json: String) -> NowPlaying? {
        return NowPlaying(response: Data(json.utf8))
    }

    static func answers() {
        let track = parse(#"{"is_playing": true, "progress_ms": 1, "item": {"name": "Song", "artists": [{"name": "A"}, {"name": "B"}]}}"#)
        precondition(track == NowPlaying(title: "Song", artist: "A, B"))
        precondition(parse(#"{"is_playing": false, "item": {"name": "Song", "artists": [{"name": "A"}]}}"#) == nil)
        precondition(parse(#"{"is_playing": true, "item": null}"#) == nil)
        precondition(parse(#"{"is_playing": true, "item": {"name": "Episode"}}"#) == nil)
        precondition(parse("") == nil)
    }

    static func lines() {
        precondition(NowPlaying(title: "Song", artist: "Artist").line(limit: 70) == "🎧 Song — Artist")
        precondition(NowPlaying(title: " Two \n lines ", artist: "").line(limit: 70) == "🎧 Two lines")
        for length in 1 ... 90 {
            let line = NowPlaying(title: String(repeating: "т", count: length), artist: String(repeating: "Имя ", count: 20)).line(limit: 70)
            precondition(line.utf16.count <= 70 && line.hasPrefix("🎧 т") && !line.contains(" …"))
        }
        // An emoji is not cut in half.
        precondition(NowPlaying(title: String(repeating: "👨‍👩‍👧", count: 20), artist: "").line(limit: 70).hasSuffix("👨‍👩‍👧…"))
    }

    static func about() {
        // Shown, changed, returned.
        let first = AboutPlan.step(current: "me", record: nil, line: "one")
        precondition(first.send == "one" && first.record == AboutRecord(original: "me", shown: ["one"]))
        let second = AboutPlan.step(current: "one", record: first.record, line: "two")
        precondition(second.send == "two" && second.record == AboutRecord(original: "me", shown: ["one", "two"]))
        let end = AboutPlan.step(current: "two", record: second.record, line: nil)
        precondition(end.send == "me" && end.record == second.record)
        let done = AboutPlan.step(current: "me", record: end.record, line: nil)
        precondition(done.send == nil && done.record == nil)

        // The second track did not reach the server: the first is still ours, not the user's text.
        precondition(AboutPlan.step(current: "one", record: second.record, line: nil).send == "me")
        precondition(AboutPlan.step(current: "one", record: second.record, line: "three").record == AboutRecord(original: "me", shown: ["one", "three"]))

        // Nothing to send again.
        let same = AboutPlan.step(current: "two", record: second.record, line: "two")
        precondition(same.send == nil && same.record == second.record)

        // The user wrote a new text meanwhile: it is never replaced with the old one.
        let edited = AboutPlan.step(current: "new me", record: second.record, line: nil)
        precondition(edited.send == nil && edited.record == nil)
        precondition(AboutPlan.step(current: "new me", record: second.record, line: "three").record?.original == "new me")

        // An empty text comes back as an empty one.
        let empty = AboutPlan.step(current: "", record: nil, line: "one")
        precondition(AboutPlan.step(current: "one", record: empty.record, line: nil).send == "")
        precondition(AboutPlan.step(current: "me", record: nil, line: nil).send == nil)
    }
}
