import SwiftData
import SwiftUI

struct SessionView: View {
    let recipeID: Int
    @Environment(SessionEngine.self) private var engine
    @Query(sort: \LogEntry.startedAt, order: .reverse) private var entries: [LogEntry]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showGuide = false
    @State private var confirmEnd = false
    @State private var showLog = false

    var body: some View {
        Group {
            if let run = engine.run, let step = engine.currentStep {
                content(run: run, step: step)
            }
        }
        .navigationTitle(engine.run?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(engine.isActive || engine.run?.phase == .finished)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if engine.isActive {
                ToolbarItem(placement: .topBarLeading) {
                    Button { confirmEnd = true } label: { Label("End Session", systemImage: "stop.fill") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    engine.soundOn.toggle()
                } label: {
                    Label(engine.soundOn ? "Sound On" : "Sound Off",
                          systemImage: engine.soundOn ? "speaker.wave.2" : "speaker.slash")
                }
            }
            if #available(iOS 26.0, *) {
                // Gives sound and guide their own separate buttons instead of one shared capsule.
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showGuide = true } label: { Label("Spectra Guide", systemImage: "info.circle") }
            }
        }
        .confirmationDialog("End this session?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End and Log") { engine.finish(auto: false) }
            Button("Keep Going", role: .cancel) {}
        }
        .sheet(isPresented: $showGuide) { GuideSheet() }
        .sheet(isPresented: $showLog) {
            if let run = engine.run {
                LogSheet(run: run, minutes: engine.pumpedMinutes, vacuum: engine.suggestedVacuum) {
                    engine.markClosed()
                }
            }
        }
        .onAppear {
            if let recipe = Recipes.recipe(id: recipeID) { engine.open(recipe) }
        }
        .onChange(of: engine.run?.phase, initial: true) { _, phase in
            showLog = phase == .finished
            if phase == .closed { dismiss() }
        }
    }

    private func content(run: RunState, step: Step) -> some View {
        List {
            Section {
                Readout(step: step, stepNumber: engine.stepIndex + 1, stepCount: run.steps.count,
                        remaining: engine.stepRemaining, running: engine.isRunning)
            }
            .listRowBackground(step.mode.softColor)

            Section("What to do") {
                Text(step.tip)
            }

            alertsSection(run: run)

            Section {
                ForEach(run.steps.indices, id: \.self) { i in
                    StepRow(step: run.steps[i], number: i + 1,
                            state: run.phase == .ready ? .upcoming
                                : i < engine.stepIndex ? .done
                                : i == engine.stepIndex ? .current : .upcoming,
                            progress: engine.progress(ofStep: i))
                }
            } header: {
                Text("Steps")
            } footer: {
                Text(run.phase == .ready
                     ? "\(clockString(run.total)) in all. Use +1 min or Next Step to adjust as you go."
                     : "\(clockString(run.elapsed(at: engine.now))) pumped of \(clockString(run.total)).")
                    .monospacedDigit()
            }
        }
        .safeAreaInset(edge: .bottom) { controls(run: run, step: step) }
    }

    @ViewBuilder
    private func alertsSection(run: RunState) -> some View {
        if engine.alertsAllowed == false {
            Section {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    Label("Alerts are off, so step changes are silent when Milk Run is in the background. Tap to turn them on in Settings.",
                          systemImage: "bell.slash")
                }
            }
        }
    }

    private func primaryTitle(_ phase: RunState.Phase) -> String {
        switch phase {
        case .ready: "Start"
        case .running: "Pause"
        case .paused: "Resume"
        case .finished, .closed: "Log Session"
        }
    }

    private func controls(run: RunState, step: Step) -> some View {
        let isLast = engine.stepIndex == run.steps.count - 1
        return VStack(spacing: 10) {
            Button {
                if run.phase == .finished { showLog = true } else { engine.start() }
            } label: {
                Text(primaryTitle(run.phase))
                    .fontWeight(.semibold)
                    // Dark text on the lighter dark-mode button colours, for contrast.
                    .foregroundStyle(Color(light: 0xFFFFFF, dark: 0x18222E))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(step.mode.color)

            HStack(spacing: 10) {
                Button {
                    engine.addMinute()
                } label: {
                    Label("1 min", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .accessibilityLabel("Add 1 minute to this step")

                Button {
                    engine.nextStep()
                } label: {
                    Text(isLast ? "Finish" : "Next Step").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .disabled(!engine.isActive)

            if run.phase == .ready, let last = entries.first {
                Text("Last session \(last.startedAt.formatted(.relative(presentation: .named))).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .controlSize(.large)
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.bar)
    }
}

/// The pump-screen readout: mode, big countdown for the current step, cycle and vacuum.
private struct Readout: View {
    let step: Step
    let stepNumber: Int
    let stepCount: Int
    let remaining: TimeInterval
    let running: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize = 72

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label(step.mode.name, systemImage: step.mode.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(step.mode.color)
                Spacer()
                Text("Step \(stepNumber) of \(stepCount)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text(clockString(remaining))
                .font(.system(size: clockSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityLabel("\(Int(remaining.rounded(.up)) / 60) minutes \(Int(remaining.rounded(.up)) % 60) seconds left in this step")

            WaveView(cycle: step.cycle, color: step.mode.color, animating: running)
                .frame(height: 22)
                .accessibilityHidden(true)

            HStack {
                Setting(name: "Cycle", value: step.mode == .rest ? "--" : "\(step.cycle)")
                Divider().frame(height: 36)
                Setting(name: "Vacuum", value: step.mode == .rest ? "OFF" : "L\(step.vacuum)")
            }
        }
        .padding(.vertical, 8)
    }
}

private struct Setting: View {
    let name: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
            Text(name)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Moving wave whose density follows the cycle speed, like the pump's display.
private struct WaveView: View {
    let cycle: Int
    let color: Color
    let animating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !animating || reduceMotion)) { context in
            Canvas { ctx, size in
                let phase = animating && !reduceMotion
                    ? context.date.timeIntervalSinceReferenceDate * Double(cycle) / 60 * 2 * .pi : 0
                let waves = Double(cycle) / 16
                var path = Path()
                for x in stride(from: 0.0, through: size.width, by: 2) {
                    let y = size.height / 2 + (size.height / 2 - 2) * sin(x / size.width * waves * 2 * .pi - phase)
                    x == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
                }
                ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
    }
}

private struct StepRow: View {
    enum State { case done, current, upcoming }
    let step: Step
    let number: Int
    let state: State
    let progress: Double

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: state == .done ? "checkmark.circle.fill" : step.mode.symbol)
                .foregroundStyle(state == .done ? Color.secondary : step.mode.color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(step.mode.name)
                    .fontWeight(state == .current ? .semibold : .regular)
                Text(step.settings)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(clockString(step.seconds))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(state == .done ? .secondary : .primary)
        .listRowBackground(
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Color(.secondarySystemGroupedBackground)
                    if state == .current {
                        step.mode.softColor.frame(width: geo.size.width * progress)
                    }
                }
            }
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number), \(step.mode.name), \(clockString(step.seconds)), \(step.mode == .rest ? "pump off" : "cycle \(step.cycle), vacuum L\(step.vacuum)")\(state == .done ? ", done" : state == .current ? ", current" : "")")
    }
}
