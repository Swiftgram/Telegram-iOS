import Foundation
import Postbox
import SGSimpleSettings

/// The texts a message had before its edits, the oldest first. Stored only on this device.
public final class ZXCEditHistoryAttribute: MessageAttribute {
    public let versions: [ZXCMessageVersion]

    public init(versions: [ZXCMessageVersion]) {
        self.versions = versions
    }

    public init(decoder: PostboxDecoder) {
        self.versions = zip(decoder.decodeStringArrayForKey("t"), decoder.decodeInt32ArrayForKey("d")).map { ZXCMessageVersion(text: $0, date: $1) }
    }

    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeStringArray(self.versions.map(\.text), forKey: "t")
        encoder.encodeInt32Array(self.versions.map(\.date), forKey: "d")
    }
}

/// The server's copy `updated` with the text it replaces remembered.
func zxcRecordingEdit(previous: Message, updated: StoreMessage) -> StoreMessage {
    let rule = ZXCEditHistoryRule(savesEdits: SGSimpleSettings.shared.zxcSaveEdits)
    let stored = previous.attributes.lazy.compactMap({ $0 as? ZXCEditHistoryAttribute }).first?.versions ?? []
    let date = previous.attributes.lazy.compactMap({ $0 as? EditedMessageAttribute }).first?.date ?? previous.timestamp
    let versions = rule.versions(
        stored: stored,
        previous: ZXCMessageVersion(text: previous.text, date: date),
        updatedText: updated.text,
        hasTimer: previous.isSelfExpiring,
        isFromBot: (previous.author as? TelegramUser)?.botInfo != nil
    )
    guard !versions.isEmpty else {
        return updated
    }
    return updated.withUpdatedAttributes(updated.attributes.filter { !($0 is ZXCEditHistoryAttribute) } + [ZXCEditHistoryAttribute(versions: versions)])
}

/// The server's copies do not carry the history: every update of a stored message keeps it.
func zxcKeepEditHistory(previous: [MessageAttribute], updated: inout [MessageAttribute]) {
    guard let history = previous.first(where: { $0 is ZXCEditHistoryAttribute }), !updated.contains(where: { $0 is ZXCEditHistoryAttribute }) else {
        return
    }
    updated.append(history)
}
