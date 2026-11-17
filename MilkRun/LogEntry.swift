import Foundation
import SwiftData

/// One logged pumping session. Same fields as the web app's log, so a CSV
/// from the web app can be imported later.
@Model
final class LogEntry {
    var startedAt: Date
    var minutes: Int
    var left: Double
    var right: Double
    var vacuum: Int?
    var recipe: String
    var note: String

    init(startedAt: Date, minutes: Int, left: Double, right: Double, vacuum: Int?, recipe: String, note: String) {
        self.startedAt = startedAt
        self.minutes = minutes
        self.left = left
        self.right = right
        self.vacuum = vacuum
        self.recipe = recipe
        self.note = note
    }

    var total: Double { left + right }

    /// Power pumping: from the timer's power pump, or marked as one when logged by hand.
    var isPowerPump: Bool { recipe == Recipes.powerPumpRecipe }
}

/// "4.25" without trailing zeros.
func ounces(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...2)))
}
