# Milk Run (iOS)

Native SwiftUI version of the Milk Run pumping timer (web app: `../milk-run`). Installed straight from Xcode onto one iPhone 16; not on the App Store or TestFlight.

## Why native
Step changes must alert her when the app is in the background or the phone is locked. The app schedules a local notification for every step boundary, and shows a Live Activity (Dynamic Island and Lock Screen).

## Structure
- `MilkRun/` app target. `SessionEngine.swift` is the timer (clock-date based, persisted to UserDefaults so it survives the app closing). `StepAlerts.swift` schedules notifications, `LiveActivity.swift` drives the Live Activity, `Chime.swift` plays in-app sounds. Views in `Views/`. Log stored with SwiftData (`LogEntry`).
- `MilkRunLiveActivity/` widget extension (Live Activity only for now; a home-screen widget would go here).
- `Shared/` compiled into both targets (`PumpMode`, colours, `PumpActivityAttributes`).
- `MilkRun/Sounds/*.caf` bell sounds, rendered from the web app's bell recipe.
- Project uses folder-synced groups: new files in these folders are picked up automatically.

## Build and test
- Simulator build: `xcodebuild -project MilkRun.xcodeproj -scheme MilkRun -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build build`
- Debug builds include a "Test (10 s steps)" session for checking alerts quickly. It is not in Release builds.
- Team `XQV2DS499B`, automatic signing. Bundle ID `com.kevinsimon.milkrun`. iOS 18 minimum.

## Constraints
- Session plans and tip wording must match the web app (`Recipes.swift`).
- CSV export columns must match the web app's export, so a future import works.
- Deleting the app erases the log. Export first.
