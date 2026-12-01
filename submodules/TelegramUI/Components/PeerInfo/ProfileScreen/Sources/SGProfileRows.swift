import SGSimpleSettings
import SGStrings
import Foundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import PeerInfoData
import ProfileModel
import TelegramPresentationData
import TelegramStringFormatting
import CountrySelectionUI

struct SGProfileMembership {
    let chatTitle: String?
    let joinedAt: Int32

    static func fetch(context: AccountContext, chatPeerId: EnginePeer.Id, participantId: EnginePeer.Id) -> Signal<SGProfileMembership?, NoError> {
        guard SGSimpleSettings.shared.showJoinDate else {
            return .single(nil)
        }
        return combineLatest(
            context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: chatPeerId)),
            context.engine.peers.fetchChannelParticipant(peerId: chatPeerId, participantId: participantId)
        )
        |> map { peer, participant -> SGProfileMembership? in
            guard let participant, case let .member(_, invitedAt, _, _, _, _) = participant else {
                return nil
            }
            // Use the forum's peer title, not a topic's navigation title.
            return SGProfileMembership(chatTitle: peer?.compactDisplayTitle, joinedAt: invitedAt)
        }
    }
}

extension ProfileScreenComponent {
    static func sgProfileRows(data: PeerInfoScreenData, context: AccountContext, strings: PresentationStrings, membership: SGProfileMembership?, isMyProfile: Bool) -> [(row: ProfileInfoCardView.Row, interaction: ProfileRowInteraction)] {
        guard let peer = data.peer else {
            return []
        }
        let settings = SGSimpleSettings.shared
        let locale = strings.baseLanguageCode
        let colors = ProfileInfoCardView.textSentinels
        var rows: [(row: ProfileInfoCardView.Row, interaction: ProfileRowInteraction)] = []

        func append(_ id: String, _ label: String, _ text: String = "", menu: ProfileMenuItem? = nil) {
            let isSingleLine = text.isEmpty
            let row = ProfileInfoCardView.Row(
                id: id,
                label: isSingleLine ? "" : label,
                value: NSAttributedString(string: isSingleLine ? label : text, attributes: ProfileInfoCardView.valueAttributes(color: colors.value)),
                isAction: isSingleLine,
                hasTap: menu != nil,
                hasMenu: menu != nil,
                accessibilityLabel: isSingleLine ? label : "\(label), \(text)",
                accessibilityMoreLabel: menu == nil ? "" : strings.Common_More
            )
            let interaction = ProfileRowInteraction(tap: menu == nil ? .none : .menu, menu: menu.map { [.item($0)] } ?? [])
            rows.append((row, interaction))
        }

        func copy(_ text: String, title: String, copiedKey: String) -> ProfileMenuItem {
            return ProfileMenuItem(kind: .sgCopyProfileValue(title: title), action: .sgCopyProfileValue(text: text, copiedTitle: i18n(copiedKey, locale)))
        }

        if settings.showProfileId {
            let id = String(peer.id.id._internalGetInt64Value())
            let idText: String?
            switch peer {
            case .user, .legacyGroup:
                idText = id
            case .channel:
                idText = "-100" + id
            default:
                idText = nil
            }
            if let idText {
                append("sgProfileId", "\(i18n("Chat.ID", locale)): \(idText)", menu: copy(idText, title: i18n("Chat.ID.Copy", locale), copiedKey: "Chat.ID.Copied"))
            }
        }
        if settings.showDC {
            let dc = (peer.smallProfileImage?.resource as? CloudPeerPhotoSizeMediaResource)?.datacenterId
            var countryText = ""
            if let countryCode = (data.cachedData as? CachedUserData)?.peerStatusSettings?.phoneCountry {
                let country = context.currentCountriesConfiguration.with { $0 }.countries.first(where: { $0.id == countryCode })
                let name: String
                if let country {
                    name = country.localizedName ?? country.name
                } else if countryCode == "FT" {
                    name = strings.Chat_NonContactUser_AnonymousNumber
                } else if countryCode == "TS" {
                    name = "Test"
                } else {
                    name = ""
                }
                countryText = emojiFlagForISOCountryCode(countryCode) + " " + name
            }
            if dc != nil || !countryText.isEmpty {
                append("sgProfileDC", "dc: \(dc.map { String($0) } ?? "?")", countryText, menu: ProfileMenuItem(kind: .sgOpenDatacenterInfo(title: i18n("Chat.DataCenter.LearnMore", locale)), action: .sgOpenDatacenterInfo))
            }
        }
        if settings.showCreationDate, let timestamp = data.channelCreationTimestamp {
            let text = stringForDate(timestamp: timestamp, strings: strings)
            append("sgProfileCreationDate", i18n("Chat.Created.Label", locale), text, menu: copy(text, title: strings.Chat_Context_Date_Copy, copiedKey: "Chat.Created.Copied"))
        }
        if settings.showJoinDate, let membership {
            let text = stringForDate(timestamp: membership.joinedAt, strings: strings)
            append("sgProfileJoinDate", i18n("Chat.JoinedDateTitle", locale, membership.chatTitle ?? "chat"), text, menu: copy(text, title: strings.Chat_Context_Date_Copy, copiedKey: "Chat.JoinedDate.Copied"))
        }
        if settings.showRegDate {
            var text = ""
            if let registrationDate = (data.cachedData as? CachedUserData)?.peerStatusSettings?.registrationDate {
                let parts = registrationDate.components(separatedBy: ".")
                if parts.count == 2, let month = Int32(parts[0]), (1 ... 12).contains(month), let year = Int32(parts[1]), year >= 1900 {
                    text = stringForMonth(strings: strings, month: month - 1, ofYear: year - 1900)
                }
            }
            if text.isEmpty, let regDate = data.regDate, let timestamp = Int32(exactly: (regDate.from + regDate.to) / 2) {
                let date = Date(timeIntervalSince1970: Double(timestamp))
                switch context.currentAppConfiguration.with({ $0 }).sgWebSettings.global.regdateFormat {
                case "year":
                    text = stringForDateWithoutDayAndMonth(date: date, strings: strings)
                case "month":
                    text = stringForDateWithoutDay(date: date, strings: strings)
                default:
                    text = stringForDate(timestamp: timestamp, strings: strings)
                }
            }
            if !text.isEmpty {
                append("sgProfileRegistrationDate", i18n("Chat.RegDate", locale), text, menu: copy(text, title: strings.Chat_Context_Date_Copy, copiedKey: "Chat.RegDate.Copied"))
            }
        }
        if !isMyProfile, case let .user(user) = peer, user.flags.contains(.mutualContact) {
            append("sgProfileMutualContact", i18n("MutualContact.Label", locale))
        }
        return rows
    }
}
