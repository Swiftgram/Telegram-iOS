import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

/// Puts a line in place of the account's "About" text, and the text back. Main queue.
final class SpotifyAbout {
    /// Telegram answers frequent profile changes with a flood wait.
    private static let pause = 60.0

    private let context: AccountContext
    private var wanted: String?
    private var isBusy = false
    private var nextChange = 0.0
    private var isWaiting = false

    init(context: AccountContext) {
        self.context = context
    }

    private var key: String {
        return "zxcSpotifyAbout\(self.context.account.peerId.toInt64())"
    }

    private var record: AboutRecord? {
        get {
            return UserDefaults.standard.data(forKey: self.key).flatMap { try? JSONDecoder().decode(AboutRecord.self, from: $0) }
        }
        set {
            UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: self.key)
        }
    }

    /// Whether the profile still has a line, or may have one.
    var hasLine: Bool {
        return self.record != nil
    }

    func lineLimit() -> Int {
        return Int(self.context.userLimits.maxAboutLength)
    }

    /// nil brings the user's own text back.
    func show(_ line: String?) {
        guard self.wanted != line || (line == nil && self.hasLine) else {
            return
        }
        self.wanted = line
        self.apply()
    }

    private func apply() {
        guard !self.isBusy, self.wanted != nil || self.hasLine else {
            return
        }
        // Only a new line waits: the user's own text comes back at once.
        let delay = self.nextChange - ProcessInfo.processInfo.systemUptime
        if self.wanted != nil && delay > 0.0 {
            self.applyLater(delay)
            return
        }
        self.isBusy = true
        let line = self.wanted
        let engine = self.context.engine
        let peerId = self.context.account.peerId
        // The server's copy: the text may have been changed on another device.
        let _ = (engine.peers.fetchAndUpdateCachedPeerData(peerId: peerId)
        |> take(1)
        |> mapToSignal { isUpdated -> Signal<String?, NoError> in
            guard isUpdated else {
                return .single(nil)
            }
            return engine.data.get(TelegramEngine.EngineData.Item.Peer.AboutText(id: peerId))
            |> map { about -> String? in
                switch about {
                case let .known(text):
                    return text ?? ""
                case .unknown:
                    return nil
                }
            }
        }
        |> deliverOnMainQueue).startStandalone(next: { current in
            guard let current else {
                self.finish(line: line, isDone: false)
                return
            }
            let step = AboutPlan.step(current: current, record: self.record, line: line)
            self.record = step.record
            guard let text = step.send else {
                self.finish(line: line, isDone: true)
                return
            }
            let _ = (engine.accountData.updateAbout(about: text)
            |> deliverOnMainQueue).startStandalone(error: { _ in
                self.finish(line: line, isDone: false)
            }, completed: {
                if line == nil {
                    self.record = nil
                }
                self.nextChange = ProcessInfo.processInfo.systemUptime + SpotifyAbout.pause
                self.finish(line: line, isDone: true)
            })
        })
    }

    private func finish(line: String?, isDone: Bool) {
        self.isBusy = false
        if !isDone {
            self.nextChange = ProcessInfo.processInfo.systemUptime + SpotifyAbout.pause
            self.applyLater(SpotifyAbout.pause)
        } else if self.wanted != line {
            self.apply()
        }
    }

    private func applyLater(_ delay: Double) {
        guard !self.isWaiting else {
            return
        }
        self.isWaiting = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            self.isWaiting = false
            self.apply()
        }
    }
}
