import Foundation
import Postbox
import SwiftSignalKit
import MtProtoKit
internal import TelegramApi
import ZXCGhost

// The ghost mode's side of TelegramCore: every call marked `zxcgram` in the synchronization code ends here, and the
// decisions are `GhostSettings`' and `GhostReads`'.

private let ghostReadsKey: ValueBoxKey = {
    let key = ValueBoxKey(length: 4)
    // Far above upstream's `PreferencesKeyValues` and the app's keys, which start at 1000.
    key.setInt32(0, value: 0x5A584347)
    return key
}()

private func ghostReads(_ entry: PreferencesEntry?) -> GhostReads {
    return entry?.get(GhostReads.self) ?? GhostReads()
}

private func updateGhostReads<T>(transaction: Transaction, _ f: (inout GhostReads) -> T) -> T {
    let current = ghostReads(transaction.getPreferencesEntry(key: ghostReadsKey))
    var updated = current
    let result = f(&updated)
    if updated != current {
        transaction.updatePreferencesEntry(key: ghostReadsKey, { _ in
            return PreferencesEntry(updated)
        })
    }
    return result
}

private func readMark(_ readState: PeerReadState) -> Int32 {
    switch readState {
    case let .idBased(maxIncomingReadId, _, _, _, _):
        return maxIncomingReadId
    case let .indexBased(maxIncomingReadIndex, _, _, _):
        return maxIncomingReadIndex.timestamp
    }
}

private func localReadMark(transaction: Transaction, peerId: PeerId) -> Int32 {
    for (namespace, readState) in transaction.getPeerReadStates(peerId) ?? [] {
        if namespace == Namespaces.Message.Cloud || namespace == Namespaces.Message.SecretIncoming {
            return readMark(readState)
        }
    }
    return 0
}

// MARK: Reads

func zxcGhostReadPush(transaction: Transaction, peerId: PeerId, threadId: Int64 = 0, mark: Int32) -> GhostReadPush {
    let hidesReads = ZXCGhost.shared.current(for: peerId.toInt64()).hidesReads
    return updateGhostReads(transaction: transaction, { reads in
        return reads.push(peerId: peerId.toInt64(), threadId: threadId, mark: mark, hidesReads: hidesReads)
    })
}

func zxcGhostReadPush(transaction: Transaction, peerId: PeerId, readState: PeerReadState) -> GhostReadPush {
    return zxcGhostReadPush(transaction: transaction, peerId: peerId, mark: readMark(readState))
}

/// The read state to name in the request; what the push settles is still the whole local one.
func zxcGhostLimited(_ readState: PeerReadState, _ push: GhostReadPush) -> PeerReadState {
    switch readState {
    case let .idBased(maxIncomingReadId, maxOutgoingReadId, maxKnownId, count, markedUnread):
        return .idBased(maxIncomingReadId: push.limiting(maxIncomingReadId), maxOutgoingReadId: maxOutgoingReadId, maxKnownId: maxKnownId, count: count, markedUnread: markedUnread)
    case let .indexBased(maxIncomingReadIndex, maxOutgoingReadIndex, count, markedUnread):
        return .indexBased(maxIncomingReadIndex: MessageIndex(id: maxIncomingReadIndex.id, timestamp: push.limiting(maxIncomingReadIndex.timestamp)), maxOutgoingReadIndex: maxOutgoingReadIndex, count: count, markedUnread: markedUnread)
    }
}

/// Forgets what was withheld once the server has taken the request.
func zxcGhostReadSent<T, E>(postbox: Postbox, peerId: PeerId, threadId: Int64 = 0, push: GhostReadPush) -> (Signal<T, E>) -> Signal<T, E> {
    return { signal in
        guard case let .send(mark) = push else {
            return signal
        }
        return signal
        |> mapToSignal { value -> Signal<T, E> in
            return postbox.transaction { transaction -> T in
                updateGhostReads(transaction: transaction, { reads in
                    reads.sent(peerId: peerId.toInt64(), threadId: threadId, mark: mark)
                })
                return value
            }
            |> castError(E.self)
        }
    }
}

