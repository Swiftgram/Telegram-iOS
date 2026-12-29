import Foundation
import UIKit
import Display
import SGSimpleSettings
import TelegramPresentationData

enum ZXCChatCard {
    static let sideInset: CGFloat = 8.0
    static let verticalInset: CGFloat = 3.0
    static let cornerRadius: CGFloat = 20.0
    static let avatarScale: CGFloat = 52.0 / 60.0
}

extension ChatListItem {
    /// Whether the row is drawn as a card: a chat or the archive in a full-width chat list.
    var zxcUsesCard: Bool {
        guard SGSimpleSettings.shared.zxcChatCards, case .chatList = self.chatListLocation else {
            return false
        }
        if self.interaction.isSideListMode || self.interaction.isInlineMode || self.useCommunityViewLayout {
            return false
        }
        if case let .peer(peerData) = self.content, peerData.customMessageListData != nil {
            return false
        }
        return true
    }

    /// The row's content keeps clear of the card's margins.
    func zxcCardParams(_ params: ListViewItemLayoutParams) -> ListViewItemLayoutParams {
        guard self.zxcUsesCard else {
            return params
        }
        return ListViewItemLayoutParams(width: params.width, leftInset: params.leftInset + ZXCChatCard.sideInset, rightInset: params.rightInset + ZXCChatCard.sideInset, availableHeight: params.availableHeight, isStandalone: params.isStandalone)
    }
}

/// The card behind a row; a chat with unread messages that is not muted gets a red gradient.
final class ZXCChatCardLayer: SimpleGradientLayer {
    override init() {
        super.init()
        self.startPoint = CGPoint(x: 0.35, y: 0.5)
        self.endPoint = CGPoint(x: 1.0, y: 0.5)
        self.cornerRadius = ZXCChatCard.cornerRadius
        self.cornerCurve = .continuous
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(theme: PresentationTheme, isSelected: Bool, isUnread: Bool) {
        let color = isSelected ? theme.chatList.itemSelectedBackgroundColor : theme.chatList.pinnedItemBackgroundColor
        let red = UIColor(red: 0.85, green: 0.08, blue: 0.16, alpha: 1.0)
        let endColor = isUnread ? color.mixedWith(red, alpha: theme.overallDarkAppearance ? 0.35 : 0.2) : color
        self.colors = [color.cgColor, endColor.cgColor]
    }
}
