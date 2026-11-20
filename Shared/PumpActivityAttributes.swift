import ActivityKit
import Foundation

/// Data shown in the Live Activity (Lock Screen and Dynamic Island).
///
/// A suspended app can't update its Live Activity, so the card carries the whole
/// plan plus the time each step starts, and switches steps on its own (see
/// `EachStep` in the widget). The app only sends a new schedule when she starts,
/// pauses, resumes, skips or adds a minute, and it is on screen for all of those.
struct PumpActivityAttributes: ActivityAttributes {
    var title: String  // "20 minute session"
    /// Which session this card belongs to (its start time), so a card left over
    /// from an earlier session is replaced instead of reused.
    var sessionID: String = ""
    /// Every step's settings, in order.
    var plan: [PlanStep] = []

    struct ContentState: Codable, Hashable {
        // The step the app last saw. Used while paused, and for VoiceOver.
        var mode: PumpMode
        var cycle: Int
        var vacuum: String          // "5–8"
        var stepNumber: Int         // 1-based
        var stepCount: Int
        var stepSeconds: TimeInterval = 0

        // Running: the system counts down to these dates.
        var stepStart: Date?
        var stepEnd: Date?
        var sessionEnd: Date?
        /// Running: when each step starts, so the card moves to the next step on time.
        var stepStarts: [Date]?
        /// Every step's length (with any added minutes), for the step bar's segment widths.
        var stepDurations: [TimeInterval]?

        // Paused: fixed values to show instead.
        var pausedStepRemaining: TimeInterval?
        var pausedSessionRemaining: TimeInterval?

        /// "Expression · Cycle 54 · L5–8", the step after the current one.
        var next: String?

        var isPaused: Bool { pausedStepRemaining != nil }
    }
}

/// One step's settings, without the tip text (Live Activity data must stay small).
struct PlanStep: Codable, Hashable {
    var mode: PumpMode
    var cycle: Int
    var vacuum: String

    init(_ step: Step) {
        mode = step.mode
        cycle = step.cycle
        vacuum = step.vacuum
    }

    /// "Cycle 54 · Vacuum L5–8", or "Pump off" during a rest.
    var settings: String { mode == .rest ? "Pump off" : "Cycle \(cycle) · Vacuum L\(vacuum)" }

    /// "Expression · Cycle 54 · L5–8", matching `Step.summary`.
    var summary: String { "\(mode.name) · " + (mode == .rest ? "Pump off" : "Cycle \(cycle) · L\(vacuum)") }
}

/// "12:05" from seconds.
func clockString(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded(.up)))
    return String(format: "%d:%02d", s / 60, s % 60)
}
