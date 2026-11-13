# Milk Run for iPhone

A pumping session timer for Spectra S1/S2 pumps. Pick a 15, 20, 25 or 30 minute session and it walks through each step. Each step change rings and shows an alert, even when you're in another app or the phone is locked. The countdown also shows in the Dynamic Island and on the Lock Screen.

## Install on her iPhone
1. Plug the iPhone into the Mac and unlock it. Tap **Trust** if asked.
2. Open `MilkRun.xcodeproj` in Xcode.
3. At the top of the window, pick her iPhone as the run destination.
4. Press **Run** (▶). The first time:
   - On the iPhone, turn on **Settings → Privacy & Security → Developer Mode** and restart when asked.
   - If the app won't open, go to **Settings → General → VPN & Device Management**, tap your developer name and tap **Trust**.
5. On first Start, allow notifications.

The install keeps working for a year (paid developer account). Re-run from Xcode to update it; the log is kept.

## Good to know
- With the ring switch on silent, alerts vibrate but don't ring. Inside the app the chime plays either way.
- The log is stored on the phone only. Use the share button on the home screen to export a CSV now and then. Deleting the app erases the log.
- Session plans follow the PumpingMamas Spectra cheat sheet.
