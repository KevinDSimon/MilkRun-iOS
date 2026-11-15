import Foundation
import Observation
import UIKit

/// Everything about the current session that must survive the app being closed.
///
/// Time is stored as clock dates, not a ticking counter, so time spent in the
/// background (or with the app closed) is always counted correctly.
struct RunState: Codable {
    enum Phase: String, Codable { case ready, running, paused, finished, closed }

    var recipeID: Int
    var title: String
    var steps: [Step]
    var phase: Phase = .ready
    var startedAt: Date?
    /// Pumping time before the most recent Start/Resume.
    var accumulated: TimeInterval = 0
    /// When the clock was last started or resumed. nil while paused.
    var resumedAt: Date?
    /// Time jumped over with "Next step".
    var skipped: TimeInterval = 0
    var updatedAt = Date()

    var total: TimeInterval { steps.reduce(0) { $0 + $1.seconds } }

    /// End of step i, measured on the session's own timeline.
    func stepEnd(_ i: Int) -> TimeInterval { steps[...i].reduce(0) { $0 + $1.seconds } }

    /// Actual time spent pumping.
    func elapsed(at now: Date) -> TimeInterval {
        accumulated + (resumedAt.map { now.timeIntervalSince($0) } ?? 0)
    }

    /// Where we are on the session timeline (pumping time plus skipped time).
    func position(at now: Date) -> TimeInterval { min(total, elapsed(at: now) + skipped) }

    func stepIndex(at now: Date) -> Int {
        let p = position(at: now)
        for i in steps.indices where p < stepEnd(i) { return i }
        return steps.count - 1
    }

    func isComplete(at now: Date) -> Bool { elapsed(at: now) + skipped >= total }

    /// Clock time when the timeline reaches `point`, while running.
    func date(atPosition point: TimeInterval) -> Date? {
        guard let resumedAt else { return nil }
        return resumedAt.addingTimeInterval(point - skipped - accumulated)
    }
}

@MainActor
@Observable
final class SessionEngine {
    private(set) var run: RunState?
    /// Updated 4 times a second while a session is on screen; views read it to redraw.
    private(set) var now = Date()
    /// nil until we've asked; false if she turned alerts off.
    private(set) var alertsAllowed: Bool?

    var soundOn: Bool {
        didSet { UserDefaults.standard.set(soundOn, forKey: "soundOn") }
    }

    private var ticker: Task<Void, Never>?
    private var lastTick = Date()
    private var announcedIndex = 0
    private var pippedKey = ""
    private let chime = Chime()
    /// True while the app is in the background or the phone is locked.
    /// Alerts handle sounds then, so in-app chimes stay quiet.
    private var inBackground = false
    private static let storeKey = "runState"

    init() {
        soundOn = UserDefaults.standard.object(forKey: "soundOn") as? Bool ?? true
        restore()
    }

    // MARK: Derived values for the UI

    var isActive: Bool { run?.phase == .running || run?.phase == .paused }
    var isRunning: Bool { run?.phase == .running }
    var stepIndex: Int { run?.stepIndex(at: now) ?? 0 }
    var currentStep: Step? { run.map { $0.steps[$0.stepIndex(at: now)] } }

    var stepRemaining: TimeInterval {
        guard let run else { return 0 }
        return run.stepEnd(stepIndex) - run.position(at: now)
    }

    /// 0...1 progress through step i.
    func progress(ofStep i: Int) -> Double {
        guard let run else { return 0 }
        if run.phase == .ready { return 0 }
        let end = run.stepEnd(i), start = end - run.steps[i].seconds
        return min(1, max(0, (run.position(at: now) - start) / run.steps[i].seconds))
    }

    var pumpedMinutes: Int {
        guard let run else { return 0 }
        return max(1, Int((min(run.elapsed(at: now), run.total)) / 60 + 0.5))
    }

    /// Highest vacuum level reached in expression steps, for the log form.
    var suggestedVacuum: Int {
        guard let run else { return 6 }
        let tops = run.steps[...stepIndex].filter { $0.mode == .expression }.compactMap(\.vacuumTop)
        return min(12, tops.max() ?? 6)
    }

    // MARK: Actions

    /// Prepare a session for a recipe (does nothing if one is already open).
    func open(_ recipe: Recipe) {
        guard run == nil else { return }
        run = RunState(recipeID: recipe.id, title: recipe.title, steps: recipe.steps)
        announcedIndex = 0
        now = Date()
    }

