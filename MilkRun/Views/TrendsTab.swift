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

                            Text(entries.contains(where: \.isPowerPump)
                                 ? "Based on every session in the log. Power pumps count toward day totals but not per-session numbers."
                                 : "Based on every session in the log.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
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
    /// Everything pumped that day, power pumps included.
    let ounces: Double
    let sessions: Int
    let powerPumps: Int
    /// Ounces per session, leaving out power pumps: an hour of power pumping isn't
    /// comparable to a 20-minute session. Nil when every session was a power pump.
    let perSession: Double?
    var id: Date { day }

    init(day: Date, entries: [LogEntry], side: Side) {
        let regular = entries.filter { !$0.isPowerPump }
        self.day = day
        ounces = entries.reduce(0) { $0 + side.amount($1) }
        sessions = entries.count
        powerPumps = entries.count - regular.count
        perSession = regular.isEmpty ? nil : regular.reduce(0) { $0 + side.amount($1) } / Double(regular.count)
    }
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
            .map { DayAmount(day: $0.key, entries: $0.value, side: side) }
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
                trendStats(days)
            }
        }
    }

    /// Big number for the touched day, or the most recent full day.
    private func headline(_ day: DayAmount, isSelection: Bool, days: [DayAmount]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(day.day, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(ounces(day.ounces)).font(.system(.largeTitle, design: .rounded, weight: .semibold))
                Text("oz").font(.headline).foregroundStyle(.secondary)
            }
            Text([day.sessions == 1 ? "1 session" : "\(day.sessions) sessions",
                  day.perSession.map { "\(ounces(($0 * 4).rounded() / 4)) oz per session" }]
                .compactMap { $0 }
                .joined(separator: " · "))
                .font(.subheadline)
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
                        // Power pump days get a bolt, so she can watch the days after for a rise.
                        .annotation(position: .top, spacing: 4) {
                            if point.powerPumps > 0 {
                                Image(systemName: "bolt.fill")
                                    .font(.caption2)
                                    .foregroundStyle(Color.rest)
                            }
                        }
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
            // Room between the two charts, so the sessions strip reads as its own chart.
            .padding(.bottom, 16)

            HStack {
                Text("Sessions")
                    .foregroundStyle(.secondary)
                Spacer()
                if days.contains(where: { $0.powerPumps > 0 }) {
                    Label("Power pump day", systemImage: "bolt.fill")
                        .foregroundStyle(Color.rest)
                }
            }
            .font(.subheadline)
            // Keep the label row off the strip's top grid line.
            .padding(.bottom, 10)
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

    /// "Past 2 weeks  ↑ 0.4 oz a day (Day total)  ↑ 0.1 oz a day (Per session)".
    /// Both, so it's clear whether supply grew or there were just more sessions.
    @ViewBuilder
    private func trendStats(_ days: [DayAmount]) -> some View {
        let recent = Array(days.suffix(visibleDays))
        if recent.count >= 3, let total = slope(recent, { $0.ounces }), let perSession = slope(recent, { $0.perSession }) {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text(recent.count >= visibleDays ? "Past 2 weeks" : "Past \(recent.count) days")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(alignment: .top) {
                    trendFigure(total, label: totalSeries)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    trendFigure(perSession, label: perSessionSeries)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func trendFigure(_ slope: Double, label: String) -> some View {
        let flat = abs(slope) < 0.05
        let amount = abs(slope).formatted(.number.precision(.fractionLength(abs(slope) < 0.1 ? 2 : 1)))
        let color: Color = flat ? .secondary : slope > 0 ? .green : .red
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: flat ? "arrow.right" : slope > 0 ? "arrow.up" : "arrow.down")
                    .foregroundStyle(color)
                    .fontWeight(.bold)
                Text(flat ? "Steady" : "\(amount) oz a day")
                    .fontWeight(.semibold)
            }
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(flat ? "steady" : "\(slope > 0 ? "up" : "down") \(amount) ounces a day")")
    }

    /// Straight-line fit across the window, so one odd day doesn't decide it.
    /// Days with no value (only power pumps, for per session) are skipped.
    private func slope(_ days: [DayAmount], _ value: (DayAmount) -> Double?) -> Double? {
        let points = days.compactMap { day in value(day).map { (day.day, $0) } }
        guard points.count >= 3, let first = points.first?.0 else { return nil }
        let xs = points.map { $0.0.timeIntervalSince(first) / 86_400 }
        let ys = points.map(\.1)
        let n = Double(points.count)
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

    /// Power pumps are left out: an hour-long session would make its part of the day look stronger.
    private var parts: [PartTotal] {
        let grouped = Dictionary(grouping: entries.filter { !$0.isPowerPump }) { DayPart($0.startedAt) }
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
                Text("No ounces logged yet, apart from power pumps.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Chart(parts) { item in
                    // Slices are sized by ounces per session, so the biggest slice is
                    // always the part of the day that's popped out and named in the middle.
                    SectorMark(angle: .value("Ounces per session", item.perSession),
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
                                Text(focus.part.rawValue)
                                    .font(.subheadline)
                                Text("\(ounces(round4(focus.perSession))) oz")
                                    .font(.system(.title2, design: .rounded, weight: .semibold))
                                // Short enough to fit inside the ring; the pop-out shows which is most.
                                Text("per session")
                                    .font(.subheadline)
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
                        // Bold follows the popped-out slice: the best one, or the one being touched.
                        legendRow(item, isBest: item.part == best?.part, isFocus: item.part == focus?.part)
                    }
                }
            }
        }
    }

    private func legendRow(_ item: PartTotal, isBest: Bool, isFocus: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Circle().fill(item.part.color).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.part.rawValue).fontWeight(isFocus ? .semibold : .regular)
                Text(item.part.hours)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(ounces(round4(item.perSession))) oz")
                    .fontWeight(isFocus ? .semibold : .regular)
                Text("per session")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.part.rawValue), \(item.part.hours): \(ounces(round4(item.perSession))) ounces per session\(isBest ? ", the most" : "")")
    }

    /// The donut reports the touched angle as a running total; find which slice it falls in.
    private func selectedPart(_ parts: [PartTotal]) -> PartTotal? {
        guard let selectedAngle else { return nil }
        var running = 0.0
        for item in parts {
            running += item.perSession
            if selectedAngle <= running { return item }
        }
        return nil
    }

    /// Round to the nearest quarter ounce.
    private func round4(_ value: Double) -> Double { (value * 4).rounded() / 4 }
}
