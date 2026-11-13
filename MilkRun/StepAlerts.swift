import Foundation
import UserNotifications

/// Schedules a local notification for every remaining step change, so iOS
/// alerts her on time even when the app is in the background or the phone is locked.
enum StepAlerts {
    private static var center: UNUserNotificationCenter { .current() }

    static func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// nil = not asked yet.
    static func isAllowed() async -> Bool? {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: nil
        case .denied: false
        default: true
        }
    }

    /// Replace all pending alerts with ones matching the session's current timing.
    /// Paused or finished sessions get none.
    /// Step alerts arrive this early, so the screen is awake and she can watch
    /// the Live Activity count the last seconds down to the change.
    static let leadTime: TimeInterval = 5

    static func reschedule(for run: RunState?, sound: Bool) {
        center.removeAllPendingNotificationRequests()
        guard let run, run.phase == .running else { return }
        let now = Date()

        for i in run.steps.indices.dropFirst() {
            guard let date = run.date(atPosition: run.stepEnd(i - 1)), date > now else { continue }
            let step = run.steps[i]
            let content = UNMutableNotificationContent()
            content.title = "Next: \(step.summary)"
            content.body = step.tip
            content.sound = sound ? UNNotificationSound(named: UNNotificationSoundName("bell-\(step.mode.rawValue).caf")) : nil
            add("step-\(i)", content, at: date.addingTimeInterval(-leadTime), now: now)
        }

        if let date = run.date(atPosition: run.total), date > now {
            let content = UNMutableNotificationContent()
            content.title = "Session done"
            content.body = "Turn the vacuum down to L1 or L2 before powering off. Open Milk Run to log how much you pumped."
            content.sound = sound ? UNNotificationSound(named: UNNotificationSoundName("bell-done.caf")) : nil
            add("done", content, at: date, now: now)
        }
    }

    static func clearDelivered() {
        center.removeAllDeliveredNotifications()
    }

    private static func add(_ id: String, _ content: UNMutableNotificationContent, at date: Date, now: Date) {
        content.interruptionLevel = .timeSensitive
        content.threadIdentifier = "session"
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSince(now)), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

/// While the app is open, the in-app chime plays instead of a banner.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }
}
