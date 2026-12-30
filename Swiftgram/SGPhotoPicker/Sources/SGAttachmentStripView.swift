import Foundation
import UIKit
import AsyncDisplayKit
import Display
import ImageBlur
import InvisibleInkDustNode
import TelegramPresentationData
import TelegramStringFormatting

/// The picked photos and videos in the chat's input field, over the text.
public final class SGAttachmentStripView: UIView {
    private static let inset: CGFloat = 6.0
    private static let spacing: CGFloat = 6.0
    /// Between the tiles and the line over the text.
    private static let bottomInset: CGFloat = 8.0
    private static let maximumTileHeight: CGFloat = 156.0
    private static let minimumTileHeight: CGFloat = 72.0
    /// The input field's.
    private static let fieldCornerRadius: CGFloat = 20.0

    /// A dark pill with a line of text, an icon or both.
    private final class BadgeView: UIView {
        static let height: CGFloat = 18.0

        private let iconView = UIImageView()
        private let label = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)

            self.backgroundColor = UIColor(white: 0.0, alpha: 0.5)
            self.layer.cornerRadius = BadgeView.height * 0.5
            self.isUserInteractionEnabled = false

            self.iconView.tintColor = .white
            self.iconView.contentMode = .center
            self.addSubview(self.iconView)
            self.label.font = Font.with(size: 12.0, design: .regular, weight: .medium, traits: .monospacedNumbers)
            self.label.textColor = .white
            self.addSubview(self.label)
        }

        required init?(coder: NSCoder) {
            preconditionFailure()
        }

        /// Returns the width it takes.
        func update(icon: String?, text: String?) -> CGFloat {
            self.iconView.image = icon.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 10.0, weight: .semibold)) }
            self.label.text = text
            var x: CGFloat = 6.0
            if let size = self.iconView.image?.size {
                self.iconView.frame = CGRect(x: x - 1.0, y: 0.0, width: ceil(size.width), height: BadgeView.height)
                x += ceil(size.width) - 1.0
            }
            let labelSize = self.label.sizeThatFits(CGSize(width: 200.0, height: BadgeView.height))
            if labelSize.width > 0.0 {
                if self.iconView.image != nil {
                    x += 3.0
                }
                self.label.frame = CGRect(x: x, y: floorToScreenPixels((BadgeView.height - labelSize.height) * 0.5), width: ceil(labelSize.width), height: labelSize.height)
                x += ceil(labelSize.width) + 1.0
            }
            return x + 5.0
        }
    }

    /// What a photo hidden with a spoiler is shown as, in the message, too.
    private final class SpoilerView: UIView {
        private let imageView = UIImageView()
        private let dustNode: MediaDustNode
        private weak var source: UIImage?

        var image: UIImage? {
            return self.imageView.image
        }

        override init(frame: CGRect) {
            self.dustNode = MediaDustNode(enableAnimations: !UIAccessibility.isReduceMotionEnabled)

            super.init(frame: frame)

            self.isUserInteractionEnabled = false
            self.clipsToBounds = true
            self.imageView.contentMode = .scaleAspectFill
            self.addSubview(self.imageView)
            self.addSubview(self.dustNode.view)
        }

        required init?(coder: NSCoder) {
            preconditionFailure()
        }

        func update(source: UIImage?, size: CGSize, transition: ContainedViewLayoutTransition) {
            if self.source !== source {
                self.source = source
                self.imageView.image = source.flatMap { SpoilerView.blurred($0) }
            }
            let bounds = CGRect(origin: CGPoint(), size: size)
            transition.updateFrame(view: self.imageView, frame: bounds)
            transition.updateFrame(node: self.dustNode, frame: bounds)
            self.dustNode.update(size: size, color: .white, transition: transition)
        }

        private static func blurred(_ image: UIImage) -> UIImage? {
            let size = image.size.aspectFitted(CGSize(width: 64.0, height: 64.0))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.0
            format.opaque = true
            let smallImage = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: CGPoint(), size: size))
            }
            return blurredImage(smallImage, radius: 8.0) ?? smallImage
        }
    }

    private final class TileView: UIView {
        private static let removeSide: CGFloat = 40.0
        /// As large as the touch area, with the cross at the tile's corner.
        private static let removeImage = generateImage(CGSize(width: removeSide, height: removeSide), rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
            let circle = CGRect(x: size.width - 5.0 - 22.0, y: 5.0, width: 22.0, height: 22.0)
            context.setFillColor(UIColor(white: 0.0, alpha: 0.55).cgColor)
            context.fillEllipse(in: circle)
            let cross = circle.insetBy(dx: 7.0, dy: 7.0)
            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(1.66)
            context.setLineCap(.round)
            context.move(to: CGPoint(x: cross.minX, y: cross.minY))
            context.addLine(to: CGPoint(x: cross.maxX, y: cross.maxY))
            context.move(to: CGPoint(x: cross.maxX, y: cross.minY))
            context.addLine(to: CGPoint(x: cross.minX, y: cross.maxY))
            context.strokePath()
        })

        private let imageView = UIImageView()
        private let activityView = UIActivityIndicatorView(style: .medium)
        private let failedView = UIImageView(image: UIImage(systemName: "exclamationmark.triangle.fill"))
        private let durationView = BadgeView()
        private let marksView = BadgeView()
        private var spoilerView: SpoilerView?
        private let removeButton = UIButton(type: .custom)

        var remove: (() -> Void)?
        var open: (() -> Void)?
        var openMenu: (() -> Void)?

        /// As the message shows it: hidden, with a spoiler.
        var image: UIImage? {
            return self.spoilerView?.image ?? self.imageView.image
        }

        var originalImage: UIImage? {
            return self.imageView.image
        }

        override init(frame: CGRect) {
            super.init(frame: frame)

            // Concentric with the field's glass, which is rounded by 20pt and 6pt away.
            self.layer.cornerRadius = 14.0
            self.layer.cornerCurve = .continuous
            self.clipsToBounds = true

            self.imageView.contentMode = .scaleAspectFill
            self.imageView.clipsToBounds = true
            self.addSubview(self.imageView)

            self.addSubview(self.activityView)

            self.failedView.contentMode = .center
            self.addSubview(self.failedView)

            self.addSubview(self.durationView)
            self.addSubview(self.marksView)

            self.removeButton.setImage(TileView.removeImage, for: [])
            self.removeButton.addTarget(self, action: #selector(self.removePressed), for: .touchUpInside)
            self.addSubview(self.removeButton)

            self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
            self.isAccessibilityElement = true
            self.accessibilityTraits = [.image, .button]
        }

        required init?(coder: NSCoder) {
            preconditionFailure()
        }

        @objc private func removePressed() {
            self.remove?()
        }

        @objc private func tapped() {
            self.open?()
        }

        override func accessibilityActivate() -> Bool {
            self.open?()
            return true
        }

        func update(item: SGPhotoAttachments.Item, size: CGSize, theme: PresentationTheme, strings: PresentationStrings, transition: ContainedViewLayoutTransition) {
            let bounds = CGRect(origin: CGPoint(), size: size)

            if let current = self.imageView.image, let thumbnail = item.thumbnail, current !== thumbnail, transition.isAnimated {
                UIView.transition(with: self.imageView, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction], animations: {
                    self.imageView.image = thumbnail
                })
            } else {
                self.imageView.image = item.thumbnail
            }
            self.imageView.backgroundColor = theme.list.mediaPlaceholderColor
            transition.updateFrame(view: self.imageView, frame: bounds)

            var duration: String?
            if case let .ready(file) = item.state, item.isVideo {
                duration = item.isAnimation ? "GIF" : stringForDuration(Int32(file.duration.rounded()))
            }
            var isFailed = false
            if case .failed = item.state {
                isFailed = true
            }

            self.activityView.center = bounds.center
            if item.isLoading != self.activityView.isAnimating {
                if item.isLoading {
                    self.activityView.startAnimating()
                } else {
                    self.activityView.stopAnimating()
                }
            }
            self.failedView.isHidden = !isFailed
            self.failedView.tintColor = theme.list.itemSecondaryTextColor
            self.failedView.frame = bounds

            if item.marks.hasSpoiler {
                let spoilerView: SpoilerView
                if let current = self.spoilerView {
                    spoilerView = current
                    spoilerView.update(source: item.thumbnail, size: size, transition: transition)
                } else {
                    spoilerView = SpoilerView(frame: bounds)
                    self.spoilerView = spoilerView
                    self.insertSubview(spoilerView, aboveSubview: self.imageView)
                    spoilerView.update(source: item.thumbnail, size: size, transition: .immediate)
                    if transition.isAnimated {
                        spoilerView.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
                    }
                }
                transition.updateFrame(view: spoilerView, frame: bounds)
            } else if let spoilerView = self.spoilerView {
                self.spoilerView = nil
                transition.updateAlpha(layer: spoilerView.layer, alpha: 0.0, completion: { [weak spoilerView] _ in
                    spoilerView?.removeFromSuperview()
                })
            }

            self.durationView.isHidden = duration == nil
            if let duration {
                let width = self.durationView.update(icon: nil, text: duration)
                transition.updateFrame(view: self.durationView, frame: CGRect(x: 5.0, y: size.height - 5.0 - BadgeView.height, width: width, height: BadgeView.height))
            }

            var mark: (icon: String, text: String?)?
            var markDescription: String?
            switch item.marks.timer {
            case .viewOnce:
                mark = ("1.circle", nil)
                markDescription = strings.MediaPicker_Timer_ViewOnce
            case let .interval(text):
                mark = ("timer", text)
                markDescription = strings.VoiceOver_SelfDestructTimerOn(text).string
            case nil:
                if let price = item.marks.price {
                    mark = ("star.fill", "\(price)")
                    markDescription = strings.Attachment_Paid_EditPrice_Stars(Int32(clamping: price))
                } else if item.marks.isLive {
                    mark = ("livephoto", nil)
                    markDescription = "Live Photo"
                }
            }
            self.marksView.isHidden = mark == nil
            if let mark {
                let width = self.marksView.update(icon: mark.icon, text: mark.text)
                self.marksView.frame = CGRect(x: 5.0, y: 5.0, width: width, height: BadgeView.height)
            }

            transition.updateFrame(view: self.removeButton, frame: CGRect(x: size.width - TileView.removeSide, y: 0.0, width: TileView.removeSide, height: TileView.removeSide))

            self.accessibilityLabel = item.isVideo ? strings.VoiceOver_Chat_Video : strings.VoiceOver_Chat_Photo
            self.accessibilityValue = [item.isLoading ? strings.Channel_NotificationLoading : nil, isFailed ? strings.Login_UnknownError : nil, duration, markDescription].compactMap { $0 }.joined(separator: ", ")
            self.accessibilityCustomActions = [
                UIAccessibilityCustomAction(name: strings.Common_Delete, actionHandler: { [weak self] _ in
                    self?.remove?()
                    return true
                }),
                UIAccessibilityCustomAction(name: strings.Common_More, actionHandler: { [weak self] _ in
                    self?.openMenu?()
                    return true
                })
            ]
        }
    }

    /// The items of another chat or topic may take the place of these.
    public var attachments: SGPhotoAttachments
    /// The cross of an item was pressed.
    private let remove: (String) -> Void
    /// An item itself was pressed.
    private let open: (String) -> Void
    /// An item was held: shows the menu over its tile and returns what closes it.
    private let openMenu: (String, UIView) -> (() -> Void)?
    /// An item was dragged to another place.
    private let reordered: () -> Void

    private let scrollView = UIScrollView()
    private let separatorView = UIView()
    private var tiles: [String: TileView] = [:]
    private var itemIds: [String] = []

    /// Where the tiles belong; one that is dragged is not there.
    private var slots: [String: CGRect] = [:]

    private struct Appearance {
        let theme: PresentationTheme
        let strings: PresentationStrings
        let tileHeight: CGFloat
    }
    private var appearance: Appearance?

    private struct Hold {
        let id: String
        let startPoint: CGPoint
        /// Of the finger in the tile, from its center.
        var offset: CGPoint
        var isDragging = false
        var closeMenu: (() -> Void)?
    }
    private var hold: Hold?
    private var scrollingLink: SharedDisplayLinkDriver.Link?

    /// The item shown by the media editor, which flies out of its tile and back.
    public var hiddenId: String? {
        didSet {
            for (id, tile) in self.tiles {
                tile.isHidden = id == self.hiddenId
            }
        }
    }

    /// The field is taken by something the items are not a part of, such as an edited message.
    public var isSuppressed = false
    /// The tiles are leaving with the message: until the field is laid out without them, it offers no caption.
    public var isLeaving = false

    private var shownItems: [SGPhotoAttachments.Item] {
        return self.isSuppressed ? [] : self.attachments.shownItems
    }

    public var count: Int {
        return self.shownItems.count
    }

    public var isEmpty: Bool {
        return self.shownItems.isEmpty
    }

    public init(attachments: SGPhotoAttachments, remove: @escaping (String) -> Void, open: @escaping (String) -> Void, openMenu: @escaping (String, UIView) -> (() -> Void)?, reordered: @escaping () -> Void) {
        self.attachments = attachments
        self.remove = remove
        self.open = open
        self.openMenu = openMenu
        self.reordered = reordered

        super.init(frame: CGRect())

        self.clipsToBounds = true
        self.layer.cornerCurve = .continuous
        self.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.clipsToBounds = false
        self.scrollView.disablesInteractiveTransitionGestureRecognizer = true
        self.addSubview(self.scrollView)

        self.separatorView.alpha = 0.0
        self.separatorView.isUserInteractionEnabled = false
        self.addSubview(self.separatorView)

        let holdRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.held(_:)))
        holdRecognizer.minimumPressDuration = 0.3
        self.scrollView.addGestureRecognizer(holdRecognizer)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    // MARK: Menu and reordering

    /// Holding a tile opens its menu; moving the finger from there closes the menu and takes the tile along.
    @objc private func held(_ recognizer: UILongPressGestureRecognizer) {
        let point = recognizer.location(in: self.scrollView)
        switch recognizer.state {
        case .began:
            guard let (id, tile) = self.tiles.first(where: { $0.value.frame.contains(point) && $0.value.isUserInteractionEnabled }) else {
                return
            }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            var hold = Hold(id: id, startPoint: point, offset: CGPoint(x: tile.center.x - point.x, y: tile.center.y - point.y))
            hold.closeMenu = self.openMenu(id, tile)
            self.hold = hold
        case .changed:
            guard var hold = self.hold, let tile = self.tiles[hold.id] else {
                return
            }
            if !hold.isDragging {
                guard self.itemIds.count > 1, abs(point.x - hold.startPoint.x) > 10.0 else {
                    return
                }
                hold.closeMenu?()
                hold.closeMenu = nil
                hold.isDragging = true
                self.hold = hold
                self.scrollView.bringSubviewToFront(tile)
                ContainedViewLayoutTransition.animated(duration: 0.25, curve: .spring).updateTransformScale(layer: tile.layer, scale: 1.06)
                self.scrollingLink = SharedDisplayLinkDriver.shared.add { [weak self, weak recognizer] deltaTime in
                    if let self, let recognizer {
                        self.scrollWhileDragging(recognizer, deltaTime: deltaTime)
                    }
                }
            }
            self.drag(to: point)
        default:
            guard let hold = self.hold else {
                return
            }
            self.hold = nil
            self.scrollingLink = nil
            guard hold.isDragging else {
                return
            }
            if let tile = self.tiles[hold.id] {
                ContainedViewLayoutTransition.animated(duration: 0.3, curve: .spring).updateTransformScale(layer: tile.layer, scale: 1.0)
            }
            self.layoutTiles(self.shownItems, transition: .animated(duration: 0.3, curve: .spring))
            self.reordered()
        }
    }

    private func drag(to point: CGPoint) {
        guard let hold = self.hold, hold.isDragging, let tile = self.tiles[hold.id] else {
            return
        }
        let center = CGPoint(x: point.x + hold.offset.x, y: tile.center.y)
        tile.center = center
        // The place among the others is after those whose middle the tile's middle is past.
        let others = self.attachments.items.map(\.id).filter { $0 != hold.id }
        let index = others.filter { id in
            guard let slot = self.slots[id] else {
                return false
            }
            return slot.midX < center.x
        }.count
        let currentIndex = self.attachments.items.firstIndex(where: { $0.id == hold.id })
        if index != currentIndex {
            UISelectionFeedbackGenerator().selectionChanged()
            self.attachments.move(id: hold.id, to: index)
            self.layoutTiles(self.shownItems, transition: .animated(duration: 0.3, curve: .spring))
        }
    }

    private func scrollWhileDragging(_ recognizer: UIGestureRecognizer, deltaTime: CGFloat) {
        let edge: CGFloat = 36.0
        let x = recognizer.location(in: self).x
        var speed: CGFloat = 0.0
        if x < edge {
            speed = -(edge - x) / edge
        } else if x > self.bounds.width - edge {
            speed = (x - (self.bounds.width - edge)) / edge
        }
        let maxOffset = max(0.0, self.scrollView.contentSize.width - self.scrollView.bounds.width)
        let offset = max(0.0, min(maxOffset, self.scrollView.contentOffset.x + max(-1.0, min(1.0, speed)) * 500.0 * deltaTime))
        if offset != self.scrollView.contentOffset.x {
            self.scrollView.contentOffset.x = offset
            self.drag(to: recognizer.location(in: self.scrollView))
        }
    }

    private static func tileHeight(maxHeight: CGFloat) -> CGFloat {
        // Leaves the text at least as much of the field.
        return max(SGAttachmentStripView.minimumTileHeight, min(SGAttachmentStripView.maximumTileHeight, floor(maxHeight * 0.5)))
    }

    /// Zero when nothing is picked. `maxHeight` is that of the whole field.
    public func height(maxHeight: CGFloat) -> CGFloat {
        return self.isEmpty ? 0.0 : SGAttachmentStripView.inset + SGAttachmentStripView.tileHeight(maxHeight: maxHeight) + SGAttachmentStripView.bottomInset
    }

    /// A copy of the item's tile where the tile is, to fly from there to the media editor.
    public func transitionView(id: String) -> UIView? {
        guard let tile = self.tiles[id], let image = tile.originalImage, tile.window != nil else {
            return nil
        }
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = tile.layer.cornerRadius
        view.layer.cornerCurve = tile.layer.cornerCurve
        view.frame = tile.convert(tile.bounds, to: nil)
        return view
    }

    /// Takes the place of the item's tile, to fly from there to the message: as much of it as is seen in the field.
    public func flyingTile(id: String) -> SGFlyingTileView? {
        guard let tile = self.tiles[id], let image = tile.image, tile.window != nil else {
            return nil
        }
        let tileFrame = tile.convert(tile.bounds, to: nil)
        let fieldFrame = self.convert(self.bounds, to: nil)
        // Scrolled out of the field: a sliver of no width at the edge it is behind.
        let minX = max(fieldFrame.minX, min(fieldFrame.maxX, tileFrame.minX))
        let maxX = max(fieldFrame.minX, min(fieldFrame.maxX, tileFrame.maxX))
        let view = SGFlyingTileView(image: image, tileFrame: tileFrame, visibleFrame: CGRect(x: minX, y: tileFrame.minY, width: maxX - minX, height: tileFrame.height), cornerRadius: tile.layer.cornerRadius)
        tile.alpha = 0.0
        return view
    }

    /// Returns the width of all of them. The dragged one stays under the finger.
    @discardableResult
    private func layoutTiles(_ items: [SGPhotoAttachments.Item], transition: ContainedViewLayoutTransition) -> CGFloat {
        guard let appearance = self.appearance else {
            return 0.0
        }
        self.slots.removeAll()
        var x = SGAttachmentStripView.inset
        for item in items {
            // In the photo's own proportions, short of a panorama.
            let aspectRatio = max(0.46, min(1.6, item.aspectRatio ?? 1.0))
            let frame = CGRect(x: x, y: SGAttachmentStripView.inset, width: floor(appearance.tileHeight * aspectRatio), height: appearance.tileHeight)
            x += frame.width + SGAttachmentStripView.spacing
            self.slots[item.id] = frame

            let tile: TileView
            var tileTransition = transition
            if let current = self.tiles[item.id] {
                tile = current
                if self.hold?.id != item.id || self.hold?.isDragging != true {
                    transition.updatePosition(layer: tile.layer, position: frame.center)
                    transition.updateBounds(layer: tile.layer, bounds: CGRect(origin: CGPoint(), size: frame.size))
                }
            } else {
                tileTransition = .immediate
                tile = TileView(frame: frame)
                self.tiles[item.id] = tile
                self.scrollView.addSubview(tile)
                if transition.isAnimated {
                    transition.animateTransformScale(view: tile, from: 0.6)
                    tile.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
                }
                tile.remove = { [weak self] in
                    self?.remove(item.id)
                }
                tile.open = { [weak self] in
                    self?.open(item.id)
                }
                tile.openMenu = { [weak self, weak tile] in
                    if let self, let tile {
                        let _ = self.openMenu(item.id, tile)
                    }
                }
            }
            tile.isHidden = item.id == self.hiddenId
            tile.update(item: item, size: frame.size, theme: appearance.theme, strings: appearance.strings, transition: tileTransition)
        }
        return items.isEmpty ? 0.0 : x - SGAttachmentStripView.spacing + SGAttachmentStripView.inset
    }

    /// Lays the strip out at `origin` in its superview and returns its height.
    public func update(origin: CGPoint, width: CGFloat, maxHeight: CGFloat, theme: PresentationTheme, strings: PresentationStrings, transition: ContainedViewLayoutTransition) -> CGFloat {
        let items = self.shownItems
        let inset = SGAttachmentStripView.inset
        let tileHeight = SGAttachmentStripView.tileHeight(maxHeight: maxHeight)
        let shownHeight = inset + tileHeight + SGAttachmentStripView.bottomInset

        // Grows and shrinks with the field, so that the tiles never cover the text under them.
        let frame = CGRect(origin: origin, size: CGSize(width: width, height: items.isEmpty ? 0.0 : shownHeight))
        if self.bounds.width.isZero {
            self.frame = CGRect(origin: origin, size: CGSize(width: width, height: 0.0))
        }
        transition.updateFrame(view: self, frame: frame)
        // Something else may be at the top of the field, such as a reply.
        self.layer.cornerRadius = origin.y.isZero ? SGAttachmentStripView.fieldCornerRadius : 0.0
        let isAtEnd = self.scrollView.contentOffset.x >= self.scrollView.contentSize.width - self.scrollView.bounds.width
        let isWidthChanged = self.scrollView.bounds.width != width
        self.scrollView.frame = CGRect(origin: CGPoint(), size: CGSize(width: width, height: shownHeight))
        self.isUserInteractionEnabled = !items.isEmpty

        self.separatorView.backgroundColor = theme.list.itemPlainSeparatorColor
        self.separatorView.frame = CGRect(x: 12.0, y: shownHeight - UIScreenPixel, width: max(0.0, width - 12.0 * 2.0), height: UIScreenPixel)
        transition.updateAlpha(layer: self.separatorView.layer, alpha: items.isEmpty ? 0.0 : 1.0)

        let itemIds = items.map(\.id)
        for (id, tile) in self.tiles where !itemIds.contains(id) {
            self.tiles.removeValue(forKey: id)
            tile.isUserInteractionEnabled = false
            self.scrollView.sendSubviewToBack(tile)
            transition.updateTransformScale(layer: tile.layer, scale: 0.6)
            transition.updateAlpha(layer: tile.layer, alpha: 0.0, completion: { [weak tile] _ in
                tile?.removeFromSuperview()
            })
        }

        self.appearance = Appearance(theme: theme, strings: strings, tileHeight: tileHeight)
        let contentWidth = self.layoutTiles(items, transition: transition)
        self.scrollView.contentSize = CGSize(width: contentWidth, height: shownHeight)
        let maxOffset = max(0.0, contentWidth - width)
        var offset = min(self.scrollView.contentOffset.x, maxOffset)
        if let last = itemIds.last, !self.itemIds.contains(last) {
            // What was just picked is shown.
            offset = maxOffset
        } else if isWidthChanged && isAtEnd {
            // The field is narrower without the photos under it: the last tile keeps its right edge.
            offset = maxOffset
        }
        if offset != self.scrollView.contentOffset.x {
            let previousOffset = self.scrollView.contentOffset.x
            self.scrollView.contentOffset.x = offset
            transition.animateHorizontalOffsetAdditive(layer: self.scrollView.layer, offset: previousOffset - offset)
        }
        self.itemIds = itemIds

        return items.isEmpty ? 0.0 : shownHeight
    }
}
