import Foundation
import SGSimpleSettings
import TelegramCore

public extension EnqueueMessage {
    /// The message with its text in the styles that are switched on. Applying it twice changes nothing.
    func zxcWithTextFormatting() -> EnqueueMessage {
        let settings = SGSimpleSettings.shared
        var styles: [MessageTextEntityType] = []
        if settings.zxcSendMonospace {
            styles = [.Code]
        } else {
            if settings.zxcSendBold {
                styles.append(.Bold)
            }
            if settings.zxcSendItalic {
                styles.append(.Italic)
            }
        }
        guard !styles.isEmpty, case let .message(text, _, _, _, _, _, _, _, _, _) = self, !text.isEmpty else {
            return self
        }
        return self.withUpdatedAttributes { attributes in
            // Rich messages carry their own formatting; an inline bot's result is not the user's text.
            guard !attributes.contains(where: { $0 is RichTextMessageAttribute || $0 is InlineBotMessageAttribute }) else {
                return attributes
            }
            let original = attributes.compactMap { $0 as? TextEntitiesMessageAttribute }.first?.entities ?? []
            var entities = original
            for style in styles {
                let occupied = original.filter { zxcExcludes(style: style, other: $0.type) }.map { $0.range }
                entities.append(contentsOf: zxcFormattingRanges(text: text, occupied: occupied).map { MessageTextEntity(range: $0, type: style) })
            }
            guard entities.count != original.count else {
                return attributes
            }

            var result = attributes
            result.removeAll(where: { $0 is TextEntitiesMessageAttribute })
            result.append(TextEntitiesMessageAttribute(entities: entities))
            return result
        }
    }
}

/// Whether text that already is `other` must not get `style`.
private func zxcExcludes(style: MessageTextEntityType, other: MessageTextEntityType) -> Bool {
    switch other {
    case .BlockQuote:
        return false
    case .Code, .Pre:
        return true
    default:
        // Monospace combines with nothing but a quote; bold and italic combine with everything but monospace.
        return style == .Code || style == other
    }
}
