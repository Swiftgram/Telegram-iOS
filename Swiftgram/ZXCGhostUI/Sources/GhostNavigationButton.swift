import Foundation
import UIKit
import Display
import AccountContext
import TelegramPresentationData
import NavigationBarComponent
import UndoUI
import SGStrings
import ZXCGhost

// Kept: the navigation bar compares images by identity.
private let ghostOnImage = ghostImage(filled: true)
private let ghostOffImage = ghostImage(filled: false)

/// The chat list's ghost: filled while the ghost mode is on. A tap switches it, a long press opens its menu.
public func zxcGhostNavigationButton(context: AccountContext, controller: @escaping () -> ViewController?) -> NavigationBarComponent.Button {
    let isEnabled = ZXCGhost.shared.current.isEnabled
    let strings = context.sharedContext.currentPresentationData.with({ $0 }).strings
    return NavigationBarComponent.Button(
        id: "zxcGhost",
        content: .image(isEnabled ? ghostOnImage : ghostOffImage),
        action: { _ in
            let value = !ZXCGhost.shared.current.isEnabled
            ZXCGhost.shared.set(.enabled, value)
            
            let presentationData = context.sharedContext.currentPresentationData.with({ $0 })
            let text = i18n(value ? "ZXC.Ghost.TurnedOn" : "ZXC.Ghost.TurnedOff", presentationData.strings.baseLanguageCode)
            controller()?.present(UndoOverlayController(
                presentationData: presentationData,
                content: .info(title: nil, text: text, timeout: nil, customUndoText: nil),
                elevatedLayout: false,
                animateInAsReplacement: true,
                action: { _ in return false }
            ), in: .current)
        },
        contextAction: { sourceView, gesture in
            if let controller = controller() {
                presentGhostMenu(context: context, controller: controller, sourceView: sourceView, gesture: gesture)
            }
        },
        accessibilityValue: isEnabled ? strings.VoiceOver_Common_On : strings.VoiceOver_Common_Off,
        accessibilityLabel: i18n("ZXC.Ghost.Header", strings.baseLanguageCode)
    )
}

private func ghostImage(filled: Bool) -> UIImage {
    return UIGraphicsImageRenderer(size: CGSize(width: 24.0, height: 24.0)).image { context in
        let body = UIBezierPath()
        body.move(to: CGPoint(x: 5.0, y: 20.5))
        body.addLine(to: CGPoint(x: 5.0, y: 10.5))
        body.addArc(withCenter: CGPoint(x: 12.0, y: 10.5), radius: 7.0, startAngle: .pi, endAngle: 0.0, clockwise: true)
        body.addLine(to: CGPoint(x: 19.0, y: 20.5))
        body.addLine(to: CGPoint(x: 16.67, y: 18.3))
        body.addLine(to: CGPoint(x: 14.33, y: 20.5))
        body.addLine(to: CGPoint(x: 12.0, y: 18.3))
        body.addLine(to: CGPoint(x: 9.67, y: 20.5))
        body.addLine(to: CGPoint(x: 7.33, y: 18.3))
        body.close()
        body.lineWidth = 1.66
        body.lineJoinStyle = .round
        
        UIColor.black.set()
        body.stroke()
        if filled {
            body.fill()
            context.cgContext.setBlendMode(.clear)
        }
        for x in [9.4, 14.6] {
            context.cgContext.fillEllipse(in: CGRect(x: x - 1.25, y: 9.4, width: 2.5, height: 3.0))
        }
    }.withRenderingMode(.alwaysTemplate)
}
