// Imports nothing: the checks job compiles this file on Linux.

/// The parts of an outgoing text to send as monospace, in UTF-16 offsets.
///
/// Telegram does not combine monospace with other formatting, so `occupied` (links, mentions, custom emoji, bold and
/// so on) stays as it is and only the text between those ranges is returned, without the whitespace around it.
/// Parts without a letter or a digit are left out: a message of emoji alone keeps its large emoji.
/// Bot commands are not touched.
public func zxcMonospaceRanges(text: String, occupied: [Range<Int>]) -> [Range<Int>] {
    guard !text.hasPrefix("/") else {
        return []
    }
    var isOccupied = Array(repeating: false, count: text.utf16.count)
    for range in occupied {
        for index in range.clamped(to: 0 ..< isOccupied.count) {
            isOccupied[index] = true
        }
    }

    var result: [Range<Int>] = []
    var current: Range<Int>?
    var hasContent = false
    func commit() {
        if let current, hasContent {
            result.append(current)
        }
        current = nil
        hasContent = false
    }

    var offset = 0
    for scalar in text.unicodeScalars {
        let end = offset + (scalar.value > 0xffff ? 2 : 1)
        if isOccupied[offset] {
            commit()
        } else if !scalar.properties.isWhitespace {
            current = (current?.lowerBound ?? offset) ..< end
            if scalar.properties.isAlphabetic || scalar.properties.numericType != nil {
                hasContent = true
            }
        }
        offset = end
    }
    commit()
    return result
}
