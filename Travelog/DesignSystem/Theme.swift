import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: CGFloat(alpha)))
    }

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

/// Warm, paper-like surfaces with a calm travel-journal palette.
enum Theme {
    static let background = Color.adaptive(light: 0xFAF8F3, dark: 0x111614)
    static let surface = Color.adaptive(light: 0xFFFFFF, dark: 0x1B2220)
    static let surfaceAlt = Color.adaptive(light: 0xF1EDE4, dark: 0x232C29)
    static let textPrimary = Color.adaptive(light: 0x1D2528, dark: 0xF2EFE8)
    static let textSecondary = Color.adaptive(light: 0x5F6B6D, dark: 0xA7B0AD)
    static let separator = Color.adaptive(light: 0xE6E1D8, dark: 0x2C3532)
    static let primary = Color.adaptive(light: 0x2F7D74, dark: 0x6FBDB2)
    static let accent = Color.adaptive(light: 0xE28A5B, dark: 0xF0A078)
    static let success = Color.adaptive(light: 0x2F8A57, dark: 0x6BC08D)
    static let warning = Color.adaptive(light: 0xB7791F, dark: 0xE0AC55)
    static let danger = Color.adaptive(light: 0xC24C4C, dark: 0xF07878)

    /// A fixed deep teal that keeps white label text readable in both modes.
    static let buttonFill = Color(hex: 0x2F7D74)

    static let cardRadius: CGFloat = 16
    static let fieldRadius: CGFloat = 12
    static let sheetRadius: CGFloat = 20
    static let pagePadding: CGFloat = 16
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    static let storageKey = "appearanceMode"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum TripPalette: String, CaseIterable, Identifiable {
    case teal
    case sunset
    case ocean
    case forest
    case plum
    case coral

    var id: String { rawValue }

    var name: String {
        switch self {
        case .teal: return "松石绿"
        case .sunset: return "落日橘"
        case .ocean: return "海岸蓝"
        case .forest: return "森林绿"
        case .plum: return "暮山紫"
        case .coral: return "珊瑚粉"
        }
    }

    var colors: [Color] {
        switch self {
        case .teal:
            return [Color(hex: 0x1D5E58), Color(hex: 0x3F907F), Color(hex: 0x8CC7B4)]
        case .sunset:
            return [Color(hex: 0xB9573B), Color(hex: 0xDB8A5A), Color(hex: 0xF0BB82)]
        case .ocean:
            return [Color(hex: 0x1F4B70), Color(hex: 0x3B84A8), Color(hex: 0x8CC9D8)]
        case .forest:
            return [Color(hex: 0x234C38), Color(hex: 0x42785A), Color(hex: 0x9ABB8B)]
        case .plum:
            return [Color(hex: 0x49365B), Color(hex: 0x75558A), Color(hex: 0xBEA0C5)]
        case .coral:
            return [Color(hex: 0xA84656), Color(hex: 0xD2707A), Color(hex: 0xEFB1A3)]
        }
    }

    var symbol: String {
        switch self {
        case .teal: return "mountain.2.fill"
        case .sunset: return "sun.horizon.fill"
        case .ocean: return "water.waves"
        case .forest: return "leaf.fill"
        case .plum: return "moon.stars.fill"
        case .coral: return "sparkles"
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func palette(for token: String) -> TripPalette {
        TripPalette(rawValue: token) ?? .teal
    }
}

enum Haptics {
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsEnabled") as? Bool ?? true
    }

    static func light() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func selection() {
        guard isEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
