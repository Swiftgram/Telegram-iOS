import SGAPIToken
import SGAPIWebSettings
import AccountContext
import Display
import SwiftSignalKit
import TelegramCore

public func sgOpenChatListAnnouncement(context: AccountContext, id: String, url: String, needAuth: Bool, permanent: Bool, navigationController: @escaping () -> NavigationController?) {
    let open: (String) -> Void = { url in
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: url, forceExternal: false, presentationData: context.sharedContext.currentPresentationData.with { $0 }, navigationController: navigationController(), dismissInput: {})
    }
    if needAuth {
        let _ = (getSGSettingsURL(context: context, url: url)
        |> deliverOnMainQueue).startStandalone(next: open)
    } else {
        Queue.mainQueue().async {
            open(url)
        }
    }
    if !permanent {
        Queue.mainQueue().after(0.6) {
            dismissSGProvidedSuggestion(suggestionId: id)
            postSGWebSettingsInteractivelly(context: context, data: ["skip_announcement_id": id])
        }
    }
}
