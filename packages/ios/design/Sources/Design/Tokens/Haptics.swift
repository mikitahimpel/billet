import Foundation
import SwiftUI

#if canImport(UIKit)
  import UIKit
#endif

/// Only this phone's, never shared with the widgets.
public enum AppSettings {
  public static let hapticsKey = "haptics"
}

/// One name per moment, so screens never pick a raw feedback style.
public enum Haptic: Sendable, CaseIterable {
  /// A choice moved: a tab, a chip, a cell, a card picked up or dropped, a row changed.
  case selection
  /// Something was committed: a primary button, a guess, a digit placed, a move sent.
  case confirm
  /// It worked out: solved, matched, revealed, sent.
  case success
  /// Not that: a wrong guess, a refused move, a failed send.
  case wrong
  /// Something was thrown away: a new board over the old one, a reset, a delete.
  case destructive

  var feedback: SensoryFeedback {
    switch self {
    case .selection: .selection
    case .confirm: .impact(weight: .light)
    case .success: .success
    // A game's miss is gentle; `.error` buzzes three times.
    case .wrong: .warning
    case .destructive: .impact(weight: .heavy)
    }
  }
}

/// Plays a `Haptic` when the Settings switch allows it. The app injects the switch into the
/// environment once; views read it with `@Environment(\.haptics)`, stores take it in `init`.
public struct Haptics: Sendable {
  private let enabled: @Sendable () -> Bool

  /// - Parameter enabled: Read at every play, so a change in Settings applies at once.
  public init(enabled: @escaping @Sendable () -> Bool) { self.enabled = enabled }

  public static let on = Haptics { true }
  public static let off = Haptics { false }

  public var isEnabled: Bool { enabled() }

  /// For a moment that is not a change of state a view can watch (a timer, a scene event).
  @MainActor public func play(_ haptic: Haptic) {
    guard isEnabled else { return }
    #if canImport(UIKit) && !os(watchOS)
      switch haptic {
      case .selection: UISelectionFeedbackGenerator().selectionChanged()
      case .confirm: UIImpactFeedbackGenerator(style: .light).impactOccurred()
      case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
      case .wrong: UINotificationFeedbackGenerator().notificationOccurred(.warning)
      case .destructive: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
      }
    #endif
  }
}

extension EnvironmentValues {
  @Entry public var haptics = Haptics.on
}

extension View {
  /// Plays `haptic` each time `trigger` changes.
  public func haptic(_ haptic: Haptic, trigger: some Equatable) -> some View {
    modifier(HapticOnChange(trigger: trigger) { _, _ in haptic })
  }

  /// Plays what `pick` returns for each change of `trigger`; nil plays nothing.
  public func haptic<Trigger: Equatable>(
    trigger: Trigger, _ pick: @escaping (_ old: Trigger, _ new: Trigger) -> Haptic?
  ) -> some View {
    modifier(HapticOnChange(trigger: trigger, pick: pick))
  }
}

private struct HapticOnChange<Trigger: Equatable>: ViewModifier {
  let trigger: Trigger
  let pick: (Trigger, Trigger) -> Haptic?
  @Environment(\.haptics) private var haptics

  func body(content: Content) -> some View {
    content.sensoryFeedback(trigger: trigger) { old, new in
      guard haptics.isEnabled else { return nil }
      return pick(old, new)?.feedback
    }
  }
}
