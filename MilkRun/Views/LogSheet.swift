import SwiftData
import SwiftUI

/// After a session: how much from each side, plus a few details.
/// With no `run`, it logs a session pumped without the timer.
struct LogSheet: View {
    let run: RunState?
    let onDone: () -> Void
    @Environment(\.modelContext) private var context
    @State private var left = 0.0
    @State private var right = 0.0
    @State private var vacuum: Int?
    @State private var minutes: Int?
    @State private var when = Date()
    @State private var note = ""
    @State private var powerPump = false
    @State private var confirmDiscard = false
    /// Set on the first Save tap, so extra taps while the sheet closes don't log it again.
    @State private var saved = false
    @FocusState private var focused: Bool

    private var isManual: Bool { run == nil }

    init(run: RunState, minutes: Int, vacuum: Int, onDone: @escaping () -> Void) {
        self.run = run
        self.onDone = onDone
        _minutes = State(initialValue: minutes)
        _vacuum = State(initialValue: vacuum)
    }

    /// Log without the timer: time defaults to now, minutes blank, vacuum "Not sure".
    init(onDone: @escaping () -> Void) {
        self.run = nil
        self.onDone = onDone
    }

    var body: some View {
        NavigationStack {
            Form {
                if isManual {
                    Section {
                        DatePicker("When", selection: $when, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                        Toggle("Power pump", isOn: $powerPump)
                            .onChange(of: powerPump) { _, isOn in
                                if isOn && minutes == nil { minutes = Recipes.powerPumpMinutes }
                            }
                    } footer: {
                        Text("Pumped without the timer? Add it here. Mark power pumps so Trends can tell them apart.")
                    }
                } else {
                    Section {
                        Label("Before you power off, turn the vacuum down to L1 or L2. Your Spectra starts the next session on its last settings.",
                              systemImage: "dial.low")
                            .font(.subheadline)
                    }
                }

                Section {
                    OunceField(side: "Left", value: $left, focused: $focused)
                    OunceField(side: "Right", value: $right, focused: $focused)
                    LabeledContent("Total", value: "\(ounces(left + right)) oz")
                        .monospacedDigit()
                } header: {
                    Text("Amount")
                }

                Section {
                    Picker("Highest vacuum", selection: $vacuum) {
                        if isManual { Text("Not sure").tag(Int?.none) }
                        ForEach(1...12, id: \.self) { Text("L\($0)").tag(Int?.some($0)) }
                    }
                    if isManual {
                        LabeledContent("Minutes") {
                            TextField("Optional", value: $minutes, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .focused($focused)
                        }
                    } else {
                        Stepper(value: Binding { minutes ?? 1 } set: { minutes = $0 }, in: 1...120) {
                            LabeledContent("Minutes", value: "\(minutes ?? 1)")
                        }
                    }
                }

                Section("Note") {
                    TextField("Comfort, letdowns, anything to try next time", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($focused)
                }
            }
            .navigationTitle(isManual ? "Log a Session" : "Log Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { confirmDiscard = true } label: { Label("Discard", systemImage: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Label("Save", systemImage: "checkmark") }
                        .buttonStyle(.borderedProminent)
                        .disabled(saved)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
            .confirmationDialog(isManual ? "Discard this entry?" : "Discard this session without logging it?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(isManual ? "Discard Entry" : "Discard Session", role: .destructive, action: onDone)
                Button("Keep Editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled()
    }

    private func save() {
        guard !saved else { return }
        saved = true
        // Matches the web app: blank minutes are stored as 0, and a manual entry has no
        // recipe unless it's marked as a power pump (saved the same way as the timer's).
        let recipe: String = switch run?.recipeID {
        case nil: powerPump ? Recipes.powerPumpRecipe : ""
        case 0: "Test"
        case let id?: "\(id) min"
        }
        context.insert(LogEntry(
            startedAt: run.map { $0.startedAt ?? Date() } ?? min(when, Date()),
            minutes: max(0, minutes ?? 0),
            left: left,
            right: right,
            vacuum: vacuum,
            recipe: recipe,
            note: String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        ))
        onDone()
    }
}

/// "Left   [ 2.25 ] oz  [− +]": type a number or nudge by a quarter ounce.
private struct OunceField: View {
    let side: String
    @Binding var value: Double
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack {
            Text(side)
            Spacer()
            TextField("0", value: $value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 72)
                .focused(focused)
                .accessibilityLabel("\(side) ounces")
            Text("oz").foregroundStyle(.secondary)
            Stepper("\(side) ounces", value: $value, in: 0...30, step: 0.25)
                .labelsHidden()
        }
    }
}