/// The user reads a chat, or a thread of it, on purpose ("Mark as Read", a swipe, a reply): sent even in the ghost
/// mode. `maxId` nil: up to the chat's local mark.
func zxcGhostReleaseRead(transaction: Transaction, peerId: PeerId, threadId: Int64 = 0, maxId: Int32? = nil) {
    let hidesReads = ZXCGhost.shared.current(for: peerId.toInt64()).hidesReads
    let mark = maxId ?? localReadMark(transaction: transaction, peerId: peerId)
    let released = updateGhostReads(transaction: transaction, { reads in
        return reads.release(peerId: peerId.toInt64(), threadId: threadId, mark: mark, hidesReads: hidesReads)
    })
    guard released else {
        return
    }
    if threadId != 0 {
        addPendingThreadRead(transaction: transaction, peerId: peerId, threadId: threadId, maxId: mark)
    } else {
        let thenSync: Bool
        switch transaction.getIncomingReadStateSynchronizationOperation(peerId) {
        case let .Push(_, value)?:
            thenSync = value
        case .Validate?:
            thenSync = true
        case nil:
            thenSync = false
        }
        transaction.setNeedsIncomingReadStatePush(peerId, thenSync: thenSync)
    }
}

/// The same for everything withheld in a chat, or in one of its threads.
func zxcGhostReleaseWithheldReads(transaction: Transaction, peerId: PeerId, threadId: Int64? = nil) {
    let withheld = ghostReads(transaction.getPreferencesEntry(key: ghostReadsKey)).withheld(peerId: peerId.toInt64(), threadId: threadId)
    for (threadId, mark) in withheld {
        zxcGhostReleaseRead(transaction: transaction, peerId: peerId, threadId: threadId, maxId: mark)
    }
}

/// Whether playing the message is kept from its sender.
func zxcGhostHidesPlayback(_ message: Message) -> Bool {
    var isSelfDestructing = message.containsSecretMedia
    if message.id.peerId.namespace == Namespaces.Peer.SecretChat {
        // Any timer of a secret chat counts: both sides delete the message by it.
        isSelfDestructing = isSelfDestructing || message.attributes.contains(where: { $0 is AutoremoveTimeoutMessageAttribute || $0 is AutoclearTimeoutMessageAttribute })
    }
    return ZXCGhost.shared.current(for: message.id.peerId.toInt64()).hidesPlayback(isSelfDestructing: isSelfDestructing)
}

public extension TelegramEngine.Messages {
    /// Whether the chat (`threadId` nil: with all its topics) has reads the server was not told about.
    func zxcHasWithheldReads(peerId: EnginePeer.Id, threadId: Int64?) -> Signal<Bool, NoError> {
        return self.account.postbox.transaction { transaction -> Bool in
            return !ghostReads(transaction.getPreferencesEntry(key: ghostReadsKey)).withheld(peerId: peerId.toInt64(), threadId: threadId).isEmpty
        }
    }

    func zxcSendWithheldReads(peerId: EnginePeer.Id, threadId: Int64?) -> Signal<Never, NoError> {
        return self.account.postbox.transaction { transaction -> Void in
            zxcGhostReleaseWithheldReads(transaction: transaction, peerId: peerId, threadId: threadId)
        }
        |> ignoreValues
    }
}

// MARK: Online

/// The presence to report: never online while it is hidden. Hiding it while online reports offline at once.
func zxcGhostOnlinePresence(_ shouldKeepOnlinePresence: Signal<Bool, NoError>) -> Signal<Bool, NoError> {
    return combineLatest(shouldKeepOnlinePresence, ZXCGhost.shared.signal)
    |> map { value, settings -> Bool in
        return value && !settings.hidesOnline
    }
}

// MARK: Sending

/// The server has the user's own messages of one chat.
func zxcGhostDidSend(postbox: Postbox, network: Network, messages: [Message]) {
    guard let message = messages.first, message.id.namespace == Namespaces.Message.Local, message.scheduleTime == nil else {
        return
    }
    let settings = ZXCGhost.shared.current(for: message.id.peerId.toInt64())
    if settings.goesOfflineAfterSending {
        let _ = network.request(Api.functions.account.updateStatus(offline: .boolTrue)).start()
    }
    if settings.readsOnReply {
        let peerId = message.id.peerId
        let threadId = message.threadId
        let _ = postbox.transaction({ transaction -> Void in
            // Only the topic that was answered in, not the whole forum.
            if !(transaction.getPeer(peerId)?.isForumOrMonoForum ?? false) {
                zxcGhostReleaseRead(transaction: transaction, peerId: peerId)
            }
            if let threadId {
                zxcGhostReleaseWithheldReads(transaction: transaction, peerId: peerId, threadId: threadId)
            }
        }).start()
    }
}

// MARK: Stories

/// The mark to store for the server's story mark `maxReadId`: a story seen in the ghost mode stays seen here.
func zxcGhostStoryReadMark(transaction: Transaction, peerId: PeerId, maxReadId: Int32) -> Int32 {
    guard ZXCGhost.shared.current(for: peerId.toInt64()).hidesStoryViews, let state = transaction.getPeerStoryState(peerId: peerId)?.entry.get(Stories.PeerState.self) else {
        return maxReadId
    }
    return max(maxReadId, state.maxReadId)
}
