import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import SGStrings
import ZXCGhost
import ZXCHiddenChatsUI

private final class GhostReferenceContentSource: ContextReferenceContentSource {
    private let sourceView: UIView

    init(sourceView: UIView) {
        self.sourceView = sourceView
    }

    func transitionInfo() -> ContextControllerReferenceViewInfo? {
        return ContextControllerReferenceViewInfo(referenceView: self.sourceView, contentAreaInScreenSpace: mainWindowScreenBounds)
    }
}

private func menuIcon(_ name: String) -> (PresentationTheme) -> UIImage? {
    return { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/\(name)"), color: theme.contextMenu.primaryColor)
    }
}

private func checkIcon(_ isOn: Bool) -> (PresentationTheme) -> UIImage? {
    return isOn ? menuIcon("Check") : { _ in return nil }
}

/// The menu of the chat list's ghost: every switch, the timer and the hidden chats.
func presentGhostMenu(context: AccountContext, controller: ViewController, sourceView: UIView, gesture: ContextGesture?) {
    let contextController = makeContextController(
        context: context,
        presentationData: context.sharedContext.currentPresentationData.with({ $0 }),
        source: .reference(GhostReferenceContentSource(sourceView: sourceView)),
        items: .single(ContextController.Items(content: .list(ghostMenuItems(context: context, controller: controller)))),
        gesture: gesture
    )
    controller.presentInGlobalOverlay(contextController)
}

private func ghostMenuItems(context: AccountContext, controller: ViewController) -> [ContextMenuItem] {
    let ghost = ZXCGhost.shared
    let settings = ghost.current
    let lang = context.sharedContext.currentPresentationData.with({ $0 }).strings.baseLanguageCode
    let refresh: (ContextControllerProtocol?) -> Void = { [weak controller] c in
        guard let controller else {
            return
        }
        c?.setItems(.single(ContextController.Items(content: .list(ghostMenuItems(context: context, controller: controller)))), minHeight: nil, animated: false)
    }
    let toggleItem: (GhostToggle, String, Bool) -> ContextMenuItem = { toggle, text, isOn in
        return .action(ContextMenuActionItem(text: text, icon: checkIcon(isOn), action: { c, _ in
            ghost.set(toggle, !isOn)
            refresh(c)
        }, accessibilityIsSelected: isOn))
    }

    var enabledText = i18n("ZXC.Ghost.Enabled", lang)
    if settings.isEnabled, let until = ghost.until {
        enabledText = i18n("ZXC.Ghost.EnabledUntil", lang, DateFormatter.localizedString(from: until, dateStyle: .none, timeStyle: .short))
    }
    var items: [ContextMenuItem] = [toggleItem(.enabled, enabledText, settings.isEnabled)]
    for (text, hours) in [("ZXC.Ghost.For1Hour", 1.0), ("ZXC.Ghost.For8Hours", 8.0)] {
        items.append(.action(ContextMenuActionItem(text: i18n(text, lang), icon: menuIcon("Timer"), action: { c, _ in
            ghost.enable(for: hours * 60.0 * 60.0)
            refresh(c)
        })))
    }
    if settings.isEnabled {
        items.append(.separator)
        items.append(toggleItem(.hideReads, i18n("ZXC.Ghost.HideReads", lang), settings.isOn(.hideReads)))
        items.append(toggleItem(.hideOnline, i18n("ZXC.Ghost.HideOnline", lang), settings.isOn(.hideOnline)))
        items.append(toggleItem(.hideTyping, i18n("ZXC.Ghost.HideTyping", lang), settings.isOn(.hideTyping)))
        items.append(toggleItem(.hideStoryViews, i18n("ZXC.Ghost.HideStoryViews", lang), settings.isOn(.hideStoryViews)))
    }
    items.append(.separator)
    items.append(.action(ContextMenuActionItem(text: i18n("ZXC.Hidden.Title", lang), icon: menuIcon("Lock"), action: { [weak controller] _, f in
        f(.default)
        zxcOpenHiddenChats(context: context, navigationController: controller?.navigationController as? NavigationController)
    })))
    return items
}

/// "Ghost in This Chat" in the menu of a chat in the list: as in the settings, always or never.
public func zxcGhostChatMenuItem(context: AccountContext, peerId: EnginePeer.Id) -> ContextMenuItem {
    let lang = context.sharedContext.currentPresentationData.with({ $0 }).strings.baseLanguageCode
    return .action(ContextMenuActionItem(text: i18n("ZXC.Ghost.InChat", lang), icon: menuIcon("Eye"), action: { c, _ in
        let ghost = ZXCGhost.shared
        let peerId = peerId.toInt64()
        let current = ghost.mode(for: peerId)
        let choices: [(String, GhostChatMode?)] = [("ZXC.Ghost.InChat.Default", nil), ("ZXC.Ghost.InChat.Always", .always), ("ZXC.Ghost.InChat.Never", .never)]
        let items = choices.map { text, mode -> ContextMenuItem in
            return .action(ContextMenuActionItem(text: i18n(text, lang), icon: checkIcon(mode == current), action: { _, f in
                ghost.setMode(mode, for: peerId)
                f(.default)
            }, accessibilityIsSelected: mode == current))
        }
        c?.setItems(.single(ContextController.Items(content: .list(items))), minHeight: nil, animated: true)
    }))
}
