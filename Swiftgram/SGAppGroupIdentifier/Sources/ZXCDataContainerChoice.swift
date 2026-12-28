import Foundation

// MARK: zxcgram
// A file of its own: the checks job compiles it on Linux, which has no app groups.

/// Picks where the main app keeps its data. A location that already holds data wins, so that re-signing the app
/// with or without the app group does not hide an existing login.
public func zxcSelectDataContainer(groupUrl: URL?, fallbackUrl: URL?, isExtension: Bool, hasData: (URL) -> Bool) -> URL? {
    guard !isExtension else {
        // An extension's sandbox is not the app's: there is nothing to fall back to.
        return groupUrl
    }
    if let groupUrl, hasData(groupUrl) {
        return groupUrl
    }
    if let fallbackUrl, hasData(fallbackUrl) {
        return fallbackUrl
    }
    return groupUrl ?? fallbackUrl
}
