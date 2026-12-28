import Foundation

// MARK: zxcgram
// Sideloading tools do not always register the app group. The main app then keeps its data in its own sandbox.

// Resolved once: every caller in the process must agree on the location.
private let resolvedDataContainerUrl: URL? = {
    let fileManager = FileManager.default
    let fallbackUrl = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("zxcgram-container", isDirectory: true)
    let result = zxcSelectDataContainer(
        groupUrl: fileManager.containerURL(forSecurityApplicationGroupIdentifier: sgAppGroupIdentifier()),
        fallbackUrl: fallbackUrl,
        isExtension: Bundle.main.bundlePath.hasSuffix(".appex"),
        hasData: { url in
            return fileManager.fileExists(atPath: url.appendingPathComponent("telegram-data").path)
        }
    )
    if let result, result == fallbackUrl {
        try? fileManager.createDirectory(at: result, withIntermediateDirectories: true, attributes: nil)
    }
    return result
}()

public func zxcDataContainerUrl() -> URL? {
    return resolvedDataContainerUrl
}
