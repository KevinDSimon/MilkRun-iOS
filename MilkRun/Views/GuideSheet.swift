import SwiftUI

/// Reference for the Spectra S1/S2: the two modes and pumping tips.
struct GuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("The button with the wavy lines switches between the two modes. The pump screen shows cycle on the left, the timer in the middle and vacuum (L) on the right.")
                } header: {
                    Text("Two modes")
                }

                ModeSection(mode: .letdown,
                            text: "Fast, light suction to get milk flowing. Also called massage mode. The wave icon shows on screen.",
                            cycle: "70 (fixed)", vacuum: "L1–L5")
                ModeSection(mode: .expression,
                            text: "Slower, deeper suction once milk is flowing.",
                            cycle: "38, 42, 46, 50, 54", vacuum: "L1–L12")

                Section("Tips") {
                    Tip("Use the strongest vacuum that’s still comfortable, never painful. Pain can hold back letdown.")
                    Tip("If flow stops early, go back to letdown mode for a minute or two to bring on another letdown, then return to expression.")
                    Tip("The Spectra starts on its last settings, so turn the vacuum down before powering off.")
                    Tip("The pump powers itself off after 30 minutes.")
                    Tip("Milk Run alerts you at each step even in another app or with the phone locked. With the ring switch on silent, alerts vibrate only.")
                    Tip("Lean forward a little to help milk into the bottles.")
                }

                Section {
                } footer: {
                    Text("Session plans from the PumpingMamas Spectra cheat sheet. Mode details from Spectra’s S1/S2 guide. A lactation consultant (IBCLC) can help tune settings and flange fit.")
                }
            }
            .navigationTitle("Your Spectra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Close", systemImage: "xmark") }
                }
            }
        }
    }
}

private struct ModeSection: View {
    let mode: PumpMode
    let text: String
    let cycle: String
    let vacuum: String

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(mode.name, systemImage: mode.symbol)
                    .font(.headline)
                    .foregroundStyle(mode.color)
                Text(text)
            }
            LabeledContent("Cycle", value: cycle)
            LabeledContent("Vacuum", value: vacuum)
        }
    }
}

private struct Tip: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
    }
}
