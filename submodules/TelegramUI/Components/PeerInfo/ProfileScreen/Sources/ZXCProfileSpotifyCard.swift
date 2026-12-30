import Foundation
import UIKit
import Display
import ComponentFlow
import ZXCSpotify

// MARK: zxcgram
/// The user's Spotify track as the first card of the user's own profile.
final class ZXCProfileSpotifyCard: UIView {
    private let fill = ProfileCardFill()
    private let contentView: ZXCSpotifyCardView

    init(openUrl: @escaping (String) -> Void) {
        self.contentView = ZXCSpotifyCardView(openUrl: openUrl)
        super.init(frame: CGRect())
        self.clipsToBounds = true
        self.layer.cornerCurve = .continuous
        self.layer.cornerRadius = ProfileInfoCardView.cornerRadius
        self.layer.addSublayer(self.fill.layer)
        self.addSubview(self.contentView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(size: CGSize, colors: ProfileInfoCardView.Colors, language: String, background: (CGFloat) -> UIColor, transition: ComponentTransition) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.fill.layer.frame = CGRect(origin: CGPoint(), size: size)
        CATransaction.commit()
        self.contentView.frame = CGRect(origin: CGPoint(), size: size)
        self.contentView.update(colors: ZXCSpotifyCardView.Colors(title: colors.value, text: colors.label, accent: colors.accentAction), language: language)
        self.updateBackground(background, transition: transition, writer: nil)
    }

    private func updateBackground(_ background: (CGFloat) -> UIColor, transition: ComponentTransition, writer: ProfileMotionWriter?) {
        let height = self.fill.layer.bounds.height
        self.fill.update(colors: [background(0.0), background(height)], locations: [0.0, 1.0], transition: transition, writer: writer)
    }
}

extension ZXCProfileSpotifyCard: ProfilePageCard {
    func updatePageBackground(_ background: (CGFloat) -> UIColor, writer: ProfileMotionWriter) {
        self.updateBackground(background, transition: .immediate, writer: writer)
    }
}
