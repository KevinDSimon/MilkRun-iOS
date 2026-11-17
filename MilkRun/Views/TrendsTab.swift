import Charts
import SwiftData
import SwiftUI

/// Is supply going up day over day, and which part of the day gives the most.
/// One Total / Left / Right switch drives every chart on the page.
struct TrendsTab: View {
    @Query(sort: \LogEntry.startedAt, order: .reverse) private var entries: [LogEntry]
    @State private var side: Side = .total

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView("No Trends Yet", systemImage: "chart.line.uptrend.xyaxis",
                                           description: Text("Log a few sessions and your daily trend shows up here."))
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            Picker("Show", selection: $side) {
                                ForEach(Side.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented)

                            DailyTrendCard(entries: entries, side: side)
                            TimeOfDayCard(entries: entries, side: side)

                            Text("Based on every session in the log.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    }
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("Trends")
        }
    }
}

/// Days the daily chart shows at once; older days scroll into view. The trend
/// sentence also looks at this many recent days, so early weeks don't drown out
/// where supply is heading now.
private let visibleDays = 14

enum Side: String, CaseIterable, Identifiable {
    case total = "Total", left = "Left", right = "Right"
    var id: Self { self }

    func amount(_ entry: LogEntry) -> Double {
        switch self {
        case .total: entry.total
        case .left: entry.left
        case .right: entry.right
        }
    }
}

/// White rounded card on the grouped background, with a small title.
private struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Daily trend

private struct DayAmount: Identifiable {
    let day: Date
    let ounces: Double
    let sessions: Int
    var perSession: Double { sessions > 0 ? ounces / Double(sessions) : 0 }
    var id: Date { day }
}

/// Names used in the daily trend sentence.
private let totalSeries = "Day total"
private let perSessionSeries = "Per session"

/// Touch selection, scrolling and visible range shared by the ounces chart and
/// the sessions strip, so both always show the same days.
private struct SharedDays: ViewModifier {
    let days: [DayAmount]
    let span: Int
    @Binding var selected: Date?
    var scrollX: Binding<Date>

    func body(content: Content) -> some View {
        content
            .chartXSelection(value: $selected)
            // More than two weeks logged: show the latest two weeks and swipe back for older days.
            .chartScrollableAxes(span > visibleDays ? .horizontal : [])
            .chartXVisibleDomain(length: TimeInterval(min(span, visibleDays)) * 86_400)
            .chartScrollPosition(x: scrollX)
    }
}

private struct DailyTrendCard: View {
    let entries: [LogEntry]
    let side: Side
    @State private var selected: Date?
    @State private var scrollX: Date?

