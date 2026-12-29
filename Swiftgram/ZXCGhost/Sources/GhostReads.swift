/// What to do with a read that is about to be sent.
public enum GhostReadPush: Equatable {
    /// The ghost mode has nothing to do with this chat: send it as upstream does.
    case untouched
    /// Send the read only up to this mark.
    case send(Int32)
    /// Send nothing, and do not ask again until the chat is read further.
    case withhold

    /// The mark to send for a read up to `mark`.
    public func limiting(_ mark: Int32) -> Int32 {
        if case let .send(limit) = self {
            return min(limit, mark)
        }
        return mark
    }
}

/// The reads the server was not told about, for one account. A mark is a message id, or a date in a secret chat.
public struct GhostReads: Codable, Equatable {
    struct Slot: Codable, Equatable {
        var peerId: Int64
        /// 0: the chat itself.
        var threadId: Int64
        /// Read here, not sent.
        var withheld: Int32
        /// The user allowed to send up to here. Kept until it is sent, so that a restart does not lose it.
        var released: Int32
    }

    private var slots: [Slot]

    public init() {
        self.slots = []
    }

    private func index(_ peerId: Int64, _ threadId: Int64) -> Int? {
        return self.slots.firstIndex(where: { $0.peerId == peerId && $0.threadId == threadId })
    }

    private mutating func update(_ peerId: Int64, _ threadId: Int64, _ f: (inout Slot) -> Void) {
        let index = self.index(peerId, threadId)
        var slot = index.map { self.slots[$0] } ?? Slot(peerId: peerId, threadId: threadId, withheld: 0, released: 0)
        f(&slot)
        let isEmpty = slot.withheld <= 0 && slot.released <= 0
        if let index {
            if isEmpty {
                self.slots.remove(at: index)
            } else {
                self.slots[index] = slot
            }
        } else if !isEmpty {
            self.slots.append(slot)
        }
    }

    /// Decides about a read up to `mark`, and remembers what is withheld.
    ///
    /// A read withheld earlier stays withheld when the ghost mode is off: only a read of newer messages, which is the
    /// user's own action, or a release sends it.
    public mutating func push(peerId: Int64, threadId: Int64 = 0, mark: Int32, hidesReads: Bool) -> GhostReadPush {
        guard mark > 0 else {
            return .untouched
        }
        let slot = self.index(peerId, threadId).map { self.slots[$0] }
        guard hidesReads || slot != nil else {
            return .untouched
        }
        let released = slot?.released ?? 0
        if released >= mark || (!hidesReads && mark > (slot?.withheld ?? 0)) {
            return .send(mark)
        }
        self.update(peerId, threadId) { $0.withheld = max($0.withheld, mark) }
        return released > 0 ? .send(released) : .withhold
    }

    /// The server has the read up to `mark`.
    public mutating func sent(peerId: Int64, threadId: Int64 = 0, mark: Int32) {
        self.update(peerId, threadId) { slot in
            if slot.withheld <= mark {
                slot.withheld = 0
            }
            if slot.released <= mark {
                slot.released = 0
            }
        }
    }

    /// The user wants the read up to `mark` sent. False when there is nothing to do beyond upstream's own push.
    public mutating func release(peerId: Int64, threadId: Int64 = 0, mark: Int32, hidesReads: Bool) -> Bool {
        guard mark > 0, hidesReads || self.index(peerId, threadId) != nil else {
            return false
        }
        self.update(peerId, threadId) { $0.released = max($0.released, mark) }
        return true
    }

    /// The withheld reads of a chat by thread (0: the chat itself), without those already released. `threadId` nil:
    /// the chat and all its threads.
    public func withheld(peerId: Int64, threadId: Int64? = nil) -> [Int64: Int32] {
        var result: [Int64: Int32] = [:]
        for slot in self.slots where slot.peerId == peerId && (threadId == nil || slot.threadId == threadId) {
            if slot.withheld > slot.released {
                result[slot.threadId] = slot.withheld
            }
        }
        return result
    }
}
