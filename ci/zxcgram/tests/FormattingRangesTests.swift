// Compiled together with FormattingRanges.swift by the checks job.
@main
struct FormattingRangesTests {
    static func main() {
        func check(_ text: String, occupied: [String] = [], _ expected: [String], line: UInt = #line) {
            let units = Array(text.utf16)
            func range(of part: String) -> Range<Int> {
                let part = Array(part.utf16)
                let start = (0 ... units.count - part.count).first { Array(units[$0 ..< $0 + part.count]) == part }!
                return start ..< start + part.count
            }
            let ranges = zxcFormattingRanges(text: text, occupied: occupied.map(range(of:)))
            let result = ranges.map { String(decoding: units[$0], as: UTF16.self) }
            precondition(result == expected, "line \(line): got \(result)")
            // A message can pass through the same code twice.
            precondition(zxcFormattingRanges(text: text, occupied: occupied.map(range(of:)) + ranges).isEmpty, "line \(line): not stable")
        }

        check("привет, как дела?", ["привет, как дела?"])
        check("  привет\nмир \n", ["привет\nмир"])
        check("смотри https://t.me/a и ответь", occupied: ["https://t.me/a"], ["смотри", "и ответь"])
        check("@user привет", occupied: ["@user"], ["привет"])
        // Emoji take two UTF-16 units.
        check("😀 да 😀 @user нет", occupied: ["@user"], ["😀 да 😀", "нет"])
        check("😀😀", [])
        check("https://t.me/a !", occupied: ["https://t.me/a"], [])
        check("жирный и нет", occupied: ["жирный"], ["и нет"])
        check("123", ["123"])
        check("/start abc", [])
        precondition(zxcFormattingRanges(text: "", occupied: []).isEmpty)
        // Ranges outside the text are ignored.
        precondition(zxcFormattingRanges(text: "да", occupied: [5 ..< 9, 1 ..< 7]) == [0 ..< 1])
        print("FormattingRangesTests passed")
    }
}
