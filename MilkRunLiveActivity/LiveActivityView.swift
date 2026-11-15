import ActivityKit
import SwiftUI
import WidgetKit

@main
struct MilkRunWidgets: WidgetBundle {
    var body: some Widget {
        PumpLiveActivity()
        LastPumpedWidget()
    }
}

struct PumpLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PumpActivityAttributes.self) { context in
            LockScreenView(state: context.state, modes: context.attributes.stepModes)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            // Layout never changes with time or staleness: swapping views at the
            // end of a step crashed the system's Live Activity renderer.
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(state.mode.name, systemImage: state.mode.symbol)
                        .font(.headline)
                        .foregroundStyle(state.mode.color)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StepCountdown(state: state)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(state.mode.color)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(state.settings)
                            .font(.subheadline.weight(.semibold))
                        SessionLine(state: state)
                            .font(.subheadline)
                        StepBar(state: state, modes: context.attributes.stepModes)
                        NextLine(state: state)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: state.mode.symbol)
                    Text(state.mode == .rest ? "Off" : "L\(state.vacuum)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(state.mode.color)
                .accessibilityLabel(state.mode == .rest ? "Rest, pump off" : "\(state.mode.name), vacuum L\(state.vacuum)")
            } compactTrailing: {
                StepCountdown(state: state)
                    .foregroundStyle(state.mode.color)
                    .frame(width: 44)
            } minimal: {
                Image(systemName: state.mode.symbol)
                    .foregroundStyle(state.mode.color)
            }
            .keylineTint(state.mode.color)
        }
    }
}

/// Lock Screen banner.
private struct LockScreenView: View {
    let state: PumpActivityAttributes.ContentState
    let modes: [PumpMode]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(state.mode.name, systemImage: state.mode.symbol)
                        .font(.headline)
                        .foregroundStyle(state.mode.color)
                    Text(state.settings)
                        .font(.subheadline)
                }
                .layoutPriority(1)
                // Timer text fills whatever width it's offered, so it takes the leftover space.
                StepCountdown(state: state)
                    .font(.system(size: 40, weight: .medium, design: .rounded))
                    .foregroundStyle(state.mode.color)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            SessionLine(state: state)
                .font(.body)
            StepBar(state: state, modes: modes)
            NextLine(state: state)
        }
        .padding()
    }
}

/// One equal-width segment per step, coloured by mode: done steps solid,
/// the current step filling up as it runs, upcoming steps faded.
private struct StepBar: View {
    let state: PumpActivityAttributes.ContentState
    let modes: [PumpMode]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(modes.enumerated()), id: \.offset) { index, mode in
                segment(index: index + 1, mode: mode)
                    .frame(maxWidth: .infinity)
            }
        }
        // 4pt matches the system progress bar used for the current step.
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel("Step \(state.stepNumber) of \(state.stepCount)")
    }

    @ViewBuilder
    private func segment(index: Int, mode: PumpMode) -> some View {
        if index < state.stepNumber {
            Capsule().fill(mode.color)
        } else if index > state.stepNumber {
            Capsule().fill(mode.color.opacity(0.3))
        } else if let start = state.stepStart, let end = state.stepEnd, start < end {
            ProgressView(timerInterval: start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.linear)
                .tint(mode.color)
        } else {
            // Paused: show how far the step got.
            let done = state.stepSeconds > 0 ? 1 - (state.pausedStepRemaining ?? 0) / state.stepSeconds : 0
            ProgressView(value: min(1, max(0, done)))
                .progressViewStyle(.linear)
                .tint(mode.color)
        }
    }
}

/// "Next: Letdown · Cycle 70 · L4–5" in small grey text under the bar.
private struct NextLine: View {
    let state: PumpActivityAttributes.ContentState

    var body: some View {
        if let next = state.next {
            Text("Next: \(next)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

/// Time left in the current step. Counts down on its own and stops at 0:00.
private struct StepCountdown: View {
    let state: PumpActivityAttributes.ContentState

    var body: some View {
        Group {
            if let paused = state.pausedStepRemaining {
                Text(clockString(paused))
            } else if let start = state.stepStart, let end = state.stepEnd, start < end {
                Text(timerInterval: start...end, countsDown: true)
            } else {
                Text("0:00")
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
    }
}

/// "Step 3 of 6 · 12:30 left" (or "Paused").
private struct SessionLine: View {
    let state: PumpActivityAttributes.ContentState

    var body: some View {
        // One Text with the timer inside it. A separate timer Text sized with
        // .fixedSize() made the card wider than the screen.
        Group {
            if let paused = state.pausedSessionRemaining {
                Text("Step \(state.stepNumber) of \(state.stepCount) · Paused, \(clockString(paused)) left")
            } else if let start = state.stepStart, let end = state.sessionEnd, start < end {
                Text("Step \(state.stepNumber) of \(state.stepCount) · \(Text(timerInterval: start...end, countsDown: true)) left in session")
            } else {
                Text("Step \(state.stepNumber) of \(state.stepCount)")
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}