    /// Full days only: today is still in progress, so it would always look low.
    private var days: [DayAmount] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return Dictionary(grouping: entries) { calendar.startOfDay(for: $0.startedAt) }
            .filter { $0.key < today }
            .map { DayAmount(day: $0.key, ounces: $0.value.reduce(0) { $0 + side.amount($1) }, sessions: $0.value.count) }
            .sorted { $0.day < $1.day }
    }

    var body: some View {
        let days = days
        Card(title: "Daily Trend") {
            if days.count < 2 {
                Text("Log two full days to see a trend. Today counts once it's over.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                let shown = selectedDay(in: days) ?? days.last!
                headline(shown, isSelection: selected != nil, days: days)
                chart(days, highlighted: selectedDay(in: days))
                if let trend = trendSentence(days) {
                    Text(trend)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Big number for the touched day, or the most recent full day with its change from the day before.
    private func headline(_ day: DayAmount, isSelection: Bool, days: [DayAmount]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(day.day, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(ounces(day.ounces)).font(.system(.largeTitle, design: .rounded, weight: .semibold))
                Text("oz").font(.headline).foregroundStyle(.secondary)
                Spacer()
                if let change = change(for: day, in: days) {
                    Text(change.text)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(change.up ? .green : change.down ? .red : .secondary)
                }
            }
            Text("\(day.sessions == 1 ? "1 session" : "\(day.sessions) sessions") · \(ounces((day.perSession * 4).rounded() / 4)) oz per session")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    /// Two charts on the same dates: a line of the day's ounces, and under it a
    /// short bar strip of how many sessions that day had. A jump in the line over
    /// a taller bar means more pumping; a jump over the same bar means more supply.
    /// They scroll and highlight together.
    private func chart(_ days: [DayAmount], highlighted: DayAmount?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Chart {
                ForEach(days) { point in
                    AreaMark(x: .value("Day", point.day, unit: .day), y: .value("Ounces", point.ounces))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(.linearGradient(colors: [Color.accentColor.opacity(0.2), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Day", point.day, unit: .day), y: .value("Ounces", point.ounces))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    PointMark(x: .value("Day", point.day, unit: .day), y: .value("Ounces", point.ounces))
                        .symbolSize(highlighted?.day == point.day ? 90 : 22)
                }
                selectionRule(highlighted)
            }
            .foregroundStyle(Color.accentColor)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: days.count > 7 ? 3 : 1)) { AxisGridLine() }
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel { yLabel(value.as(Double.self).map { "\(ounces($0)) oz" }) }
                }
            }
            .modifier(SharedDays(days: days, span: spanDays(days), selected: $selected, scrollX: scrollBinding(days)))
            .frame(height: 180)
            .accessibilityLabel("\(side.rawValue) ounces per day")

            Text("Sessions")
                .font(.caption)
                .foregroundStyle(.secondary)
            Chart {
                ForEach(days) { point in
                    BarMark(x: .value("Day", point.day, unit: .day), y: .value("Sessions", point.sessions), width: .ratio(0.55))
                        .cornerRadius(3)
                        .foregroundStyle(Color.secondary.opacity(highlighted == nil || highlighted?.day == point.day ? 0.7 : 0.3))
                }
                selectionRule(highlighted)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: days.count > 7 ? 3 : 1)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYScale(domain: 0...max(4, days.map(\.sessions).max() ?? 0))
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 2)) { value in
                    AxisGridLine()
                    AxisValueLabel { yLabel(value.as(Int.self).map(String.init)) }
                }
            }
            .modifier(SharedDays(days: days, span: spanDays(days), selected: $selected, scrollX: scrollBinding(days)))
            .frame(height: 70)
            .accessibilityLabel("Sessions per day")
        }
        .sensoryFeedback(.selection, trigger: selectedDay(in: days)?.day)
        .accessibilityHint("Touch and drag across the chart to see each day.")
    }

    @ChartContentBuilder
    private func selectionRule(_ highlighted: DayAmount?) -> some ChartContent {
        if let highlighted {
            RuleMark(x: .value("Day", highlighted.day, unit: .day))
                .foregroundStyle(Color.secondary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
    }

    /// Same width for both charts' axis labels, so their days line up.
    private func yLabel(_ text: String?) -> some View {
        Text(text ?? "").frame(width: 40, alignment: .leading)
    }

    /// Where the charts are scrolled to; starts on the latest two weeks.
    private func scrollBinding(_ days: [DayAmount]) -> Binding<Date> {
        let start = Calendar.current.date(byAdding: .day, value: -(visibleDays - 1), to: days.last!.day)!
        return Binding { scrollX ?? start } set: { scrollX = $0 }
    }

    /// Calendar days from the first logged day to the last, counting days with no sessions.
    private func spanDays(_ days: [DayAmount]) -> Int {
        guard let first = days.first?.day, let last = days.last?.day else { return 0 }
        return (Calendar.current.dateComponents([.day], from: first, to: last).day ?? 0) + 1
    }

    private func selectedDay(in days: [DayAmount]) -> DayAmount? {
        guard let selected else { return nil }
        let day = Calendar.current.startOfDay(for: selected)
        return days.first { $0.day == day }
    }

    /// "+1.25 oz vs day before".
    private func change(for day: DayAmount, in days: [DayAmount]) -> (text: String, up: Bool, down: Bool)? {
        guard let index = days.firstIndex(where: { $0.day == day.day }), index > 0 else { return nil }
        let diff = day.ounces - days[index - 1].ounces
        let sign = diff > 0 ? "+" : diff < 0 ? "−" : "±"
        return ("\(sign)\(ounces(abs(diff))) oz vs day before", diff > 0, diff < 0)
    }

    /// "Day total: up about 0.4 oz a day. Per session: steady." Both lines, so it's
    /// clear whether supply grew or there were just more sessions.
    private func trendSentence(_ days: [DayAmount]) -> String? {
        let recent = Array(days.suffix(visibleDays))
        guard recent.count >= 3,
              let total = slope(recent, \.ounces),
              let perSession = slope(recent, \.perSession) else { return nil }
        let lead = days.count > visibleDays ? "Last \(visibleDays) days. " : ""
        return "\(lead)\(totalSeries): \(describe(total)). \(perSessionSeries): \(describe(perSession))."
    }

    private func describe(_ slope: Double) -> String {
        let perDay = abs(slope).formatted(.number.precision(.fractionLength(slope.magnitude < 0.1 ? 2 : 1)))
        if abs(slope) < 0.05 { return "steady" }
        return slope > 0 ? "up about \(perDay) oz a day" : "down about \(perDay) oz a day"
    }

    /// Straight-line fit across the window, so one odd day doesn't decide it.
    private func slope(_ days: [DayAmount], _ value: KeyPath<DayAmount, Double>) -> Double? {
        guard let first = days.first?.day else { return nil }
        let xs = days.map { $0.day.timeIntervalSince(first) / 86_400 }
        let ys = days.map { $0[keyPath: value] }
        let n = Double(days.count)
        let meanX = xs.reduce(0, +) / n
        let meanY = ys.reduce(0, +) / n
        let spread = xs.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard spread > 0 else { return nil }
        return zip(xs, ys).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) } / spread
    }
}

