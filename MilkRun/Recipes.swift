import Foundation

/// One step of a session, e.g. "Expression, 8 min, cycle 54, vacuum L5–8".
struct Step: Codable, Hashable {
    var mode: PumpMode
    var seconds: TimeInterval
    var cycle: Int
    var vacuum: String
    var tip: String

    /// "Expression · Cycle 54 · L5–8"
    var summary: String { "\(mode.name) · Cycle \(cycle) · L\(vacuum)" }

    /// Highest vacuum level in the range, e.g. 8 for "5–8".
    var vacuumTop: Int? { vacuum.split(separator: "–").last.flatMap { Int($0) } }
}

struct Recipe: Identifiable, Hashable {
    let id: Int          // minutes (0 = debug test session)
    let title: String
    let steps: [Step]
}

/// Session plans from the PumpingMamas Spectra cheat sheet (same as the web app).
enum Recipes {
    private typealias Raw = (minutes: Double, cycle: Int, vacuum: String)

    private static let base: [Raw] = [(1, 70, "2–3"), (1, 70, "4–5")]

    private static let plans: [(Int, [Raw])] = [
        (15, base + [(7, 54, "5–8"), (2, 70, "4–5"), (4, 46, "6–10")]),
        (20, base + [(8, 54, "5–8"), (2, 70, "4–5"), (8, 46, "6–10")]),
        (25, base + [(8, 54, "5–8"), (2, 70, "4–5"), (8, 50, "6–10"), (2, 70, "4–5"), (3, 46, "8–12")]),
        (30, base + [(8, 54, "5–8"), (2, 70, "4–5"), (8, 50, "6–10"), (2, 70, "4–5"), (8, 46, "8–12")]),
    ]

    static let all: [Recipe] = {
        var list = plans.map { minutes, raw in
            Recipe(id: minutes, title: "\(minutes) minutes", steps: makeSteps(raw, secondsPerMinute: 60))
        }
        #if DEBUG
        // Short test session for checking alerts: each "minute" lasts 10 seconds.
        list.append(Recipe(id: 0, title: "Test (10 s steps)", steps: makeSteps(plans[0].1.map { (1, $0.cycle, $0.vacuum) }, secondsPerMinute: 10)))
        #endif
        return list
    }()

    static func recipe(id: Int) -> Recipe? { all.first { $0.id == id } }

    private static func makeSteps(_ raw: [Raw], secondsPerMinute: Double) -> [Step] {
        var steps: [Step] = []
        for r in raw {
            let mode: PumpMode = r.cycle == 70 ? .letdown : .expression
            let prev = steps.last
            steps.append(Step(mode: mode, seconds: r.minutes * secondsPerMinute, cycle: r.cycle,
                              vacuum: r.vacuum, tip: tip(mode: mode, cycle: r.cycle, vacuum: r.vacuum, prev: prev)))
        }
        return steps
    }

    private static func tip(mode: PumpMode, cycle: Int, vacuum: String, prev: Step?) -> String {
        switch (mode, prev?.mode) {
        case (.letdown, nil):
            "Power on and press the wavy-line button for letdown mode. Set vacuum to L\(vacuum)."
        case (.letdown, .letdown):
            "Stay in letdown mode. Raise vacuum to L\(vacuum) if it’s comfortable."
        case (.letdown, _):
            "Press the wavy-line button to go back to letdown mode, vacuum L\(vacuum). This brings on another letdown."
        case (.expression, .expression):
            "Stay in expression. Change cycle to \(cycle) and vacuum to around L\(vacuum)."
        case (.expression, _):
            "Press the wavy-line button for expression mode. Set cycle to \(cycle) and vacuum to your strongest comfortable level, around L\(vacuum)."
        }
    }
}
