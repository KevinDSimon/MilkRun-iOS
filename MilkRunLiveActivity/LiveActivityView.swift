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

typealias PumpState = PumpActivityAttributes.ContentState

struct PumpLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PumpActivityAttributes.self) { context in
            LockScreenView(state: context.state, plan: context.attributes.plan)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            // Layout never changes with time or staleness: swapping views at the
            // end of a step crashed the system's Live Activity renderer. Steps
            // switch with `EachStep` instead, which only uses live system timers.
            let state = context.state
            let plan = context.attributes.plan
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    EachStep(state: state, plan: plan) { i, step in
                        Label(step.mode.name, systemImage: step.mode.symbol)
                            .font(.headline)
                            .foregroundStyle(step.mode.color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    EachStep(state: state, plan: plan, alignment: .trailing) { i, step in
                        StepCountdown(state: state, index: i)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(step.mode.color)
                            // Timer text fills whatever width it's offered; keep the masked area small.
                            .frame(width: 80, alignment: .trailing)
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        // One piece per step (one mask each); the session timer is shared.
                        EachStep(state: state, plan: plan) { i, step in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(step.settings)
                                    .font(.subheadline.weight(.semibold))
                                StepNumber(index: i, count: plan.count)
                                    .font(.subheadline)
                                    .alignmentGuide(.stepNumberRow) { $0[VerticalAlignment.center] }
                                NextLine(plan: plan, index: i)
                            }
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .overlay(alignment: Alignment(horizontal: .trailing, vertical: .stepNumberRow)) {
                            SessionRemaining(state: state)
                                .font(.subheadline)
                                .alignmentGuide(.stepNumberRow) { $0[VerticalAlignment.center] }
                        }
                        StepBar(state: state, plan: plan)
                            // Clear of the island's curved bottom corners.
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                EachStep(state: state, plan: plan) { i, step in
                    HStack(spacing: 4) {
                        Image(systemName: step.mode.symbol)
                        // Cycle, not vacuum: the cycle is what changes between letdown and expression.
                        Text(step.mode == .rest ? "Off" : "C\(step.cycle)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(step.mode.color)
                    .accessibilityLabel(step.mode == .rest ? "Rest, pump off" : "\(step.mode.name), cycle \(step.cycle)")
                }
            } compactTrailing: {
                EachStep(state: state, plan: plan, alignment: .trailing) { i, step in
                    StepCountdown(state: state, index: i)
                        .foregroundStyle(step.mode.color)
                }
                .frame(width: 44, alignment: .trailing)
            } minimal: {
                EachStep(state: state, plan: plan) { _, step in
                    Image(systemName: step.mode.symbol)
                        .foregroundStyle(step.mode.color)
                }
            }
            .keylineTint(state.mode.color)
        }
    }
}

/// Lock Screen banner.
private struct LockScreenView: View {
    let state: PumpState
    let plan: [PlanStep]

    var body: some View {
        // Everything above the bar that changes with the step is one piece, so it
        // needs one mask per step (each mask adds to the card's size). The session
        // timer is the same for every step, so it is drawn once, on top.
        VStack(alignment: .leading, spacing: 10) {
            EachStep(state: state, plan: plan) { i, step in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(step.mode.name, systemImage: step.mode.symbol)
                                .font(.headline)
                                .foregroundStyle(step.mode.color)
                            Text(step.settings)
                                .font(.subheadline)
                        }
                        .lineLimit(1)
                        .fixedSize()
                        Spacer(minLength: 8)
                        StepCountdown(state: state, index: i)
                            .font(.system(size: 40, weight: .medium, design: .rounded))
                            .foregroundStyle(step.mode.color)
                            // Timer text fills whatever width it's offered; keep it to "00:00".
                            .frame(width: 120, alignment: .trailing)
                    }
                    StepNumber(index: i, count: plan.count)
                        .font(.body)
                        .alignmentGuide(.stepNumberRow) { $0[VerticalAlignment.center] }
                    NextLine(plan: plan, index: i)
                }
            }
            .overlay(alignment: Alignment(horizontal: .trailing, vertical: .stepNumberRow)) {
                SessionRemaining(state: state)
                    .font(.body)
                    .alignmentGuide(.stepNumberRow) { $0[VerticalAlignment.center] }
            }
            StepBar(state: state, plan: plan)
        }
        .padding()
    }
}

