import Foundation
import UIKit
import Display
import AccountContext
import UndoUI
import SGStrings

/// What a tap on the author's badge says.
public func zxcPresentAuthorNote(context: AccountContext) {
    let presentationData = context.sharedContext.currentPresentationData.with({ $0 })
    context.sharedContext.mainWindow?.present(UndoOverlayController(
        presentationData: presentationData,
        content: .info(title: nil, text: i18n("ZXC.Badge.Author", presentationData.strings.baseLanguageCode), timeout: nil, customUndoText: nil),
        elevatedLayout: false,
        animateInAsReplacement: false,
        action: { _ in return false }
    ), on: .root)
}
