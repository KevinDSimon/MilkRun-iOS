import ActivityKit
import Foundation

/// Data shown in the Live Activity (Lock Screen and Dynamic Island).
///
/// A suspended app can't update its Live Activity, so the state carries
/// end dates and the system counts down on its own. When the current step's
/// time runs out, the activity goes "stale" and shows the next step instead.
struct PumpActivityAttributes: ActivityAttributes {
    var title: String  // "20 minute session"
    /// Which session this card belongs to (its start time), so a card left over
    /// from an earlier session is replaced instead of reused.
    var sessionID: String = ""
    /// Mode of every step, for the segmented step bar.
    var stepModes: [PumpMode] = []

    struct ContentState: Codable, Hashable {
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

        // Paused: fixed values to show instead.
        var pausedStepRemaining: TimeInterval?
        var pausedSessionRemaining: TimeInterval?

        /// "Expression · Cycle 54 · L5–8", shown once the current step is over.
        var next: String?

        var isPaused: Bool { pausedStepRemaining != nil }

        /// "Cycle 54 · Vacuum L5–8", or "Pump off" during a rest.
        var settings: String { mode == .rest ? "Pump off" : "Cycle \(cycle) · Vacuum L\(vacuum)" }
    }
}

/// "12:05" from seconds.
func clockString(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded(.up)))
    return String(format: "%d:%02d", s / 60, s % 60)
}
