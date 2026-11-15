import Foundation

/// The most recent logged session, handed from the app to the home-screen widget.
struct LastSession: Codable, Equatable {
    var startedAt: Date
    var minutes: Int
    var ounces: Double
}

/// Storage both the app and the widget can read, through the App Group.
enum SharedStore {
    static let appGroup = "group.com.kevinsimon.milkrun"
    private static let lastSessionKey = "lastSession"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static var lastSession: LastSession? {
        get {
            guard let data = defaults?.data(forKey: lastSessionKey) else { return nil }
            return try? JSONDecoder().decode(LastSession.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                defaults?.set(data, forKey: lastSessionKey)
            } else {
                defaults?.removeObject(forKey: lastSessionKey)
            }
        }
    }
}

/// Links the widget opens: `milkrun://session/20` and `milkrun://log`.
enum DeepLink {
    static let scheme = "milkrun"
    static func session(_ minutes: Int) -> URL { URL(string: "\(scheme)://session/\(minutes)")! }
    static let log = URL(string: "\(scheme)://log")!
}
