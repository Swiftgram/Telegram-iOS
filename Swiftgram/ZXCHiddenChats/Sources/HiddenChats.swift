/// The chats taken out of the list, by peer id, and whether they may be opened now.
struct HiddenChats: Equatable {
    private(set) var ids: Set<Int64>
    private(set) var isUnlocked: Bool = false

    /// From what `stored` gave; anything that is not an id is left out.
    init(stored: [String]) {
        self.ids = Set(stored.compactMap { Int64($0) })
    }

    var stored: [String] {
        return self.ids.sorted().map { String($0) }
    }

    func needsUnlock(_ id: Int64) -> Bool {
        return !self.isUnlocked && self.ids.contains(id)
    }

    mutating func set(_ id: Int64, isHidden: Bool) {
        if isHidden {
            self.ids.insert(id)
        } else {
            self.ids.remove(id)
        }
    }

    mutating func unlock() {
        self.isUnlocked = true
    }

    mutating func lock() {
        self.isUnlocked = false
    }
}
