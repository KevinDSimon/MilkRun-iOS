import SwiftData
import SwiftUI
import UserNotifications

@main
struct MilkRunApp: App {
    @State private var engine = SessionEngine()
    @Environment(\.scenePhase) private var scenePhase
    // Kept for the app's lifetime (the notification center holds it weakly).
    private static let notificationDelegate = NotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = Self.notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(engine)
        }
        .modelContainer(for: LogEntry.self)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { engine.appBecameActive() }
            if phase == .background { engine.appEnteredBackground() }
        }
    }
}
