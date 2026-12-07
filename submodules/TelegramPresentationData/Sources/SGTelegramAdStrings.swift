import SGStrings

public extension PresentationStrings {
    var sgTelegramAdLabel: String {
        return "TelegramAds.Label".i18n(self.baseLanguageCode)
    }

    func sgTelegramAdRecommendedLabel(status: String) -> String {
        return "TelegramAds.RecommendedLabel".i18n(self.baseLanguageCode, args: status)
    }

    var sgAboutTelegramAd: String {
        return "TelegramAds.About".i18n(self.baseLanguageCode)
    }

    var sgTelegramAdDisclosure: String {
        return "TelegramAds.Disclosure".i18n(self.baseLanguageCode)
    }

    var sgTelegramAdChannelTerms: String {
        return "TelegramAds.ChannelTerms".i18n(self.baseLanguageCode)
    }
}
