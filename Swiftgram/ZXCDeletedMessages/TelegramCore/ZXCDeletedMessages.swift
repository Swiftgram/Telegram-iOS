import Foundation
import Postbox
import SGSimpleSettings

/// On a message that the server deleted and this device kept.
public final class ZXCDeletedMessageAttribute: MessageAttribute {
    public init() {
    }

    public init(decoder: PostboxDecoder) {
    }

    public func encode(_ encoder: PostboxEncoder) {
    }
}

private func isKept(_ message: Message) -> Bool {
    return message.attributes.contains(where: { $0 is ZXCDeletedMessageAttribute })
}

/// Called with the messages that the server says are gone. Marks those that stay and returns the others, to be deleted.
public func zxcKeepDeletedMessages(transaction: Transaction, ids: [MessageId]) -> [MessageId] {
    let rule = ZXCDeletedMessageRule(savesDeleted: SGSimpleSettings.shared.zxcSaveDeleted, savesInBotChats: SGSimpleSettings.shared.zxcSaveDeletedInBotChats)
    return ids.filter { id in
        guard id.namespace == Namespaces.Message.Cloud, id.peerId.namespace != Namespaces.Peer.SecretChat, let message = transaction.getMessage(id) else {
            return true
        }
        let facts = ZXCDeletedMessageRule.Message(
            isKept: isKept(message),
            hasTimer: message.isSelfExpiring,
            isService: message.media.contains(where: { $0 is TelegramMediaAction || $0 is TelegramMediaExpiredContent }),
            isInBotChat: (transaction.getPeer(id.peerId) as? TelegramUser)?.botInfo != nil
        )
        guard rule.keeps(facts) else {
            return true
        }
        mark(transaction: transaction, message: message)
        return false
    }
}

/// The channel's pts goes on the message too: without it the history validation would ask about the message again and
/// again.
private func mark(transaction: Transaction, message: Message) {
    let pts = (transaction.getPeerChatState(message.id.peerId) as? ChannelState)?.pts
    let currentPts = message.attributes.lazy.compactMap({ $0 as? ChannelMessageStateVersionAttribute }).first?.pts
    if isKept(message) && (pts == nil || pts == currentPts) {
        return
    }
    transaction.updateMessage(message.id, update: { currentMessage in
        var attributes = currentMessage.attributes.filter { !($0 is ZXCDeletedMessageAttribute) }
        attributes.append(ZXCDeletedMessageAttribute())
        if let pts {
            attributes.removeAll(where: { $0 is ChannelMessageStateVersionAttribute })
            attributes.append(ChannelMessageStateVersionAttribute(pts: pts))
        }
        var storeForwardInfo: StoreMessageForwardInfo?
        if let forwardInfo = currentMessage.forwardInfo {
            storeForwardInfo = StoreMessageForwardInfo(authorId: forwardInfo.author?.id, sourceId: forwardInfo.source?.id, sourceMessageId: forwardInfo.sourceMessageId, date: forwardInfo.date, authorSignature: forwardInfo.authorSignature, psaType: forwardInfo.psaType, flags: forwardInfo.flags)
        }
        return .update(StoreMessage(id: currentMessage.id, customStableId: nil, globallyUniqueId: currentMessage.globallyUniqueId, groupingKey: currentMessage.groupingKey, threadId: currentMessage.threadId, timestamp: currentMessage.timestamp, flags: StoreMessageFlags(currentMessage.flags), tags: currentMessage.tags, globalTags: currentMessage.globalTags, localTags: currentMessage.localTags, forwardInfo: storeForwardInfo, authorId: currentMessage.author?.id, text: currentMessage.text, attributes: attributes, media: currentMessage.media))
    })
}

/// The server no longer has a kept message, so deleting it by hand asks the server for nothing.
func zxcIsKeptDeletedMessage(transaction: Transaction, id: MessageId) -> Bool {
    return transaction.getMessage(id).map(isKept) ?? false
}
