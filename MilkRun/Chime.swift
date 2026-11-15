import AVFoundation
import UIKit

/// In-app bell sounds and haptics, played while the app is on screen.
/// Uses the playback audio category so chimes sound even with the ring switch on silent,
/// mixing with anything else she's listening to.
@MainActor
final class Chime {
    private var players: [String: AVAudioPlayer] = [:]
    private let haptic = UINotificationFeedbackGenerator()
    private let tap = UIImpactFeedbackGenerator(style: .light)
    /// Plays a sound at zero volume on a loop while a session runs. iOS keeps an
    /// app that is playing audio awake in the background, so the engine can move
    /// the Live Activity to each new step with the phone locked.
    private var keepAwakePlayer: AVAudioPlayer?
    private var interruptionObserver: NSObjectProtocol?

    func keepAwake(_ on: Bool) {
        if on {
            if keepAwakePlayer == nil {
                prepare()
                guard let url = Bundle.main.url(forResource: "pip", withExtension: "caf"),
                      let p = try? AVAudioPlayer(contentsOf: url) else { return }
                p.volume = 0
                p.numberOfLoops = -1
                keepAwakePlayer = p
                // A phone call or Siri stops playback; start again when it's over.
                interruptionObserver = NotificationCenter.default.addObserver(
                    forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
                ) { [weak self] note in
                    let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                        .flatMap(AVAudioSession.InterruptionType.init)
                    guard type == .ended else { return }
                    MainActor.assumeIsolated { self?.resumeKeepAwake() }
                }
            }
            resumeKeepAwake()
        } else if let p = keepAwakePlayer {
            p.stop()
            keepAwakePlayer = nil
            if let o = interruptionObserver { NotificationCenter.default.removeObserver(o) }
            interruptionObserver = nil
        }
    }

    private func resumeKeepAwake() {
        guard let p = keepAwakePlayer, !p.isPlaying else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        p.play()
    }

    func prepare() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        for name in ["bell-letdown", "bell-expression", "bell-rest", "bell-done", "pip"] where players[name] == nil {
            if let url = Bundle.main.url(forResource: name, withExtension: "caf"),
               let p = try? AVAudioPlayer(contentsOf: url) {
                p.prepareToPlay()
                players[name] = p
            }
        }
        haptic.prepare()
    }

    func step(_ mode: PumpMode, sound: Bool) {
        haptic.notificationOccurred(.warning)
        if sound { play("bell-\(mode.rawValue)") }
    }

    func done(sound: Bool) {
        haptic.notificationOccurred(.success)
        if sound { play("bell-done") }
    }

    func pip(sound: Bool) {
        tap.impactOccurred()
        if sound { play("pip") }
    }

    private func play(_ name: String) {
        if players.isEmpty { prepare() }
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let p = players[name] else { return }
        p.currentTime = 0
        p.play()
    }
}
