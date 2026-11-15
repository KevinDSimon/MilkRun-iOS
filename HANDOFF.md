# Handoff: Milk Run iOS

## Current goal
Make the Live Activity show the correct step while the phone is locked.

## Done
- Feedback round 1 (committed 6aa8eb6): step alerts 5 s early ("Next: …"), last-session line, removed alerts note.
- Round 2 (not committed yet):
  - App stays awake during a running session: background audio mode (`MilkRun-Info.plist`) plus a zero-volume looping player (`Chime.keepAwake`), restarted after phone calls/Siri. Stops when paused or finished.
  - Because the app keeps running, the engine moves the Live Activity to each new step on time, even when locked.
  - In-app chimes stay quiet in the background (`SessionEngine.inBackground`); the alerts sound instead.
  - Live Activity carries a `sessionID`; a card left over from an earlier session is ended and replaced, so the title and step bar match the current recipe.

## Decisions
- Background audio is the only way to update the Live Activity without a push server. Fine for an Xcode install; App Review would likely reject it.
- 5 s early alert kept; the Live Activity now switches at the actual change.

## Verified (simulator, iPhone 17)
Build passes. Test session in background/locked: Lock Screen card advanced to "Expression · Cycle 46 · Step 5 of 5" on its own.

## Not verified yet
On her iPhone: a full session locked, battery use, music playing alongside, a phone call mid-session.

## Next action
Install from Xcode on her iPhone and run a real session with the phone locked.
