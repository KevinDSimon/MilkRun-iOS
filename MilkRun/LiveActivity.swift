import ActivityKit
import Foundation

/// Starts, updates and ends the session's Live Activity to match the engine.
@MainActor
enum LiveActivity {
    private static func sessionID(_ run: RunState) -> String {
        run.startedAt.map { String(Int($0.timeIntervalSince1970)) } ?? ""
    }

    static func sync(run: RunState?) {
        guard let run, run.phase == .running || run.phase == .paused else {
            end()
            return
        }
        let state = makeState(run)
        // No stale date: re-rendering at the end of a step crashed the system renderer.
        let content = ActivityContent(state: state, staleDate: nil)

        let id = sessionID(run)
        var current: Activity<PumpActivityAttributes>?
        for activity in Activity<PumpActivityAttributes>.activities {
            if current == nil, activity.attributes.sessionID == id, activity.activityState == .active {
                current = activity
            } else {
                // Left over from an earlier session: its title and step bar are wrong.
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
            }
        }

        if let activity = current {
            Task { await activity.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            let attributes = PumpActivityAttributes(
                title: run.title, sessionID: id, stepModes: run.steps.map(\.mode))
            _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    static func end() {
        for activity in Activity<PumpActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private static func makeState(_ run: RunState) -> PumpActivityAttributes.ContentState {
        let now = Date()
        let i = run.stepIndex(at: now)
        let step = run.steps[i]
        let position = run.position(at: now)
        let next = i + 1 < run.steps.count ? run.steps[i + 1].summary : "Session done"

        var state = PumpActivityAttributes.ContentState(
            mode: step.mode, cycle: step.cycle, vacuum: step.vacuum,
            stepNumber: i + 1, stepCount: run.steps.count, stepSeconds: step.seconds, next: next)

        if run.phase == .running {
            state.stepStart = run.date(atPosition: run.stepEnd(i) - step.seconds)
            state.stepEnd = run.date(atPosition: run.stepEnd(i))
            state.sessionEnd = run.date(atPosition: run.total)
        } else {
            state.pausedStepRemaining = run.stepEnd(i) - position
            state.pausedSessionRemaining = run.total - position
        }
        return state
    }
}
