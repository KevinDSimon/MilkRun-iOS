import SwiftUI
import WidgetKit

/// Medium home-screen widget: when you last pumped, plus one shortcut per session length.
struct LastPumpedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LastPumped", provider: LastPumpedProvider()) { entry in
            LastPumpedView(entry: entry)
        }
        .configurationDisplayName("Milk Run")
        .description("When you last pumped, with shortcuts to start a session.")
        .supportedFamilies([.systemMedium])
    }
}

struct LastPumpedEntry: TimelineEntry {
    let date: Date
    let last: LastSession?
}

struct LastPumpedProvider: TimelineProvider {
    private static let sample = LastSession(startedAt: .now.addingTimeInterval(-(2 * 3600 + 14 * 60)), minutes: 20, ounces: 4.5)

    func placeholder(in context: Context) -> LastPumpedEntry {
        LastPumpedEntry(date: .now, last: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (LastPumpedEntry) -> Void) {
        let last = SharedStore.lastSession ?? (context.isPreview ? Self.sample : nil)
        completion(LastPumpedEntry(date: .now, last: last))
    }

    /// One entry per minute for the next two hours, so "2h 14m" stays current,
    /// then WidgetKit asks for another batch.
    func getTimeline(in context: Context, completion: @escaping (Timeline<LastPumpedEntry>) -> Void) {
        let now = Date()
        guard let last = SharedStore.lastSession else {
            completion(Timeline(entries: [LastPumpedEntry(date: now, last: nil)], policy: .never))
            return
        }
        let elapsedMinutes = floor(max(0, now.timeIntervalSince(last.startedAt)) / 60)
        var entries = [LastPumpedEntry(date: now, last: last)]
        for step in 1...120 {
            let date = last.startedAt.addingTimeInterval((elapsedMinutes + Double(step)) * 60)
            entries.append(LastPumpedEntry(date: date, last: last))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// Colours from the widget design (light / dark).
private extension Color {
    static let widgetBackground = Color(light: 0xFFFFFF, dark: 0x152130)
    static let widgetText = Color(light: 0x18222E, dark: 0xE4EAF1)
    static let widgetMuted = Color(light: 0x5F6C7B, dark: 0x8E9DB0)
    static let widgetTile = Color(light: 0xF3F6F9, dark: 0x1D2C3E)
}

struct LastPumpedView: View {
    let entry: LastPumpedEntry

    var body: some View {
        HStack(spacing: 12) {
            lastPumped
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            shortcuts
                .frame(width: 176)
        }
        .foregroundStyle(Color.widgetText)
        .containerBackground(Color.widgetBackground, for: .widget)
        // Tapping anywhere outside a shortcut opens the log.
        .widgetURL(DeepLink.log)
    }

    private var lastPumped: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                WaveMark().frame(width: 20, height: 13)
                Text("Milk Run").font(.system(size: 13, weight: .bold))
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            if let last = entry.last {
                VStack(alignment: .leading, spacing: 0) {
                    Text("LAST PUMPED")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Color.widgetMuted)
                    Text(Self.ago(from: last.startedAt, to: entry.date))
                        .font(.system(size: 22, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 2)
                    if !Self.detail(last).isEmpty {
                        Text(Self.detail(last))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.widgetMuted)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.spokenSummary(last, at: entry.date))
            } else {
                Text("No sessions yet")
                    .font(.system(size: 18, weight: .bold))
                Text("Pick a length to start.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.widgetMuted)
                    .padding(.top, 4)
            }
        }
    }

    private var shortcuts: some View {
        let recipes = Recipes.all.filter { $0.id > 0 }
        return Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(Array(stride(from: 0, to: recipes.count, by: 2)), id: \.self) { row in
                GridRow {
                    ForEach(recipes[row..<min(row + 2, recipes.count)]) { recipe in
                        ShortcutTile(recipe: recipe)
                    }
                }
            }
        }
    }

    /// "Just now", "14m", "2h 14m", "1d 3h".
    static func ago(from start: Date, to now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(start) / 60))
        if minutes < 1 { return "Just now" }
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h \(minutes % 60)m" }
        return "\(hours / 24)d \(hours % 24)h"
    }

    /// "20 min · 4.5 oz", leaving out whichever wasn't logged.
    static func detail(_ last: LastSession) -> String {
        [last.minutes > 0 ? "\(last.minutes) min" : nil,
         last.ounces > 0 ? "\(ounces(last.ounces)) oz" : nil]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    static func spokenSummary(_ last: LastSession, at now: Date) -> String {
        let elapsed = max(0, now.timeIntervalSince(last.startedAt))
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = elapsed >= 86_400 ? [.day, .hour] : [.hour, .minute]
        let ago = elapsed < 60 ? "just now" : "\(formatter.string(from: elapsed) ?? "") ago"
        var parts = ["Last pumped \(ago)"]
        if last.minutes > 0 { parts.append("\(last.minutes) minutes") }
        if last.ounces > 0 { parts.append("\(ounces(last.ounces)) ounces") }
        return parts.joined(separator: ", ")
    }

    private static func ounces(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
}

/// One session length: "20 min" over its letdown/expression step bar.
private struct ShortcutTile: View {
    let recipe: Recipe

    var body: some View {
        Link(destination: DeepLink.session(recipe.id)) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(recipe.id)").font(.system(size: 22, weight: .bold))
                    Text("min")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.widgetMuted)
                }
                Spacer(minLength: 0)
                RecipeStrip(steps: recipe.steps)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Color.widgetTile, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .accessibilityLabel("Start a \(recipe.id) minute session")
    }
}

/// Thin bar with one segment per step, sized by duration (same as the app's session list).
private struct RecipeStrip: View {
    let steps: [Step]

    var body: some View {
        GeometryReader { geo in
            let total = steps.reduce(0) { $0 + $1.seconds }
            let gaps = CGFloat(steps.count - 1) * 2
            HStack(spacing: 2) {
                ForEach(steps.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(steps[i].mode.color)
                        .frame(width: max(0, (geo.size.width - gaps) * steps[i].seconds / total))
                }
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

/// The Milk Run wordmark's two waves: a quick pink letdown wave, then a slow blue expression wave.
private struct WaveMark: View {
    var body: some View {
        GeometryReader { geo in
            let sx = geo.size.width / 22, sy = geo.size.height / 14
            let p = { (x: CGFloat, y: CGFloat) in CGPoint(x: x * sx, y: y * sy) }
            let style = StrokeStyle(lineWidth: 2 * min(sx, sy), lineCap: .round, lineJoin: .round)
            Path { path in
                path.move(to: p(1, 7))
                path.addQuadCurve(to: p(3.5, 7), control: p(2.25, 3))
                path.addQuadCurve(to: p(6, 7), control: p(4.75, 11))
                path.addQuadCurve(to: p(8.5, 7), control: p(7.25, 3))
            }
            .stroke(Color.letdown, style: style)
            Path { path in
                path.move(to: p(8.5, 7))
                path.addQuadCurve(to: p(15, 7), control: p(11.75, 1))
                path.addQuadCurve(to: p(21, 7), control: p(18.25, 13))
            }
            .stroke(Color.expression, style: style)
        }
    }
}

#Preview(as: .systemMedium) {
    LastPumpedWidget()
} timeline: {
    LastPumpedEntry(date: .now, last: LastSession(startedAt: .now.addingTimeInterval(-8040), minutes: 20, ounces: 4.5))
    LastPumpedEntry(date: .now, last: nil)
}
