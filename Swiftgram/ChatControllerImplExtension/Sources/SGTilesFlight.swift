import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import ContextUI
import ChatMessageBubbleItemNode
import ChatMessageMediaBubbleContentNode
import SGPhotoPicker

/// Flies each tile from the input field to its own place in the message, while the rest of the bubble comes up from
/// behind the field on the same curve as the chat scrolls.
///
/// The app's own transition scales the whole bubble out of the rect around its sources, which suits one preview or a
/// grid of them: a row of tiles has other proportions than an album, and may be partly scrolled out of the field.
///
/// `coordinateView` is as large as the window.
func sgAnimateTilesFlight(_ tiles: [SGFlyingTileView], to itemNode: ChatMessageBubbleItemNode, in containerNode: ASDisplayNode, coordinateView: UIView, duration: Double, curve: ContainedViewLayoutTransitionCurve, completion: @escaping () -> Void) {
    let transition: ContainedViewLayoutTransition = .animated(duration: duration, curve: curve)
    let sourceNode = itemNode.mainContextSourceNode
    let contentNode = sourceNode.contentNode

    for tile in tiles {
        tile.frame = containerNode.view.convert(tile.sourceFrame, from: nil)
        containerNode.view.addSubview(tile)
    }
    // The chat lays out for the emptied field first; until then the message is not shown where it lands.
    contentNode.layer.isHidden = true
    Queue.mainQueue().justDispatch { [weak itemNode, weak containerNode, weak coordinateView] in
        contentNode.layer.isHidden = false
        guard let itemNode, let containerNode, let coordinateView else {
            return
        }
        itemNode.cancelInsertionAnimations()

        sourceNode.isExtractedToContextPreview = true
        sourceNode.isExtractedToContextPreviewUpdated?(true)

        let contentRect = sourceNode.contentRect
        let targetRect = sourceNode.view.convertAcrossWindows(contentRect, to: coordinateView)
        containerNode.addSubnode(contentNode)
        for tile in tiles {
            containerNode.view.bringSubviewToFront(tile)
        }
        containerNode.frame = targetRect.offsetBy(dx: -contentRect.minX, dy: -contentRect.minY)
        sourceNode.updateAbsoluteRect?(containerNode.frame, mainWindowScreenBounds.size)

        var mediaNodes: [(node: ASDisplayNode, frame: CGRect)] = []
        for case let mediaContentNode as ChatMessageMediaBubbleContentNode in itemNode.contentNodes {
            guard let message = mediaContentNode.item?.message else {
                continue
            }
            for media in message.media {
                if let (node, _, _) = mediaContentNode.transitionNode(messageId: message.id, media: media, adjustRect: false) {
                    mediaNodes.append((node, node.view.convert(node.bounds, to: containerNode.view)))
                    break
                }
            }
        }

        let cornerRadius = itemNode.item?.presentationData.chatBubbleCorners.mainRadius ?? 0.0
        for tile in tiles.dropFirst(mediaNodes.count) {
            tile.removeFromSuperview()
        }
        var sourceMaxY: CGFloat = 0.0
        var mediaMaxY: CGFloat = 0.0
        for (tile, media) in zip(tiles, mediaNodes) {
            let sourceFrame = containerNode.view.convert(tile.sourceFrame, from: nil)
            sourceMaxY = max(sourceMaxY, sourceFrame.maxY)
            mediaMaxY = max(mediaMaxY, media.frame.maxY)
            tile.frame = sourceFrame
        }

        // Before the media is where it belongs, only the tiles show it.
        for (tile, media) in zip(tiles, mediaNodes) {
            media.node.layer.animateAlpha(from: 0.0, to: 0.0, duration: duration)

            var corners: CACornerMask = []
            // The insets of the media in the bubble are smaller than this, a line of text or a name is larger.
            let tolerance: CGFloat = 6.0
            let isAtMinX = media.frame.minX - contentRect.minX < tolerance
            let isAtMaxX = contentRect.maxX - media.frame.maxX < tolerance
            let isAtMinY = media.frame.minY - contentRect.minY < tolerance
            let isAtMaxY = contentRect.maxY - media.frame.maxY < tolerance
            if isAtMinX && isAtMinY {
                corners.insert(.layerMinXMinYCorner)
            }
            if isAtMaxX && isAtMinY {
                corners.insert(.layerMaxXMinYCorner)
            }
            if isAtMinX && isAtMaxY {
                corners.insert(.layerMinXMaxYCorner)
            }
            if isAtMaxX && isAtMaxY {
                corners.insert(.layerMaxXMaxYCorner)
            }
            tile.fly(to: media.frame, roundedCorners: corners, cornerRadius: cornerRadius, transition: transition)
        }

        // The caption starts under the tiles, as it was in the field.
        contentNode.layer.animateAlpha(from: 0.0, to: 1.0, duration: min(0.2, duration))
        contentNode.layer.animatePosition(from: CGPoint(x: 0.0, y: sourceMaxY - mediaMaxY), to: CGPoint(), duration: duration, timingFunction: curve.timingFunction, mediaTimingFunction: curve.mediaTimingFunction, additive: true, force: true, completion: { _ in
            let fadeDuration = 0.12
            for tile in tiles {
                tile.alpha = 0.0
                tile.layer.animateAlpha(from: 1.0, to: 0.0, duration: fadeDuration)
            }
            Queue.mainQueue().after(fadeDuration, completion)
        })
    }
}
