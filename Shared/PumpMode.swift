import SwiftUI

/// The two Spectra modes, plus rest (pump off) for power pumping.
/// Letdown is the fast "massage" mode (cycle fixed at 70).
enum PumpMode: String, Codable, Hashable {
    case letdown
    case expression
    case rest

    var name: String {
        switch self {
        case .letdown: "Letdown"
        case .expression: "Expression"
        case .rest: "Rest"
        }
    }

    /// SF Symbol shown next to the mode name.
    var symbol: String {
        switch self {
        case .letdown: "water.waves"
        case .expression: "drop.fill"
        case .rest: "pause.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .letdown: .letdown
        case .expression: .expression
        case .rest: .rest
        }
    }

    var softColor: Color {
        switch self {
        case .letdown: .letdownSoft
        case .expression: .expressionSoft
        case .rest: .restSoft
        }
    }
}

// Colours carried over from the web app, with light and dark variants.
extension Color {
    static let letdown = Color(light: 0xC4577A, dark: 0xE58AA8)
    static let expression = Color(light: 0x2F6FAE, dark: 0x7FB2E5)
    static let letdownSoft = Color(light: 0xF6E3EA, dark: 0x3A2230)
    static let expressionSoft = Color(light: 0xDFEAF6, dark: 0x1B2D42)
    static let rest = Color(light: 0x8A6D3B, dark: 0xD6B47A)
    static let restSoft = Color(light: 0xF1E9DA, dark: 0x33291B)

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}
