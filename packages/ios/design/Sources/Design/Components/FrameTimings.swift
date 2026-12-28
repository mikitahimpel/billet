#if canImport(UIKit)
  import os
  import QuartzCore
  import SwiftUI
  import UIKit

  /// How long a tap takes to show what it opened, for Instruments (subsystem `com.ourio.app`) and
  /// `log stream --level info --predicate 'subsystem == "com.ourio.app"'`. A `BilletSheet` logs
  /// (category `sheets`) when its body first ran after the tap and its first frame after that; the
  /// tab bar's clock asks ``sinceTouchDown(at:)``. Off unless the app was launched with
  /// `-frameTimings YES`, so a phone in use pays nothing.
  @MainActor public enum FrameTimings {
    public static let argument = "frameTimings"

    private static let signposter = OSSignposter(subsystem: "com.ourio.app", category: "sheets")
    private static let logger = Logger(subsystem: "com.ourio.app", category: "sheets")
    private static var installed = false
    /// When the last finger left the screen, in `CACurrentMediaTime()` seconds.
    fileprivate static var lastTouchUp: CFTimeInterval?
    /// When the last finger landed.
    fileprivate static var lastTouchDown: CFTimeInterval?

    /// A touch older than this did not cause what is measured: an event or a timer did.
    private static let touchWindow: CFTimeInterval = 5

    /// Watches the touches of every window the app has now. Call once the first screen is up.
    public static func installIfAsked(in defaults: UserDefaults = .standard) {
      guard !installed, defaults.bool(forKey: argument) else { return }
      installed = true
      let windows = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
      for window in windows {
        window.addGestureRecognizer(TouchClock())
      }
    }

    /// Milliseconds from the last tap to `time` (`CACurrentMediaTime()`), or nil when off or when
    /// no tap came shortly before. A button acts when the finger lifts, so that is the tap.
    public static func sinceTap(at time: CFTimeInterval) -> Int? {
      since(lastTouchUp, at: time)
    }

    /// Milliseconds from the last finger to land to `time`, for a control that acts on landing, as
    /// the tab bar does.
    public static func sinceTouchDown(at time: CFTimeInterval) -> Int? {
      since(lastTouchDown, at: time)
    }

    /// How long the last finger stayed down, once it has lifted.
    public static var lastHold: Int? {
      guard installed, let lastTouchDown, let lastTouchUp, lastTouchUp >= lastTouchDown else {
        return nil
      }
      return milliseconds(lastTouchUp - lastTouchDown)
    }

    private static func since(_ touch: CFTimeInterval?, at time: CFTimeInterval) -> Int? {
      guard installed, let touch, time >= touch, time - touch < touchWindow else { return nil }
      return milliseconds(time - touch)
    }

    /// A sheet appeared whose body first ran at `body` (`CACurrentMediaTime()`). Its first frame
    /// is the one the display link fires for next.
    static func sheetAppeared(_ title: String, body: CFTimeInterval) {
      guard installed else { return }
      let times = SheetTimes(
        tapToBody: sinceTap(at: body), body: body, appeared: CACurrentMediaTime())
      FirstFrame(title: title, times: times).start()
    }

    /// Logs how long the finger stayed down, to tell a control that acts on landing from one that
    /// waits for the lift.
    fileprivate static func lifted() {
      guard let lastHold else { return }
      logger.info("touch held \(lastHold, privacy: .public) ms")
    }

    fileprivate static func report(_ title: String, times: SheetTimes, frame: CFTimeInterval) {
      signposter.emitEvent("sheet first frame", "\(title)")
      let tapped = times.tapToBody.map { "body \($0) ms after the tap, " } ?? ""
      let appeared = milliseconds(times.appeared - times.body)
      let shown = milliseconds(frame - times.body)
      logger.info(
        """
        sheet \(title, privacy: .public): \(tapped, privacy: .public)\
        appeared \(appeared, privacy: .public) ms and first frame \(shown, privacy: .public) ms \
        after its body
        """)
    }

    private static func milliseconds(_ seconds: CFTimeInterval) -> Int {
      Int((seconds * 1000).rounded())
    }
  }

  /// One sheet's moments, in `CACurrentMediaTime()` seconds.
  private struct SheetTimes {
    let tapToBody: Int?
    let body: CFTimeInterval
    let appeared: CFTimeInterval
  }

  /// Waits for the display link's next frame, then reports; it lives as long as its link.
  private final class FirstFrame {
    let title: String
    let times: SheetTimes

    init(title: String, times: SheetTimes) {
      self.title = title
      self.times = times
    }

    @MainActor func start() {
      CADisplayLink(target: self, selector: #selector(tick)).add(to: .main, forMode: .common)
    }

    @MainActor @objc private func tick(_ link: CADisplayLink) {
      link.invalidate()
      // A main thread held up past a frame calls the link late, with the target of the frame it
      // missed.
      let frame = max(link.targetTimestamp, CACurrentMediaTime())
      FrameTimings.report(title, times: times, frame: frame)
    }
  }

  /// Notes when a touch ends and never recognizes, so every control still gets its touches.
  private final class TouchClock: UIGestureRecognizer {
    init() {
      super.init(target: nil, action: nil)
      cancelsTouchesInView = false
      delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
      FrameTimings.lastTouchDown = CACurrentMediaTime()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
      FrameTimings.lastTouchUp = CACurrentMediaTime()
      FrameTimings.lifted()
      state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
      state = .failed
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    // Kept out of the way of every other recognizer, so it still sees the touch end.
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
      false
    }
  }
#endif
