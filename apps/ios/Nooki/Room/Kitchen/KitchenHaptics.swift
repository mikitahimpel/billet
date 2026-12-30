import CoreHaptics
import Design
import UIKit

/// The kitchen's feel in the hand: one named pattern per physical moment (a blade through food, a landing, a click of
/// a dial, a motor under the finger), played with Core Haptics where the phone has it and as an impact where it does
/// not. Everything follows the Settings switch.
@MainActor
final class KitchenHaptics {
    private let haptics: Haptics
    private var engine: CHHapticEngine?
    /// The one continuous pattern playing (sizzle, motor), and the intensity it was started at.
    private var hum: CHHapticAdvancedPatternPlayer?
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let heavy = UIImpactFeedbackGenerator(style: .medium)

    init(haptics: Haptics) {
        self.haptics = haptics
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in
            Task { @MainActor in try? self?.engine?.start() }
        }
        try? engine?.start()
    }

    /// The blade going through: a sharp bite and the short drag of the cut.
    func cut(clean: Bool) {
        play([transient(at: 0, intensity: clean ? 1 : 0.7, sharpness: 0.9),
              continuous(at: 0.01, duration: 0.06, intensity: 0.45, sharpness: 0.5)],
             fallback: { self.rigid.impactOccurred(intensity: clean ? 1 : 0.7) })
    }

    /// Something coming down on a board, a plate or a pan: soft, heavier for bigger things.
    func land(_ weight: Float = 0.6) {
        play([transient(at: 0, intensity: weight, sharpness: 0.25)]) {
            self.soft.impactOccurred(intensity: CGFloat(weight))
        }
    }

    /// A small light click: a lump breaking in the whisk, a sprinkle shaken out.
    func tick(_ intensity: Float = 0.5) {
        play([transient(at: 0, intensity: intensity, sharpness: 0.7)]) {
            self.light.impactOccurred(intensity: CGFloat(intensity))
        }
    }

    /// A dial's notch or a door's catch: crisp and short.
    func detent() {
        play([transient(at: 0, intensity: 0.8, sharpness: 1)], fallback: { self.rigid.impactOccurred(intensity: 0.8) })
    }

    /// Something went wrong in a funny way: a thunk on the board, a lid lifting, a burn.
    func thump() {
        play([transient(at: 0, intensity: 1, sharpness: 0.1), transient(at: 0.08, intensity: 0.5, sharpness: 0.1)],
             fallback: { self.heavy.impactOccurred() })
    }

    /// A continuous rumble under the finger (the pan's sizzle, the blender's motor, the pot's boil), 0 off ... 1 full.
    /// Updated every frame; it starts and stops itself.
    func hum(_ level: Float, sharpness: Float = 0.3) {
        guard haptics.isEnabled, let engine else { return }
        if level <= 0.02 {
            try? hum?.stop(atTime: CHHapticTimeImmediate)
            hum = nil
            return
        }
        if hum == nil {
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: 0, duration: 30)
            guard let pattern = try? CHHapticPattern(events: [event], parameters: []),
                  let player = try? engine.makeAdvancedPlayer(with: pattern) else { return }
            player.loopEnabled = true
            try? player.start(atTime: CHHapticTimeImmediate)
            hum = player
        }
        let control = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: min(max(level, 0), 1),
                                               relativeTime: 0)
        try? hum?.sendParameters([control], atTime: CHHapticTimeImmediate)
    }

    func stop() {
        try? hum?.stop(atTime: CHHapticTimeImmediate)
        hum = nil
    }

    // MARK: Patterns

    private func transient(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private func continuous(at time: TimeInterval, duration: TimeInterval, intensity: Float,
                            sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time, duration: duration)
    }

    private func play(_ events: [CHHapticEvent], fallback: () -> Void) {
        guard haptics.isEnabled else { return }
        guard let engine, let pattern = try? CHHapticPattern(events: events, parameters: []),
              let player = try? engine.makePlayer(with: pattern) else {
            fallback()
            return
        }
        try? player.start(atTime: CHHapticTimeImmediate)
    }
}
