import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import ZXCGhost

public struct SpotifyState: Equatable {
    public var isConnected: Bool
    public var track: NowPlaying?

    public var isPlaying: Bool {
        return self.track != nil
    }
}

/// The user's Spotify: what plays now, and the line about it in the profile. Works only while the app is open. Main queue.
public final class ZXCSpotify {
    public static let shared = ZXCSpotify()

    private static let clientIdKey = "zxcSpotifyClientId"
    private static let ownerKey = "zxcSpotifyProfile"
    private static let interval = 20.0

    private let client = SpotifyClient()
    private let promise: ValuePromise<SpotifyState>
    private var state: SpotifyState {
        didSet {
            self.promise.set(self.state)
            self.updateProfile()
        }
    }

    private var cover: (url: URL, image: UIImage)?
    private var about: SpotifyAbout?
    private var accountPeerId: Int64?
    private var isInForeground = false
    /// Changes when the polling starts or stops: an answer or a timer of an earlier one does nothing.
    private var polling = 0
    private var foregroundDisposable: Disposable?
    private var ghostDisposable: Disposable?

    private init() {
        let state = SpotifyState(isConnected: self.client.isConnected, track: nil)
        self.state = state
        self.promise = ValuePromise(state, ignoreRepeated: true)
    }

    public var signal: Signal<SpotifyState, NoError> {
        return self.promise.get()
    }

    /// Whether the user's own profile has the card.
    public var showsCard: Bool {
        return self.state.track != nil
    }

    /// The Client ID of the user's own app at developer.spotify.com. It is not a secret.
    public var clientId: String? {
        return UserDefaults.standard.string(forKey: ZXCSpotify.clientIdKey)
    }

    public static func isClientId(_ text: String) -> Bool {
        return text.count == 32 && text.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// The app needs a little time in the background to bring the user's own text back.
    public var needsTimeToFinish: Bool {
        return self.about?.hasLine ?? false
    }

    /// With the account that is on screen now.
    public func start(context: AccountContext) {
        self.about?.show(nil)
        self.about = SpotifyAbout(context: context)
        self.accountPeerId = context.account.peerId.toInt64()
        self.foregroundDisposable?.dispose()
        self.foregroundDisposable = (context.sharedContext.applicationBindings.applicationInForeground
        |> deliverOnMainQueue).startStrict(next: { [weak self] value in
            guard let self else {
                return
            }
            self.isInForeground = value
            self.restart()
            self.updateProfile()
        })
        if self.ghostDisposable == nil {
            self.ghostDisposable = (ZXCGhost.shared.signal
            |> deliverOnMainQueue).startStrict(next: { [weak self] _ in
                self?.updateProfile()
            })
        }
    }

    @MainActor
    public func connect(clientId: String, window: UIWindow, completion: @escaping (Bool?) -> Void) {
        self.client.connect(clientId: clientId, window: window, completion: { [weak self] result in
            if result == true, let self {
                UserDefaults.standard.set(clientId, forKey: ZXCSpotify.clientIdKey)
                self.state.isConnected = true
                self.restart()
            }
            completion(result)
        })
    }

    public func disconnect() {
        self.client.disconnect()
        self.state = SpotifyState(isConnected: false, track: nil)
        self.restart()
    }

    /// One account shows the track: the one it was turned on in.
    public func showsInProfile(_ peerId: EnginePeer.Id) -> Bool {
        return UserDefaults.standard.object(forKey: ZXCSpotify.ownerKey) as? Int64 == peerId.toInt64()
    }

    public func setShowsInProfile(_ peerId: EnginePeer.Id, _ value: Bool) {
        if value {
            UserDefaults.standard.set(peerId.toInt64(), forKey: ZXCSpotify.ownerKey)
        } else {
            UserDefaults.standard.removeObject(forKey: ZXCSpotify.ownerKey)
        }
        self.updateProfile()
    }

    func loadCover(_ url: URL, completion: @escaping (UIImage?) -> Void) {
        if let cover = self.cover, cover.url == url {
            completion(cover.image)
            return
        }
        self.client.image(url, completion: { [weak self] image in
            if let image {
                self?.cover = (url, image)
            }
            completion(image)
        })
    }

    private func updateProfile() {
        guard let about = self.about else {
            return
        }
        // A track in the profile tells that the user is here: the ghost mode hides it.
        let isShown = self.isInForeground && self.accountPeerId == UserDefaults.standard.object(forKey: ZXCSpotify.ownerKey) as? Int64 && !ZXCGhost.shared.current.isEnabled
        about.show(isShown ? self.state.track?.line(limit: about.lineLimit()) : nil)
    }

    private func restart() {
        self.polling += 1
        if self.isInForeground && self.state.isConnected {
            self.poll(self.polling)
        }
    }

    private func poll(_ polling: Int) {
        guard polling == self.polling, let clientId = self.clientId else {
            return
        }
        self.client.nowPlaying(clientId: clientId, completion: { [weak self] answer in
            guard let self, polling == self.polling else {
                return
            }
            var delay = ZXCSpotify.interval
            switch answer {
            case let .playing(track):
                self.state.track = track
                delay = track?.nextRequest(interval: delay) ?? delay
            case let .failed(retryAfter):
                delay = max(delay, retryAfter ?? 0.0)
            case .signedOut:
                self.disconnect()
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.poll(polling)
            }
        })
    }
}
