import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import ItemListPeerItem
import PresentationDataUtils
import AccountContext
import SGStrings
import ZXCHiddenChats

private final class Arguments {
    let context: AccountContext
    let open: (EnginePeer) -> Void
    let show: (EnginePeer.Id) -> Void
    let setRevealed: (EnginePeer.Id?, EnginePeer.Id?) -> Void

    init(context: AccountContext, open: @escaping (EnginePeer) -> Void, show: @escaping (EnginePeer.Id) -> Void, setRevealed: @escaping (EnginePeer.Id?, EnginePeer.Id?) -> Void) {
        self.context = context
        self.open = open
        self.show = show
        self.setRevealed = setRevealed
    }
}

private struct Entry: ItemListNodeEntry {
    let index: Int32
    let peer: EnginePeer
    let unreadCount: Int
    let isRevealed: Bool
    let dateTimeFormat: PresentationDateTimeFormat
    let nameDisplayOrder: PresentationPersonNameOrder
    let showTitle: String

    var section: ItemListSectionId {
        return 0
    }

    var stableId: EnginePeer.Id {
        return self.peer.id
    }

    static func <(lhs: Entry, rhs: Entry) -> Bool {
        return lhs.index < rhs.index
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! Arguments
        let peer = self.peer
        let revealOptions = ItemListPeerItemRevealOptions(options: [ItemListPeerItemRevealOption(type: .accent, title: self.showTitle, action: {
            arguments.show(peer.id)
        })])
        return ItemListPeerItem(
            presentationData: presentationData,
            systemStyle: .glass,
            dateTimeFormat: self.dateTimeFormat,
            nameDisplayOrder: self.nameDisplayOrder,
            context: arguments.context,
            peer: peer,
            presence: nil,
            text: .none,
            label: self.unreadCount > 0 ? .badge("\(self.unreadCount)") : .none,
            editing: ItemListPeerItemEditing(editable: true, editing: false, revealed: self.isRevealed),
            revealOptions: revealOptions,
            switchValue: nil,
            enabled: true,
            selectable: true,
            sectionId: self.section,
            action: {
                arguments.open(peer)
            },
            setPeerIdWithRevealedOptions: { peerId, fromPeerId in
                arguments.setRevealed(peerId, fromPeerId)
            },
            removePeer: { peerId in
                arguments.show(peerId)
            }
        )
    }
}

/// Asks for Face ID, then opens the list of the hidden chats. It closes, with a chat opened from it, when the app goes to
/// the background.
public func zxcOpenHiddenChats(context: AccountContext, navigationController: NavigationController?) {
    let lang = context.sharedContext.currentPresentationData.with({ $0 }).strings.baseLanguageCode
    ZXCHiddenChats.shared.unlock(reason: i18n("ZXC.Hidden.Reason", lang), completion: { [weak navigationController] in
        guard let navigationController else {
            return
        }
        navigationController.pushViewController(hiddenChatsController(context: context))
        ZXCHiddenChats.shared.whenLocked { [weak navigationController] in
            navigationController?.popToRoot(animated: false)
        }
    })
}

private func hiddenChatsController(context: AccountContext) -> ViewController {
    let revealedPeerId = ValuePromise<EnginePeer.Id?>(nil, ignoreRepeated: true)
    let currentRevealedPeerId = Atomic<EnginePeer.Id?>(value: nil)
    var openImpl: ((EnginePeer) -> Void)?

    let arguments = Arguments(context: context, open: { peer in
        openImpl?(peer)
    }, show: { peerId in
        ZXCHiddenChats.shared.set(peerId.toInt64(), isHidden: false)
    }, setRevealed: { peerId, fromPeerId in
        let current = currentRevealedPeerId.with { $0 }
        if (peerId == nil && fromPeerId == current) || (peerId != nil && fromPeerId == nil) {
            let _ = currentRevealedPeerId.swap(peerId)
            revealedPeerId.set(peerId)
        }
    })

    let peers = ZXCHiddenChats.shared.signal
    |> mapToSignal { ids -> Signal<[(EnginePeer, Int)], NoError> in
        let ids = ids.sorted().map { EnginePeer.Id($0) }
        return context.engine.data.subscribe(
            EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))),
            EngineDataMap(ids.map { TelegramEngine.EngineData.Item.Messages.PeerUnreadCount(id: $0) })
        )
        |> map { peers, unreadCounts -> [(EnginePeer, Int)] in
            // A chat of another account is not known here.
            return ids.compactMap { id -> (EnginePeer, Int)? in
                guard let maybePeer = peers[id], let peer = maybePeer else {
                    return nil
                }
                return (peer, unreadCounts[id] ?? 0)
            }
        }
    }

    let signal = combineLatest(context.sharedContext.presentationData, peers, revealedPeerId.get())
    |> deliverOnMainQueue
    |> map { presentationData, peers, revealedPeerId -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let entries = peers.enumerated().map { index, item in
            return Entry(index: Int32(index), peer: item.0, unreadCount: item.1, isRevealed: item.0.id == revealedPeerId, dateTimeFormat: presentationData.dateTimeFormat, nameDisplayOrder: presentationData.nameDisplayOrder, showTitle: i18n("ZXC.Hidden.Show", lang))
        }
        let itemListData = ItemListPresentationData(presentationData)
        let emptyStateItem = entries.isEmpty ? ItemListTextEmptyStateItem(text: i18n("ZXC.Hidden.Empty", lang)) : nil
        let controllerState = ItemListControllerState(presentationData: itemListData, title: .text(i18n("ZXC.Hidden.Title", lang)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: itemListData, entries: entries, style: .blocks, emptyStateItem: emptyStateItem, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    openImpl = { [weak controller] peer in
        guard let navigationController = controller?.navigationController as? NavigationController else {
            return
        }
        context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
    }
    return controller
}