    func start() {
        guard var r = run else { return }
        let t = Date()
        switch r.phase {
        case .ready:
            r.phase = .running; r.startedAt = t; r.resumedAt = t
        case .paused:
            r.phase = .running; r.resumedAt = t
        case .running:
            r.accumulated = r.elapsed(at: t); r.resumedAt = nil; r.phase = .paused
        default: return
        }
        run = r
        now = t
        chime.prepare()
        changed()
        if r.phase == .running, alertsAllowed == nil {
            Task { await requestAlerts() }
        }
    }

    func addMinute() {
        guard var r = run, isActive else { return }
        r.steps[r.stepIndex(at: Date())].seconds += 60
        run = r
        changed()
    }

    func nextStep() {
        guard var r = run, isActive else { return }
        let t = Date(), i = r.stepIndex(at: t)
        if i == r.steps.count - 1 { finish(auto: false); return }
        r.skipped += r.stepEnd(i) - r.position(at: t)
        run = r
        now = t
        announcedIndex = i + 1
        chime.step(r.steps[i + 1].mode, sound: soundOn)
        changed()
    }

    /// End now and go to the log form.
    func finish(auto: Bool) {
        guard var r = run, isActive else { return }
        let t = Date()
        r.accumulated = min(r.elapsed(at: t), r.total - r.skipped)
        r.resumedAt = nil
        r.phase = .finished
        run = r
        now = t
        if auto { chime.done(sound: soundOn) }
        changed()
    }

    /// The log was saved or discarded; the session screen can close.
    func markClosed() {
        guard run != nil else { return }
        run?.phase = .closed
        changed()
        StepAlerts.clearDelivered()
    }

    /// Called when the session screen goes away. Keeps running sessions.
    func closeIfIdle() {
        guard let r = run, r.phase != .running, r.phase != .paused else { return }
        run = nil
        changed()
    }

    // MARK: App lifecycle

    /// App came to the front: catch up silently (alerts already went off) and refresh.
    func appBecameActive() {
        inBackground = false
        now = Date()
        if let r = run, isActive {
            if r.isComplete(at: now) { finish(auto: false) } else { announcedIndex = r.stepIndex(at: now) }
        }
        Task { alertsAllowed = await StepAlerts.isAllowed() }
        changed()
    }

    /// App went to the background or the phone locked. A running session keeps
    /// ticking (see `Chime.keepAwake`) so the Live Activity follows each step.
    func appEnteredBackground() {
        inBackground = true
    }

    private func requestAlerts() async {
        alertsAllowed = await StepAlerts.requestPermission()
        changed()
    }

    // MARK: Ticking

    private func tick() {
        let t = Date()
        let gap = t.timeIntervalSince(lastTick)
        lastTick = t
        now = t
        guard let r = run, r.phase == .running else { return }

        // In the background the alerts sound instead. A long gap means the app
        // was asleep and those alerts already went off.
        let silent = inBackground || gap > 2
        if r.isComplete(at: t) { finish(auto: !silent); return }
        let i = r.stepIndex(at: t)
        if i != announcedIndex {
            announcedIndex = i
            if !silent { chime.step(r.steps[i].mode, sound: soundOn) }
            changed()
        } else {
            let left = Int((r.stepEnd(i) - r.position(at: t)).rounded(.up))
            let key = "\(i):\(left)"
            if (1...3).contains(left), key != pippedKey, !silent {
                pippedKey = key
                chime.pip(sound: soundOn)
            }
        }
    }

    private func updateTicker() {
        if isRunning, ticker == nil {
            lastTick = Date()
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    self?.tick()
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        } else if !isRunning {
            ticker?.cancel()
            ticker = nil
        }
    }

    // MARK: Side effects after every state change

    private func changed() {
        updateTicker()
        UIApplication.shared.isIdleTimerDisabled = isRunning
        chime.keepAwake(isRunning)
        save()
        StepAlerts.reschedule(for: run, sound: soundOn)
        LiveActivity.sync(run: run)
    }

    private func save() {
        guard var r = run, r.phase == .running || r.phase == .paused || r.phase == .finished else {
            UserDefaults.standard.removeObject(forKey: Self.storeKey)
            return
        }
        r.updatedAt = Date()
        if let data = try? JSONEncoder().encode(r) {
            UserDefaults.standard.set(data, forKey: Self.storeKey)
        }
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: Self.storeKey),
              let r = try? JSONDecoder().decode(RunState.self, from: data),
              Date().timeIntervalSince(r.updatedAt) < 3 * 3600 else {
            UserDefaults.standard.removeObject(forKey: Self.storeKey)
            return
        }
        run = r
        now = Date()
        announcedIndex = r.stepIndex(at: now)
        if r.phase == .running, r.isComplete(at: now) { finish(auto: false) } else { changed() }
    }
}
