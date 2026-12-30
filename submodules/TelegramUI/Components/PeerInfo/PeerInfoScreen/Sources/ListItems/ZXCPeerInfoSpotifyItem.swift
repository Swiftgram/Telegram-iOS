import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import AccountContext
import ZXCSpotify

// MARK: zxcgram
/// The user's Spotify track in the user's own profile.
final class ZXCPeerInfoSpotifyItem: PeerInfoScreenItem {
    let id: AnyHashable = "zxcSpotify"

    func node() -> PeerInfoScreenItemNode {
        return ZXCPeerInfoSpotifyItemNode()
    }
}

private final class ZXCPeerInfoSpotifyItemNode: PeerInfoScreenItemNode {
    private var cardView: ZXCSpotifyCardView?

    override func update(context: AccountContext, width: CGFloat, safeInsets: UIEdgeInsets, presentationData: PresentationData, item: PeerInfoScreenItem, topItem: PeerInfoScreenItem?, bottomItem: PeerInfoScreenItem?, hasCorners: Bool, transition: ContainedViewLayoutTransition) -> CGFloat {
        let cardView: ZXCSpotifyCardView
        if let current = self.cardView {
            cardView = current
        } else {
            cardView = ZXCSpotifyCardView(openUrl: { [weak context] url in
                context?.sharedContext.applicationBindings.openUrl(url)
            })
            self.cardView = cardView
            self.view.addSubview(cardView)
        }
        let theme = presentationData.theme.list
        cardView.frame = CGRect(x: safeInsets.left, y: 0.0, width: width - safeInsets.left - safeInsets.right, height: ZXCSpotifyCardView.height)
        cardView.update(colors: ZXCSpotifyCardView.Colors(title: theme.itemPrimaryTextColor, text: theme.itemSecondaryTextColor, accent: theme.itemAccentColor), language: presentationData.strings.baseLanguageCode)
        return ZXCSpotifyCardView.height
    }
}
