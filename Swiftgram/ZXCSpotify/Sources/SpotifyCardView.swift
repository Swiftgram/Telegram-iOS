import Foundation
import UIKit
import SwiftSignalKit
import SGStrings

/// The track that plays now: its cover, name, artist and progress. It follows the player itself; a tap opens the track in
/// Spotify. The background is the profile's.
public final class ZXCSpotifyCardView: UIView {
    public struct Colors: Equatable {
        var title: UIColor
        var text: UIColor
        var accent: UIColor

        public init(title: UIColor, text: UIColor, accent: UIColor) {
            self.title = title
            self.text = text
            self.accent = accent
        }
    }

    public static let height: CGFloat = 100.0
    private static let inset: CGFloat = 12.0
    private static let coverSize: CGFloat = 76.0

    private let coverView = UIImageView()
    private let headerLabel = UILabel()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let positionLabel = UILabel()
    private let durationLabel = UILabel()
    private let barView = UIView()
    private let progressView = UIView()

    private let openUrl: (String) -> Void
    private var track: NowPlaying?
    private var disposable: Disposable?
    private var timer: SwiftSignalKit.Timer?

    public init(openUrl: @escaping (String) -> Void) {
        self.openUrl = openUrl
        super.init(frame: CGRect())

        self.coverView.contentMode = .scaleAspectFill
        self.coverView.clipsToBounds = true
        self.coverView.layer.cornerRadius = 4.0
        self.headerLabel.font = UIFont.systemFont(ofSize: 13.0, weight: .semibold)
        self.titleLabel.font = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
        self.artistLabel.font = UIFont.systemFont(ofSize: 14.0)
        self.positionLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 12.0, weight: .regular)
        self.durationLabel.font = self.positionLabel.font
        self.durationLabel.textAlignment = .right
        self.barView.layer.cornerRadius = 2.0
        self.barView.clipsToBounds = true
        self.barView.addSubview(self.progressView)
        for view in [self.coverView, self.headerLabel, self.titleLabel, self.artistLabel, self.positionLabel, self.durationLabel, self.barView] {
            self.addSubview(view)
        }
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button

        self.disposable = (ZXCSpotify.shared.signal
        |> deliverOnMainQueue).startStrict(next: { [weak self] state in
            // The last track stays while the card leaves.
            if let track = state.track {
                self?.show(track)
            }
        })
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.disposable?.dispose()
        self.timer?.invalidate()
    }

    public func update(colors: Colors, language: String) {
        self.headerLabel.text = i18n("ZXC.Spotify.Listening", language)
        self.headerLabel.textColor = colors.accent
        self.titleLabel.textColor = colors.title
        for label in [self.artistLabel, self.positionLabel, self.durationLabel] {
            label.textColor = colors.text
        }
        self.coverView.backgroundColor = colors.text.withAlphaComponent(0.15)
        self.barView.backgroundColor = colors.text.withAlphaComponent(0.25)
        self.progressView.backgroundColor = colors.accent
        self.updateAccessibility()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()

        let inset = ZXCSpotifyCardView.inset
        let coverSize = ZXCSpotifyCardView.coverSize
        self.coverView.frame = CGRect(x: inset, y: inset, width: coverSize, height: coverSize)
        let left = inset + coverSize + 12.0
        let width = max(0.0, self.bounds.width - left - 16.0)
        self.headerLabel.frame = CGRect(x: left, y: 11.0, width: width, height: 17.0)
        self.titleLabel.frame = CGRect(x: left, y: 29.0, width: width, height: 20.0)
        self.artistLabel.frame = CGRect(x: left, y: 50.0, width: width, height: 18.0)
        // A track of an hour still fits.
        let timeWidth: CGFloat = 36.0
        self.positionLabel.frame = CGRect(x: left, y: 73.0, width: timeWidth, height: 15.0)
        self.durationLabel.frame = CGRect(x: left + width - timeWidth, y: 73.0, width: timeWidth, height: 15.0)
        self.barView.frame = CGRect(x: left + timeWidth + 2.0, y: 79.0, width: max(0.0, width - (timeWidth + 2.0) * 2.0), height: 4.0)
        self.updateProgress()
    }

    override public func didMoveToWindow() {
        super.didMoveToWindow()

        self.timer?.invalidate()
        self.timer = nil
        if self.window != nil {
            let timer = SwiftSignalKit.Timer(timeout: 1.0, repeat: true, completion: { [weak self] in
                self?.updateProgress()
            }, queue: .mainQueue())
            self.timer = timer
            timer.start()
            self.updateProgress()
        }
    }

    private func show(_ track: NowPlaying) {
        let previous = self.track
        self.track = track
        self.titleLabel.text = track.title
        self.artistLabel.text = track.artist
        self.durationLabel.text = NowPlaying.clock(track.duration)
        if previous == nil || previous?.coverUrl != track.coverUrl {
            self.coverView.image = nil
            if let url = track.coverUrl {
                ZXCSpotify.shared.loadCover(url, completion: { [weak self] image in
                    if let self, self.track?.coverUrl == url {
                        self.coverView.image = image
                    }
                })
            }
        }
        self.updateProgress()
        self.updateAccessibility()
    }

    private func updateProgress() {
        guard let track = self.track else {
            return
        }
        let position = track.position(at: ProcessInfo.processInfo.systemUptime)
        self.positionLabel.text = NowPlaying.clock(position)
        let fraction = track.duration > 0.0 ? CGFloat(position / track.duration) : 0.0
        self.progressView.frame = CGRect(x: 0.0, y: 0.0, width: self.barView.bounds.width * fraction, height: self.barView.bounds.height)
    }

    private func updateAccessibility() {
        self.accessibilityLabel = self.headerLabel.text
        self.accessibilityValue = [self.titleLabel.text, self.artistLabel.text].compactMap { $0 }.joined(separator: ", ")
    }

    @objc private func tapped() {
        if let url = self.track?.pageUrl {
            self.openUrl(url.absoluteString)
        }
    }

    override public func accessibilityActivate() -> Bool {
        self.tapped()
        return true
    }
}
