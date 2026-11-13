import SwiftData
import SwiftUI

/// After a session: how much from each side, plus a few details.
struct LogSheet: View {
    let run: RunState
    let onDone: () -> Void
    @Environment(\.modelContext) private var context
    @State private var left = 0.0
    @State private var right = 0.0
    @State private var vacuum: Int
    @State private var minutes: Int
    @State private var note = ""
    @State private var confirmDiscard = false
    @FocusState private var focused: Bool

    init(run: RunState, minutes: Int, vacuum: Int, onDone: @escaping () -> Void) {
        self.run = run
        self.onDone = onDone
        _minutes = State(initialValue: minutes)
        _vacuum = State(initialValue: vacuum)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Before you power off, turn the vacuum down to L1 or L2. Your Spectra starts the next session on its last settings.",
                          systemImage: "dial.low")
                        .font(.subheadline)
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
                        ForEach(1...12, id: \.self) { Text("L\($0)").tag($0) }
                    }
                    Stepper(value: $minutes, in: 1...120) {
                        LabeledContent("Minutes", value: "\(minutes)")
                    }
                }

                Section("Note") {
                    TextField("Comfort, letdowns, anything to try next time", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($focused)
                }
            }
            .navigationTitle("Log Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { confirmDiscard = true } label: { Label("Discard", systemImage: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Label("Save", systemImage: "checkmark") }
                        .buttonStyle(.borderedProminent)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
            .confirmationDialog("Discard this session without logging it?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Session", role: .destructive, action: onDone)
                Button("Keep Editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled()
    }

    private func save() {
        context.insert(LogEntry(
            startedAt: run.startedAt ?? Date(),
            minutes: minutes,
            left: left,
            right: right,
            vacuum: vacuum,
            recipe: run.recipeID == 0 ? "Test" : "\(run.recipeID) min",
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
