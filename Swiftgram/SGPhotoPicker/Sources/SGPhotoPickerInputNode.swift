import Foundation
import UIKit
import PhotosUI
import AsyncDisplayKit
import Display
import TelegramPresentationData
import ChatPresentationInterfaceState
import ChatInputNode

/// The photos are a card of their own in place of the keyboard, as in Messages.
private let cardInset: CGFloat = 8.0
private let cardCornerRadius: CGFloat = 38.0
/// The picker keeps this much over the first row, which is cut off for the photos to reach the card's edge.
private let pickerTopInset: CGFloat = 10.0

/// The system photo picker in place of the chat's keyboard. It runs out of process: the app gets only what is picked in
/// it, without access to the photo library.
///
/// The picker takes no touches while it or a view above it is translucent, so it must only ever be moved into place.
public final class SGPhotoPickerInputNode: ChatInputNode, PHPickerViewControllerDelegate {
    public struct Content: OptionSet {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let photos = Content(rawValue: 1 << 0)
        public static let videos = Content(rawValue: 1 << 1)
    }

    /// The picker can be embedded and report each change of the selection since iOS 17.
    public static var isSupported: Bool {
        if #available(iOS 17.0, *) {
            return true
        } else {
            return false
        }
    }

    /// The same as in the app's own photo picker.
    public static let selectionLimit: Int = 100

    public let content: Content
    /// All that is picked now, in the order it was picked.
    public var selectionUpdated: (([PHPickerResult]) -> Void)?

    private weak var parentController: UIViewController?
    private let picker: PHPickerViewController
    /// As the picker numbers them.
    private var selectedIds: [String]
    private let cardView = UIView()

    public init?(parentController: UIViewController, content: Content, selected: [String], selectionLimit: Int) {
        guard #available(iOS 17.0, *) else {
            return nil
        }

        // With the shared library the results carry asset identifiers; it does not ask for access to it.
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.selection = .continuousAndOrdered
        configuration.selectionLimit = selectionLimit
        configuration.preselectedAssetIdentifiers = selected
        configuration.preferredAssetRepresentationMode = .current
        var filters: [PHPickerFilter] = []
        if content.contains(.photos) {
            filters.append(.images)
        }
        if content.contains(.videos) {
            filters.append(.videos)
        }
        configuration.filter = .any(of: filters)
        configuration.disabledCapabilities = [.search, .stagingArea, .collectionNavigation, .selectionActions]
        configuration.edgesWithoutContentMargins = .all

        self.content = content
        self.selectedIds = selected
        self.parentController = parentController
        self.picker = PHPickerViewController(configuration: configuration)

        super.init()

        self.picker.delegate = self
    }

    override public func didLoad() {
        super.didLoad()

        self.cardView.clipsToBounds = true
        self.cardView.layer.cornerRadius = cardCornerRadius
        self.cardView.layer.cornerCurve = .continuous
        self.view.addSubview(self.cardView)
        // Scrolling the photos must not swipe the chat away.
        self.view.disablesInteractiveTransitionGestureRecognizer = true

        self.parentController?.addChild(self.picker)
        self.cardView.addSubview(self.picker.view)
        self.picker.didMove(toParent: self.parentController)
    }

    /// Starts loading the photos ahead of the first `updateLayout`, for the size they will be shown at: loaded for
    /// another size, they are offset from the top until the picker is opened again.
    public func load(size: CGSize, leftInset: CGFloat, rightInset: CGFloat) {
        let _ = self.view
        self.updateFrames(size: size, leftInset: leftInset, rightInset: rightInset, transition: .immediate)
    }

    private func updateFrames(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, transition: ContainedViewLayoutTransition) {
        let cardFrame = CGRect(x: leftInset + cardInset, y: 0.0, width: max(1.0, size.width - leftInset - rightInset - cardInset * 2.0), height: max(1.0, size.height - cardInset))
        transition.updateFrame(view: self.cardView, frame: cardFrame)
        transition.updateFrame(view: self.picker.view, frame: CGRect(x: 0.0, y: -pickerTopInset, width: cardFrame.width, height: cardFrame.height + pickerTopInset))
    }

    override public func updateLayout(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat, standardInputHeight: CGFloat, inputHeight: CGFloat, maximumHeight: CGFloat, inputPanelHeight: CGFloat, transition: ContainedViewLayoutTransition, interfaceState: ChatPresentationInterfaceState, layoutMetrics: LayoutMetrics, deviceMetrics: DeviceMetrics, isVisible: Bool, isExpanded: Bool) -> (CGFloat, CGFloat) {
        let theme = interfaceState.theme
        self.cardView.backgroundColor = theme.list.plainBackgroundColor
        self.picker.overrideUserInterfaceStyle = theme.overallDarkAppearance ? .dark : .light
        self.picker.view.tintColor = theme.list.itemAccentColor

        self.updateFrames(size: CGSize(width: width, height: standardInputHeight), leftInset: leftInset, rightInset: rightInset, transition: transition)

        return (standardInputHeight, 0.0)
    }

    /// Before another picker takes the place of this one.
    public func detach() {
        self.selectionUpdated = nil
        self.picker.willMove(toParent: nil)
        self.picker.removeFromParent()
    }

    /// Takes items that were removed outside of the picker out of its selection.
    public func deselect(ids: [String]) {
        guard #available(iOS 17.0, *) else {
            return
        }
        self.selectedIds.removeAll(where: { ids.contains($0) })
        self.picker.deselectAssets(withIdentifiers: ids)
    }

    /// Numbers the items anew after one of them was moved outside of the picker.
    public func reorder(ids: [String]) {
        guard #available(iOS 17.0, *) else {
            return
        }
        let previousIds = self.selectedIds
        guard previousIds != ids, Set(previousIds) == Set(ids), let first = ids.indices.first(where: { ids[$0] != previousIds[$0] }), let last = ids.indices.last(where: { ids[$0] != previousIds[$0] }) else {
            return
        }
        self.selectedIds = ids
        if ids[last] == previousIds[first] {
            self.picker.moveAsset(withIdentifier: ids[last], afterAssetWithIdentifier: ids[last - 1])
        } else {
            // Moved backwards, an asset lands before the one it is to be after (iOS 26.5). Moving to the front works.
            for id in ids[0 ... first].reversed() {
                self.picker.moveAsset(withIdentifier: id, afterAssetWithIdentifier: nil)
            }
        }
    }

    /// Not less than are selected already.
    public func update(selectionLimit: Int) {
        guard #available(iOS 17.0, *) else {
            return
        }
        var update = PHPickerConfiguration.Update()
        update.selectionLimit = selectionLimit
        self.picker.updatePicker(using: update)
    }

    public func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        self.selectedIds = results.compactMap(\.assetIdentifier)
        self.selectionUpdated?(results)
    }
}
