import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import ItemListUI
import PresentationDataUtils
import AccountContext
import UndoUI
import SGStrings

private final class Arguments {
    let copy: ((String) -> Void)?

    init(copy: ((String) -> Void)?) {
        self.copy = copy
    }
}

private enum Entry: ItemListNodeEntry {
    case header(index: Int32, text: String)
    case text(index: Int32, text: String)

    private var index: Int32 {
        switch self {
        case let .header(index, _), let .text(index, _):
            return index
        }
    }

    var section: ItemListSectionId {
        return self.index
    }

    var stableId: Int32 {
        switch self {
        case let .header(index, _):
            return index * 2
        case let .text(index, _):
            return index * 2 + 1
        }
    }

    static func <(lhs: Entry, rhs: Entry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! Arguments
        switch self {
        case let .header(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .text(_, text):
            let copy = arguments.copy.map { copy in
                return { copy(text) }
            }
            return ItemListMultilineTextItem(presentationData: presentationData, text: text, enabledEntityTypes: [], sectionId: self.section, style: .blocks, longTapAction: copy)
        }
    }
}

/// The texts of an edited message, the current one first.
public func zxcEditHistoryController(context: AccountContext, versions: [ZXCMessageVersion], current: ZXCMessageVersion, canCopy: Bool) -> ViewController {
    var presentImpl: ((ViewController) -> Void)?
    let arguments = Arguments(copy: canCopy ? { text in
        UIPasteboard.general.string = text
        let presentationData = context.sharedContext.currentPresentationData.with({ $0 })
        presentImpl?(UndoOverlayController(presentationData: presentationData, content: .copy(text: presentationData.strings.Conversation_MessageCopied), elevatedLayout: false, action: { _ in return false }))
    } : nil)

    let signal = context.sharedContext.presentationData
    |> deliverOnMainQueue
    |> map { presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        var entries: [Entry] = []
        for (offset, version) in ([current] + versions.reversed()).enumerated() {
            let index = Int32(offset)
            let date = stringForFullDate(timestamp: version.date, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat)
            entries.append(.header(index: index, text: offset == 0 ? "\(i18n("ZXC.Edits.Current", lang)), \(date)" : date))
            entries.append(.text(index: index, text: version.text))
        }
        let itemListData = ItemListPresentationData(presentationData)
        let controllerState = ItemListControllerState(presentationData: itemListData, title: .text(i18n("ZXC.Edits.History", lang)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        return (controllerState, (ItemListNodeState(presentationData: itemListData, entries: entries, style: .blocks, animateChanges: false), arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    presentImpl = { [weak controller] c in
        controller?.present(c, in: .current)
    }
    return controller
}