// MARK: - Switching steps without the app

/// Draws `content` once per step, stacked, and shows only the step that is
/// running right now. Each copy is masked by system progress bars that flip
/// from empty to full at its start and end times, so the card moves to the
/// next step on its own while the app is asleep. Paused: just the current step.
///
/// iOS rejects a card over about 2 MB, and every mask and timer adds to it. So
/// steps already done are left out, each region of the card is one piece per step
/// (one mask), and anything shared by all steps is drawn once, outside the pieces.
/// A 10-step power pump from its first step is about 1.5 MB in the simulator.

private struct EachStep<Content: View>: View {
    let state: PumpState
    let plan: [PlanStep]
    var alignment: Alignment = .leading
    @ViewBuilder let content: (Int, PlanStep) -> Content

    var body: some View {
        let current = min(max(0, state.stepNumber - 1), max(0, plan.count - 1))
        if let starts = state.stepStarts, starts.count == plan.count, !plan.isEmpty {
            let last = plan.count - 1
            ZStack(alignment: alignment) {
                ForEach(current...last, id: \.self) { i in
                    content(i, plan[i])
                        .modifier(TimeWindow(from: i == current ? nil : starts[i],
                                             until: i < last ? starts[i + 1] : nil))
                        // VoiceOver reads the step the app last saw, not all of them.
                        .accessibilityHidden(i != current)
                }
            }
        } else if plan.indices.contains(current) {
            content(current, plan[current])
        }
    }
}

/// Visible from `from` until `until` (either can be open-ended), using a single
/// mask. Inside it, two system progress bars act as switches: each runs over half
/// a second, so it is empty before its time and full after. A white bar turns the
/// mask on at `from`; a black bar on top turns it off again at `until`. The empty
/// bars' tracks are faintly grey, not clear, so a contrast filter pushes
/// everything to pure black or white before brightness becomes the mask.
///
/// Every mask adds to the card's size, and iOS rejects a card over about 2 MB,
/// so this is one mask per piece per step, not one per switch.
private struct TimeWindow: ViewModifier {
    let from: Date?
    let until: Date?

    func body(content: Content) -> some View {
        if from == nil && until == nil {
            content
        } else {
            content.mask {
                ZStack {
                    if let from {
                        Color.black
                        switchBar(at: from, color: .white)
                    } else {
                        Color.white
                    }
                    if let until {
                        switchBar(at: until, color: .black)
                    }
                }
                .compositingGroup()
                .contrast(6)
                .luminanceToAlpha()
            }
        }
    }

    /// Empty before `date`, solid `color` after, stretched to cover the view.
    private func switchBar(at date: Date, color: Color) -> some View {
        ProgressView(timerInterval: date...date.addingTimeInterval(0.5), countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(color)
        // The bar is 4pt tall; stretch it to cover the whole view, ends included.
        .scaleEffect(x: 1.3, y: 120)
    }
}

/// Black where hidden, white where shown, for use as a mask: the step bar's fill.
private func progressMask(_ range: ClosedRange<Date>, countsDown: Bool, stretchX: CGFloat) -> some View {
    ZStack {
        Color.black
        ProgressView(timerInterval: range, countsDown: countsDown) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear)
            .tint(.white)
            // The bar is 4pt tall; stretch it to cover the whole view.
            .scaleEffect(x: stretchX, y: 120)
    }
    .compositingGroup()
    // The grey track becomes black (hidden), the white fill stays white (shown).
    .contrast(6)
    .luminanceToAlpha()
}

// MARK: - Pieces

/// One segment per step, as wide as the step is long (like the session tiles in
/// the app), coloured by mode. Done steps solid, upcoming faded. While running, a
/// single system progress bar over the whole session reveals the solid colours
/// left to right; because widths follow the timing, its edge moves through each
/// segment exactly while that step runs. One mask for the whole bar keeps the
/// card small.
private struct StepBar: View {
    let state: PumpState
    let plan: [PlanStep]

