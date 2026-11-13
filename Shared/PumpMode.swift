import SwiftUI

/// The two Spectra modes. Letdown is the fast "massage" mode (cycle fixed at 70).
enum PumpMode: String, Codable, Hashable {
    case letdown
    case expression

    var name: String {
        switch self {
        case .letdown: "Letdown"
        case .expression: "Expression"
        }
    }

    /// SF Symbol shown next to the mode name.
    var symbol: String {
        switch self {
        case .letdown: "water.waves"
        case .expression: "drop.fill"
        }
    }

    var color: Color {
        switch self {
        case .letdown: .letdown
        case .expression: .expression
        }
    }

    var softColor: Color {
        switch self {
        case .letdown: .letdownSoft
        case .expression: .expressionSoft
        }
    }
}

// Colours carried over from the web app, with light and dark variants.
extension Color {
    static let letdown = Color(light: 0xC4577A, dark: 0xE58AA8)
    static let expression = Color(light: 0x2F6FAE, dark: 0x7FB2E5)
    static let letdownSoft = Color(light: 0xF6E3EA, dark: 0x3A2230)
    static let expressionSoft = Color(light: 0xDFEAF6, dark: 0x1B2D42)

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
