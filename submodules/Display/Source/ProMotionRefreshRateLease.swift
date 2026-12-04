import Foundation
import UIKit

/// Scoped, self-expiring ProMotion 120Hz lease for interactive scrolls and pan gestures.
///
/// Unlike modifying `SharedDisplayLinkDriver` globally (which is shared with dozens of ambient/idle
/// animations), each interactive driver holds its own lease and automatically releases it if:
/// - `end()` is called,
/// - the owner is deallocated (`deinit`),
/// - the host view leaves its window or becomes hidden (e.g. rapid tab switching),
/// - the tracked `UIScrollView` is no longer tracking/dragging/decelerating,
/// - the tracked `UIGestureRecognizer` is no longer `.began`/`.changed`, or
/// - the app resigns active.
///
/// Complete no-op on ≤60Hz displays, 60Hz external displays, iOS < 15, and Low Power Mode.
public final class ProMotionRefreshRateLease {
    public static var isEnabled: Bool = true {
        didSet {
            if oldValue != self.isEnabled {
                for observer in self.enabledObservers {
                    observer(self.isEnabled)
                }
            }
        }
    }

    private static var enabledObservers: [(Bool) -> Void] = []

    public static func addEnabledObserver(_ observer: @escaping (Bool) -> Void) {
        self.enabledObservers.append(observer)
        observer(self.isEnabled)
    }

    private final class Proxy: NSObject {
        weak var owner: ProMotionRefreshRateLease?
        init(owner: ProMotionRefreshRateLease) {
            self.owner = owner
        }
        @objc func tick(_ link: CADisplayLink) {
            self.owner?.validate()
        }
    }

    private var displayLink: CADisplayLink?
    private weak var view: UIView?
    private weak var scrollView: UIScrollView?
    private weak var gesture: UIGestureRecognizer?
    private var deadline: CFTimeInterval?
    private var resignObserver: NSObjectProtocol?

    public init() {}

    public func begin(in view: UIView?, scrollView: UIScrollView? = nil, gesture: UIGestureRecognizer? = nil) {
        self.view = view
        self.scrollView = scrollView
        self.gesture = gesture
        self.deadline = nil
        self.ensureRunning(in: view)
    }

    /// Holds the 120Hz lease for a bounded post-gesture completion animation (e.g. folder snap-back)
    /// and automatically expires at `deadline` (or earlier if the view disappears or app resigns).
    public func hold(in view: UIView?, for duration: TimeInterval) {
        guard duration > 0 else {
            self.end()
            return
        }
        self.view = view
        self.scrollView = nil
        self.gesture = nil
        self.deadline = CACurrentMediaTime() + duration
        self.ensureRunning(in: view)
    }

    private func ensureRunning(in view: UIView?) {
        guard Self.isEnabled,
              self.displayLink == nil,
              let view,
              let window = view.window,
              !view.isHidden,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            return
        }

        if #available(iOS 15.0, iOSApplicationExtension 15.0, *) {
            let maxFps = Float(window.screen.maximumFramesPerSecond)
            guard maxFps > 61.0 else {
                return
            }
            let link = CADisplayLink(target: Proxy(owner: self), selector: #selector(Proxy.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: maxFps, maximum: maxFps, preferred: maxFps)
            link.add(to: .main, forMode: .common)
            self.displayLink = link

            if self.resignObserver == nil {
                self.resignObserver = NotificationCenter.default.addObserver(
                    forName: UIApplication.willResignActiveNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.end()
                }
            }
        }
    }

    public func end() {
        self.displayLink?.invalidate()
        self.displayLink = nil
        if let observer = self.resignObserver {
            NotificationCenter.default.removeObserver(observer)
            self.resignObserver = nil
        }
        self.view = nil
        self.scrollView = nil
        self.gesture = nil
        self.deadline = nil
    }

    private func validate() {
        guard Self.isEnabled, let view = self.view, view.window != nil, !view.isHidden, view.alpha > 0.01 else {
            self.end()
            return
        }
        if let deadline = self.deadline, CACurrentMediaTime() >= deadline {
            self.end()
            return
        }
        if let scrollView = self.scrollView {
            if !scrollView.isTracking && !scrollView.isDragging && !scrollView.isDecelerating {
                self.end()
                return
            }
        }
        if let gesture = self.gesture {
            if gesture.state != .began && gesture.state != .changed {
                self.end()
                return
            }
        }
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            self.end()
            return
        }
    }

    deinit {
        self.displayLink?.invalidate()
        if let observer = self.resignObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}
