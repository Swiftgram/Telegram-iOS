import Foundation
import SGSimpleSettings
import TelegramCore

public extension EnqueueMessage {
    /// The message with its text in monospace, when that is switched on. Applying it twice changes nothing.
    func zxcWithMonospaceText() -> EnqueueMessage {
        guard SGSimpleSettings.shared.zxcSendMonospace, case let .message(text, _, _, _, _, _, _, _, _, _) = self, !text.isEmpty else {
            return self
        }
        return self.withUpdatedAttributes { attributes in
            // Rich messages carry their own formatting; an inline bot's result is not the user's text.
            guard !attributes.contains(where: { $0 is RichTextMessageAttribute || $0 is InlineBotMessageAttribute }) else {
                return attributes
            }
            var entities = attributes.compactMap { $0 as? TextEntitiesMessageAttribute }.first?.entities ?? []
            let occupied = entities.compactMap { entity -> Range<Int>? in
                // The only formatting that may contain monospace.
                if case .BlockQuote = entity.type {
                    return nil
                }
                return entity.range
            }
            let ranges = zxcMonospaceRanges(text: text, occupied: occupied)
            guard !ranges.isEmpty else {
                return attributes
            }
            entities.append(contentsOf: ranges.map { MessageTextEntity(range: $0, type: .Code) })

            var result = attributes
            result.removeAll(where: { $0 is TextEntitiesMessageAttribute })
            result.append(TextEntitiesMessageAttribute(entities: entities))
            return result
        }
    }
}
