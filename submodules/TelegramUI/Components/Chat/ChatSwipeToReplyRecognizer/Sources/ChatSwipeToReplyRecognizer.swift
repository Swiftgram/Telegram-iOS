import Foundation
import UIKit

public class ChatSwipeToReplyRecognizer: UIPanGestureRecognizer {
    public static var isProMotionFixEnabled = true // MARK: Swiftgram

    private final class RefreshProxy: NSObject {
        weak var recognizer: ChatSwipeToReplyRecognizer?
        init(recognizer: ChatSwipeToReplyRecognizer) {
            self.recognizer = recognizer
        }
        @objc func tick(_ link: CADisplayLink) {
            self.recognizer?.validateRefreshLink()
        }
    }

    public var validatedGesture = false
    public var firstLocation: CGPoint = CGPoint()
    public var allowBothDirections: Bool = true
    
    public var shouldBegin: (() -> Bool)?
    private var refreshDisplayLink: CADisplayLink?
    private var holdDeadline: CFTimeInterval?
    
    override public init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        
        self.maximumNumberOfTouches = 1
    }

    deinit {
        self.refreshDisplayLink?.invalidate()
    }
    
    override public func reset() {
        super.reset()
        
        self.validatedGesture = false
        if self.holdDeadline == nil {
            self.stopRefreshLink()
        }
    }
    
    override public func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        
        if let shouldBegin = self.shouldBegin, !shouldBegin() {
            self.state = .failed
        } else {
            let touch = touches.first!
            self.firstLocation = touch.location(in: self.view)
        }
    }
    
    override public func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        let location = touches.first!.location(in: self.view)
        let translation = CGPoint(x: location.x - firstLocation.x, y: location.y - firstLocation.y)
        
        let absTranslationX: CGFloat = abs(translation.x)
        let absTranslationY: CGFloat = abs(translation.y)
        
        if !self.validatedGesture {
            if !self.allowBothDirections && translation.x > 0.0 {
                self.state = .failed
            } else if absTranslationY > 2.0 && absTranslationY > absTranslationX * 2.0 {
                self.state = .failed
            } else if absTranslationX > 2.0 && absTranslationY * 2.0 < absTranslationX {
                self.validatedGesture = true
                self.startRefreshLink()
            }
        }
        
        if self.validatedGesture {
            super.touchesMoved(touches, with: event)
        }
    }

    override public func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        let wasValidated = self.validatedGesture
        super.touchesEnded(touches, with: event)
        if wasValidated {
            self.holdDeadline = CACurrentMediaTime() + 0.35
        } else {
            self.stopRefreshLink()
        }
    }

    override public func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        let wasValidated = self.validatedGesture
        super.touchesCancelled(touches, with: event)
        if wasValidated {
            self.holdDeadline = CACurrentMediaTime() + 0.35
        } else {
            self.stopRefreshLink()
        }
    }

    private func startRefreshLink() {
        self.holdDeadline = nil
        guard Self.isProMotionFixEnabled,
              self.refreshDisplayLink == nil,
              let window = self.view?.window,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            return
        }
        if #available(iOS 15.0, iOSApplicationExtension 15.0, *) {
            let maxFps = Float(window.screen.maximumFramesPerSecond)
            guard maxFps > 61.0 else { return }
            let link = CADisplayLink(target: RefreshProxy(recognizer: self), selector: #selector(RefreshProxy.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: maxFps, maximum: maxFps, preferred: maxFps)
            link.add(to: .main, forMode: .common)
            self.refreshDisplayLink = link
        }
    }

    private func stopRefreshLink() {
        self.refreshDisplayLink?.invalidate()
        self.refreshDisplayLink = nil
        self.holdDeadline = nil
    }

    private func validateRefreshLink() {
        guard Self.isProMotionFixEnabled,
              let view = self.view,
              view.window != nil,
              !view.isHidden,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            self.stopRefreshLink()
            return
        }
        if let deadline = self.holdDeadline {
            if CACurrentMediaTime() >= deadline {
                self.stopRefreshLink()
            }
            return
        }
        if !self.validatedGesture || self.state == .ended || self.state == .cancelled || self.state == .failed {
            self.stopRefreshLink()
        }
    }
}
