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

    func prepare() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        for name in ["bell-letdown", "bell-expression", "bell-done", "pip"] where players[name] == nil {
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
