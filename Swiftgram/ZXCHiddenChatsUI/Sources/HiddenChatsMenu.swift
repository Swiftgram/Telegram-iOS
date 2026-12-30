import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import UndoUI
import SGStrings
import ZXCHiddenChats

/// "Hide Chat" in the menu of a chat in the list.
public func zxcHideChatMenuItem(context: AccountContext, peerId: EnginePeer.Id, present: @escaping (ViewController) -> Void) -> ContextMenuItem {
    let lang = context.sharedContext.currentPresentationData.with({ $0 }).strings.baseLanguageCode
    return .action(ContextMenuActionItem(text: i18n("ZXC.Hidden.Hide", lang), icon: { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Lock"), color: theme.contextMenu.primaryColor)
    }, action: { _, f in
        f(.default)
        let store = ZXCHiddenChats.shared
        let canHide = store.canAuthenticate
        if canHide {
            store.set(peerId.toInt64(), isHidden: true)
        }
        present(UndoOverlayController(
            presentationData: context.sharedContext.currentPresentationData.with({ $0 }),
            content: .info(title: nil, text: i18n(canHide ? "ZXC.Hidden.Done" : "ZXC.Hidden.NoPasscode", lang), timeout: nil, customUndoText: nil),
            elevatedLayout: false,
            action: { _ in return false }
        ))
    }))
}
