# Handoff: Milk Run iOS

## Current goal
Live Activity moves to the next step on its own while the app is asleep. Confirm it on her iPhone.

## Done (not committed yet)
- Self-advancing Live Activity: the card carries the step plan and each step's start time. Every step is drawn stacked, and each copy shows only during its own window, switched by system progress-bar timers (`EachStep`, `TimeWindow`, `progressMask` in `MilkRunLiveActivity/LiveActivityView.swift`). The app sends a new schedule on start, pause, resume, skip and +1 min (`MilkRun/LiveActivity.swift`).
- The card carries every remaining step, so a whole power pump advances with the app asleep. To fit iOS's ~2 MB card limit: one mask per piece per step (both switches in one mask), the step's mode, settings, countdown, step number and Next line are one piece, the session timer is drawn once, and the step bar is one mask over the whole session (segments sized by step length). Timers use the iOS 18 timer format, which is stored smaller.
- Layout change: "Step 4 of 10" with "43:36 left" on the right, then Next, then the bar at the bottom.
- Dynamic Island compact shows cycle ("C54") instead of vacuum.
- Log: Save works only once (duplicate rows came from repeated taps). "Per session, past 7 days" leaves out power pumps, like Trends.

## Decisions
- No push server. AlarmKit and scheduled Live Activity starts don't fit multi-step plans.
- iOS rejects cards over about 2 MB (`archiveTooLarge`). A 10-step power pump from step 1 is about 1.5 MB in the simulator. See the CLAUDE.md constraint.

## Verified (simulator, iPhone 17)
With the app process frozen (like iOS suspending it), the island and Lock Screen advanced through every step to "Session done". No ghosting. Pause holds the time. Skips and +1 min carry over. Triple-tapping Save logs once.

## Not verified
On her iPhone: a real locked session with music or video playing, card size on the device, and battery use.

## Next action
Install from Xcode. Run the Debug "Test (10 s steps)" session and lock the phone, then run a real session while playing a video in another app.

Her existing log still has 3 duplicate rows on Nov 17 (two extra at 7:00 PM, one extra at 12:06 AM). She is deleting those by hand.