// MARK: - Time of day

private enum DayPart: String, CaseIterable, Identifiable {
    case morning = "Morning", afternoon = "Afternoon", night = "Night"
    var id: Self { self }

    /// Morning 4 am–noon, afternoon noon–6 pm, night 6 pm–4 am.
    init(_ date: Date) {
        switch Calendar.current.component(.hour, from: date) {
        case 4..<12: self = .morning
        case 12..<18: self = .afternoon
        default: self = .night
        }
    }

    var hours: String {
        switch self {
        case .morning: "4 am – noon"
        case .afternoon: "noon – 6 pm"
        case .night: "6 pm – 4 am"
        }
    }

    var color: Color {
        switch self {
        case .morning: .orange
        case .afternoon: .teal
        case .night: .indigo
        }
    }
}

private struct PartTotal: Identifiable {
    let part: DayPart
    let ounces: Double
    let sessions: Int
    var perSession: Double { sessions > 0 ? ounces / Double(sessions) : 0 }
    var id: DayPart { part }
}

private struct TimeOfDayCard: View {
    let entries: [LogEntry]
    let side: Side
    @State private var selectedAngle: Double?

    private var parts: [PartTotal] {
        let grouped = Dictionary(grouping: entries) { DayPart($0.startedAt) }
        return DayPart.allCases.compactMap { part in
            guard let list = grouped[part], !list.isEmpty else { return nil }
            return PartTotal(part: part, ounces: list.reduce(0) { $0 + side.amount($1) }, sessions: list.count)
        }
    }

    var body: some View {
        let parts = parts
        let total = parts.reduce(0) { $0 + $1.ounces }
        // Best part of the day is judged per session, so it doesn't win just by having more sessions.
        let best = parts.max { $0.perSession < $1.perSession }
        let focus = selectedPart(parts) ?? best
        Card(title: "Time of Day") {
            if total == 0 {
                Text("No ounces logged yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Chart(parts) { item in
                    SectorMark(angle: .value("Ounces", item.ounces),
                               innerRadius: .ratio(0.62),
                               outerRadius: .ratio(item.part == focus?.part ? 1 : 0.92),
                               angularInset: 2)
                        .cornerRadius(5)
                        .foregroundStyle(item.part.color)
                        // Fade the other slices only while one is being touched.
                        .opacity(selectedAngle == nil || item.part == focus?.part ? 1 : 0.4)
                }
                .chartAngleSelection(value: $selectedAngle)
                .chartLegend(.hidden)
                .chartBackground { proxy in
                    GeometryReader { geo in
                        if let frame = proxy.plotFrame, let focus {
                            let rect = geo[frame]
                            VStack(spacing: 2) {
                                Text(focus.part.rawValue).font(.subheadline.weight(.semibold))
                                Text("\(ounces(round4(focus.perSession))) oz")
                                    .font(.system(.title2, design: .rounded, weight: .semibold))
                                Text(selectedAngle == nil ? "most per session" : "per session")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .monospacedDigit()
                            .position(x: rect.midX, y: rect.midY)
                        }
                    }
                }
                .frame(height: 220)
                .sensoryFeedback(.selection, trigger: selectedPart(parts)?.part)
                .accessibilityHidden(true)

                VStack(spacing: 10) {
                    ForEach(parts) { item in
                        legendRow(item, share: item.ounces / total, isBest: item.part == best?.part)
                    }
                }
            }
        }
    }

    private func legendRow(_ item: PartTotal, share: Double, isBest: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Circle().fill(item.part.color).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.part.rawValue).fontWeight(isBest ? .semibold : .regular)
                Text(item.part.hours)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(share, format: .percent.precision(.fractionLength(0)))
                    .fontWeight(isBest ? .semibold : .regular)
                Text("\(ounces(round4(item.perSession))) oz each")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.part.rawValue), \(item.part.hours): \(Int((share * 100).rounded())) percent of ounces, \(ounces(round4(item.perSession))) ounces per session\(isBest ? ", most per session" : "")")
    }

    /// The donut reports the touched angle as a running total; find which slice it falls in.
    private func selectedPart(_ parts: [PartTotal]) -> PartTotal? {
        guard let selectedAngle else { return nil }
        var running = 0.0
        for item in parts {
            running += item.ounces
            if selectedAngle <= running { return item }
        }
        return nil
    }

    /// Round to the nearest quarter ounce.
    private func round4(_ value: Double) -> Double { (value * 4).rounded() / 4 }
}