    var body: some View {
        ZStack {
            strip(faded: true)
            strip(faded: false)
                .mask { fill }
        }
        // 4pt matches the system progress bar.
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel("Step \(state.stepNumber) of \(state.stepCount)")
    }

    /// Step lengths, falling back to equal widths if they are missing.
    private var durations: [TimeInterval] {
        if let d = state.stepDurations, d.count == plan.count, d.allSatisfy({ $0 > 0 }) { return d }
        return Array(repeating: 1, count: plan.count)
    }

    /// The segments, each placed at its share of the session with a 3pt gap.
    private func strip(faded: Bool) -> some View {
        GeometryReader { geo in
            let d = durations
            let total = max(1, d.reduce(0, +))
            ForEach(plan.indices, id: \.self) { i in
                let x = geo.size.width * d[..<i].reduce(0, +) / total
                let w = geo.size.width * d[i] / total
                Capsule()
                    .fill(plan[i].mode.color.opacity(faded ? 0.3 : 1))
                    .frame(width: max(0, w - 3), height: geo.size.height)
                    .offset(x: x + 1.5)
            }
        }
    }

    /// How much of the solid strip shows: on a live timer while running, fixed while paused.
    @ViewBuilder
    private var fill: some View {
        if let start = state.stepStarts?.first, let end = state.sessionEnd, start < end {
            progressMask(start...end, countsDown: false, stretchX: 1)
        } else {
            let total = max(1, durations.reduce(0, +))
            let done = state.pausedSessionRemaining.map { 1 - $0 / total } ?? 0
            GeometryReader { geo in
                Rectangle().frame(width: geo.size.width * min(1, max(0, done)))
            }
        }
    }
}

/// Start and end of step i while running; nil when paused.
private func stepRange(_ state: PumpState, _ i: Int) -> ClosedRange<Date>? {
    guard let starts = state.stepStarts, starts.indices.contains(i), let sessionEnd = state.sessionEnd else { return nil }
    let start = starts[i]
    let end = i + 1 < starts.count ? starts[i + 1] : sessionEnd
    return start < end ? start...end : nil
}

/// "Next: Letdown · Cycle 70 · L4–5" in small grey text above the bar.
private struct NextLine: View {
    let plan: [PlanStep]
    let index: Int

    var body: some View {
        Text("Next: \(index + 1 < plan.count ? plan[index + 1].summary : "Session done")")
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

/// Time left in step i. Counts down on its own and stops at 0:00.
private struct StepCountdown: View {
    let state: PumpState
    let index: Int

    var body: some View {
        Group {
            if let paused = state.pausedStepRemaining {
                Text(clockString(paused))
            } else if let range = stepRange(state, index) {
                // The iOS 18 timer format is stored more compactly than
                // Text(timerInterval:), which matters with one per step.
                Text(.currentDate, format: .timer(countingDownIn: range.lowerBound..<range.upperBound))
            } else {
                Text("0:00")
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
    }
}

extension VerticalAlignment {
    /// Lines the shared session timer up with the "Step 3 of 10" text inside each step's piece.
    private enum StepNumberRow: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[VerticalAlignment.center] }
    }
    static let stepNumberRow = VerticalAlignment(StepNumberRow.self)
}

/// "Step 3 of 10", drawn inside each step's piece.
private struct StepNumber: View {
    let index: Int
    let count: Int

    var body: some View {
        Text("Step \(index + 1) of \(count)")
            .monospacedDigit()
            .lineLimit(1)
    }
}

/// "43:36 left" (or "Paused, 12:30 left"), right-aligned on the step-number line.
/// Drawn once, not per step: every copy adds to the card's size.
private struct SessionRemaining: View {
    let state: PumpState

    var body: some View {
        Group {
            if let paused = state.pausedSessionRemaining {
                Text("Paused, \(clockString(paused)) left")
            } else if let start = state.stepStarts?.first, let end = state.sessionEnd, start < end {
                Text("\(Text(.currentDate, format: .timer(countingDownIn: start..<end))) left")
            } else {
                Text("Session done")
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .multilineTextAlignment(.trailing)
        // Timer text fills whatever width it's offered; right-align it in that space.
        // (Sizing it with .fixedSize() made the card wider than the screen.)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
