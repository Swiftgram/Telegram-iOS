import Foundation
import UIKit
import Display

/// A picked photo or video on its way from the input field to its place in the sent message.
public final class SGFlyingTileView: UIView {
    /// Rounds the corners the photo shares with the message's bubble; the view inside it, those between the photos.
    private let contentView = UIView()
    private let imageView: UIImageView

    /// In window coordinates.
    public let sourceFrame: CGRect

    /// `tileFrame` and what is seen of it, `visibleFrame`, are in window coordinates.
    init(image: UIImage, tileFrame: CGRect, visibleFrame: CGRect, cornerRadius: CGFloat) {
        self.imageView = UIImageView(image: image)
        self.sourceFrame = visibleFrame

        super.init(frame: visibleFrame)

        self.isUserInteractionEnabled = false
        for view in [self, self.contentView] {
            view.clipsToBounds = true
            view.layer.cornerRadius = cornerRadius
        }

        self.contentView.frame = self.bounds
        self.addSubview(self.contentView)

        self.imageView.contentMode = .scaleAspectFill
        self.imageView.clipsToBounds = true
        self.imageView.frame = tileFrame.offsetBy(dx: -visibleFrame.minX, dy: -visibleFrame.minY)
        self.contentView.addSubview(self.imageView)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    /// `roundedCorners` are the ones to end up with `cornerRadius`, the others with none.
    public func fly(to frame: CGRect, roundedCorners: CACornerMask, cornerRadius: CGFloat, transition: ContainedViewLayoutTransition) {
        self.layer.maskedCorners = roundedCorners
        self.contentView.layer.maskedCorners = CACornerMask.sgAll.subtracting(roundedCorners)
        transition.updateCornerRadius(layer: self.layer, cornerRadius: cornerRadius)
        transition.updateCornerRadius(layer: self.contentView.layer, cornerRadius: 0.0)

        let bounds = CGRect(origin: CGPoint(), size: frame.size)
        transition.updateFrame(view: self, frame: frame)
        transition.updateFrame(view: self.contentView, frame: bounds)
        transition.updateFrame(view: self.imageView, frame: bounds)
    }
}

private extension CACornerMask {
    static let sgAll: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
}
