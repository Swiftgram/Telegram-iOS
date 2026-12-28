import Foundation

// Compiled together with Swiftgram/SGAppGroupIdentifier/Sources by the checks job.
@main
struct DataContainerTests {
    static func main() {
        let group = URL(fileURLWithPath: "/group")
        let fallback = URL(fileURLWithPath: "/fallback")

        func check(_ expected: URL?, group groupUrl: URL?, isExtension: Bool = false, data: [URL] = [], line: UInt = #line) {
            let result = zxcSelectDataContainer(groupUrl: groupUrl, fallbackUrl: fallback, isExtension: isExtension, hasData: { data.contains($0) })
            precondition(result == expected, "line \(line): got \(String(describing: result))")
        }

        check(group, group: group)
        check(fallback, group: nil)
        // Signed without the group first, with it later: the login stays.
        check(fallback, group: group, data: [fallback])
        check(group, group: group, data: [group, fallback])
        check(nil, group: nil, isExtension: true, data: [fallback])
        check(group, group: group, isExtension: true, data: [fallback])
        print("DataContainerTests passed")
    }
}
