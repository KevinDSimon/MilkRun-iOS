import SwiftData
import SwiftUI
import WidgetKit

/// Three tabs: start a session, see trends, and review the log.
struct HomeView: View {
    @Environment(SessionEngine.self) private var engine
    @Query(sort: \LogEntry.startedAt, order: .reverse) private var entries: [LogEntry]
    @State private var tab = Tab.sessions
    @State private var sessionPath: [Int] = []

    enum Tab { case sessions, trends, log }

    var body: some View {
        TabView(selection: $tab) {
            SwiftUI.Tab("Sessions", systemImage: "timer", value: Tab.sessions) {
                SessionsTab(path: $sessionPath)
            }
            SwiftUI.Tab("Trends", systemImage: "chart.line.uptrend.xyaxis", value: Tab.trends) {
                TrendsTab()
            }
            SwiftUI.Tab("Log",systemImage: "list.bullet.rectangle", value: Tab.log) {
                LogTab()
            }
        }
        .onAppear {
            // A session restored after the app was closed lives on the Sessions tab.
            if engine.run != nil { tab = .sessions }
        }
        .onOpenURL(perform: open)
        // Hand the latest session to the home-screen widget whenever the log changes.
        .task(id: latestSession) {
            guard SharedStore.lastSession != latestSession else { return }
            SharedStore.lastSession = latestSession
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private var latestSession: LastSession? {
        entries.first.map { LastSession(startedAt: $0.startedAt, minutes: $0.minutes, ounces: $0.total) }
    }

    /// Links from the widget: `milkrun://session/20` opens that session, `milkrun://log` the log.
    private func open(_ url: URL) {
        guard url.scheme == DeepLink.scheme else { return }
        switch url.host() {
        case "log":
            tab = .log
        case "session":
            guard let id = Int(url.lastPathComponent), Recipes.recipe(id: id) != nil else { return }
            tab = .sessions
            // A session that's running, paused or waiting to be logged stays on screen.
            if let run = engine.run, engine.isActive || run.phase == .finished {
                sessionPath = [run.recipeID]
                return
            }
            engine.closeIfIdle()
            sessionPath = [id]
        default:
            break
        }
    }
}

/// Pick a session length and run it.
struct SessionsTab: View {
    @Environment(SessionEngine.self) private var engine
    @Query(sort: \LogEntry.startedAt, order: .reverse) private var entries: [LogEntry]
    @Binding var path: [Int]
    @State private var showGuide = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Recipes.all) { recipe in
                        NavigationLink(value: recipe.id) { SessionTile(recipe: recipe) }
                            .buttonStyle(.plain)
                    }
                }
                if let last = entries.first {
                    Text("Last session \(last.startedAt.formatted(.relative(presentation: .named))).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                }
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Sessions")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showGuide = true } label: { Label("Spectra Guide", systemImage: "info.circle") }
                }
            }
            .navigationDestination(for: Int.self) { id in
                SessionView(recipeID: id)
            }
            .sheet(isPresented: $showGuide) { GuideSheet() }
        }
        .onAppear {
            // Reopen a session that was running when the app was closed.
            if let run = engine.run, path.isEmpty { path = [run.recipeID] }
        }
        .onChange(of: path) { _, newPath in
            if newPath.isEmpty { engine.closeIfIdle() }
        }
    }
}

/// Today's totals and every logged session. Add an entry by hand, or export.
struct LogTab: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \LogEntry.startedAt, order: .reverse) private var entries: [LogEntry]
    @State private var showManualLog = false

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView("No Sessions Yet", systemImage: "drop",
                                           description: Text("After a session you can log ounces from each side."))
                } else {
                    List {
                        todaySection
                        logSections
                    }
                }
            }
            .navigationTitle("Log")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: CSVExport(entries), preview: SharePreview("Milk Run log")) {
                        Label("Export CSV", systemImage: "square.and.arrow.up")
                    }
                    .disabled(entries.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showManualLog = true } label: {
                        Label("Log without the timer", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .sheet(isPresented: $showManualLog) { LogSheet { showManualLog = false } }
        }
    }

    private var todaySection: some View {
        let todays = entries.filter { Calendar.current.isDateInToday($0.startedAt) }
        // Per session, leaving out power pumps, the same way Trends counts it.
        let week = entries.filter { $0.startedAt > Date().addingTimeInterval(-7 * 86_400) && !$0.isPowerPump }
        let average = week.isEmpty ? nil : week.reduce(0) { $0 + $1.total } / Double(week.count)
        return Section("Summary") {
            LabeledContent("Pumped today", value: "\(ounces(todays.reduce(0) { $0 + $1.total })) oz")
            LabeledContent("Sessions today", value: "\(todays.count)")
            LabeledContent("Per session, past 7 days", value: average.map { "\($0.formatted(.number.precision(.fractionLength(1)))) oz" } ?? "–")
        }
        .monospacedDigit()
    }

    @ViewBuilder
    private var logSections: some View {
        let days = Dictionary(grouping: entries) { Calendar.current.startOfDay(for: $0.startedAt) }
        let sortedDays = days.keys.sorted(by: >)
        ForEach(sortedDays, id: \.self) { day in
            Section {
                ForEach(days[day] ?? []) { entry in LogRow(entry: entry) }
                    .onDelete { offsets in
                        let list = days[day] ?? []
                        offsets.forEach { context.delete(list[$0]) }
                    }
            } header: {
                Text(dayTitle(day))
            } footer: {
                if day == sortedDays.last {
                    Text("Saved on this iPhone only. Deleting the app erases the log, so export now and then.")
                }
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

/// A session length tile, like the widget's shortcuts: big "20 min", an optional
/// name ("Power pump"), and a coloured bar of the steps.
struct SessionTile: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(recipe.id == 0 ? "Test" : "\(recipe.id)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text(recipe.id == 0 ? "10 s steps" : "min")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if let name {
                Text(name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            StepBar(steps: recipe.steps)
                .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(recipe.title)
        .accessibilityAddTraits(.isButton)
    }

    /// "Power pump" from "Power pump · 60 min"; nil for plain lengths.
    private var name: String? {
        guard recipe.id > 0, let dot = recipe.title.range(of: " · ") else { return nil }
        return String(recipe.title[..<dot.lowerBound])
    }
}

/// Thin bar with one segment per step, sized by duration.
struct StepBar: View {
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
        .frame(height: 6)
    }
}

struct LogRow: View {
    let entry: LogEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.startedAt, format: .dateTime.hour().minute())
                    .monospacedDigit()
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(ounces(entry.total)) oz")
                    .fontWeight(.semibold)
                Text("L \(ounces(entry.left)) · R \(ounces(entry.right))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    /// "20 min · 18 min", or just "Session" for a manual entry with no minutes.
    private var summary: String {
        let name = entry.recipe.isEmpty ? "Session" : entry.recipe
        return entry.minutes > 0 ? "\(name) · \(entry.minutes) min" : name
    }

    private var detail: String {
        [entry.vacuum.map { "Up to L\($0)" }, entry.note.isEmpty ? nil : entry.note]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
