import Foundation

/// The track Spotify plays now.
public struct NowPlaying: Equatable {
    public let title: String
    public let artist: String
    let coverUrl: URL?
    let pageUrl: URL?
    let duration: Double
    /// Where the track was at `time` (the system's uptime).
    let position: Double
    let time: Double

    init(title: String, artist: String, coverUrl: URL? = nil, pageUrl: URL? = nil, duration: Double = 0.0, position: Double = 0.0, time: Double = 0.0) {
        self.title = title
        self.artist = artist
        self.coverUrl = coverUrl
        self.pageUrl = pageUrl
        self.duration = duration
        self.position = position
        self.time = time
    }

    /// From the answer of `/me/player/currently-playing`; nil on a pause, an ad or a podcast.
    init?(response: Data, time: Double) {
        struct Response: Decodable {
            struct Item: Decodable {
                struct Artist: Decodable {
                    let name: String
                }

                struct Album: Decodable {
                    struct Image: Decodable {
                        let url: String
                        let width: Int?
                    }

                    let images: [Image]?
                }

                let name: String
                let artists: [Artist]?
                let album: Album?
                let external_urls: [String: String]?
                let duration_ms: Double?
            }

            let is_playing: Bool
            let progress_ms: Double?
            let item: Item?
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: response), response.is_playing, let item = response.item, let artists = item.artists else {
            return nil
        }
        // The largest comes first. The smallest one that is sharp in the card is enough.
        let images = item.album?.images ?? []
        let cover = images.last(where: { ($0.width ?? 0) >= 228 }) ?? images.first
        self.init(
            title: item.name,
            artist: artists.map(\.name).joined(separator: ", "),
            coverUrl: cover.flatMap { NowPlaying.secureUrl($0.url) },
            pageUrl: item.external_urls?["spotify"].flatMap(NowPlaying.secureUrl),
            duration: (item.duration_ms ?? 0.0) / 1000.0,
            position: (response.progress_ms ?? 0.0) / 1000.0,
            time: time
        )
    }

    private static func secureUrl(_ string: String) -> URL? {
        return URL(string: string).flatMap { $0.scheme == "https" ? $0 : nil }
    }

    func position(at time: Double) -> Double {
        return max(0.0, min(self.duration, self.position + time - self.time))
    }

    /// Seconds until the next request: soon after the track's end, so that the next one does not come late.
    func nextRequest(interval: Double) -> Double {
        guard self.duration > 0.0 else {
            return interval
        }
        return max(3.0, min(interval, self.duration - self.position + 1.0))
    }

    static func clock(_ seconds: Double) -> String {
        let seconds = Int(seconds)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// One line for the profile, at most `limit` UTF-16 units: the artists are cut first.
    func line(limit: Int) -> String {
        let start = "🎧 " + NowPlaying.singleLine(self.title)
        let artist = NowPlaying.singleLine(self.artist)
        let separator = " — "
        // A few letters of a name say nothing.
        if !artist.isEmpty, limit - start.utf16.count - separator.utf16.count >= min(artist.utf16.count, 8) {
            return NowPlaying.cut(start + separator + artist, limit: limit)
        }
        return NowPlaying.cut(start, limit: limit)
    }

    /// The server joins spaces too, and the text is later compared with its copy.
    private static func singleLine(_ text: String) -> String {
        return text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func cut(_ text: String, limit: Int) -> String {
        guard text.utf16.count > limit else {
            return text
        }
        var result = text
        while !result.isEmpty && result.utf16.count > limit - 1 {
            result.removeLast()
        }
        while result.last == " " {
            result.removeLast()
        }
        return result + "…"
    }
}

/// The user's own "About" text while a track stands in its place. Stored, so that it comes back after a crash too.
struct AboutRecord: Codable, Equatable {
    var original: String
    /// What was put in its place: the last text, and the one before in case the last did not reach the server.
    var shown: [String]
}

enum AboutPlan {
    /// The text to send, if any, and the record to store before it is sent. `current` comes from the server; `line` is nil
    /// when nothing plays.
    static func step(current: String, record: AboutRecord?, line: String?) -> (send: String?, record: AboutRecord?) {
        let current = current.trimmingCharacters(in: .whitespacesAndNewlines)
        // Anything else was written by the user since, and is the text to keep.
        let ours = record.flatMap { $0.shown.contains(current) ? $0 : nil }
        guard let line else {
            return (ours?.original, ours)
        }
        if current == line {
            return (nil, ours)
        }
        return (line, AboutRecord(original: ours?.original ?? current, shown: ours == nil ? [line] : [current, line]))
    }
}
