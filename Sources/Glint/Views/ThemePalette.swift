import AppKit
import GlintCore
import SwiftUI

/// Color palette resolved from an `AppTheme` for SwiftUI and AppKit chrome.
struct ThemePalette {
    let theme: AppTheme
    let canvasBackground: Color
    let windowNSColor: NSColor
    let primaryText: Color
    let secondaryText: Color
    let mutedText: Color
    let accent: Color
    let accentForeground: Color
    let surfaceFill: Color
    let surfaceHover: Color
    let borderStroke: Color
    let badgeBackground: Color
    let colorScheme: ColorScheme

    static func palette(for theme: AppTheme) -> ThemePalette {
        switch theme {
        case .obsidian:
            return ThemePalette(
                theme: theme,
                canvasBackground: Color(red: 0.055, green: 0.062, blue: 0.095),
                windowNSColor: NSColor(red: 0.055, green: 0.062, blue: 0.095, alpha: 1.0),
                primaryText: .white,
                secondaryText: .white.opacity(0.68),
                mutedText: .white.opacity(0.45),
                accent: Color(red: 0.22, green: 0.74, blue: 0.97),
                accentForeground: .black.opacity(0.92),
                surfaceFill: .white.opacity(0.07),
                surfaceHover: .white.opacity(0.12),
                borderStroke: .white.opacity(0.14),
                badgeBackground: .black.opacity(0.65),
                colorScheme: .dark
            )
        case .oledBlack:
            return ThemePalette(
                theme: theme,
                canvasBackground: .black,
                windowNSColor: .black,
                primaryText: .white,
                secondaryText: .white.opacity(0.65),
                mutedText: .white.opacity(0.42),
                accent: Color(red: 0.45, green: 0.85, blue: 1.0),
                accentForeground: .black,
                surfaceFill: .white.opacity(0.08),
                surfaceHover: .white.opacity(0.14),
                borderStroke: .white.opacity(0.16),
                badgeBackground: .black.opacity(0.8),
                colorScheme: .dark
            )
        case .daylight:
            return ThemePalette(
                theme: theme,
                canvasBackground: Color(red: 0.955, green: 0.962, blue: 0.980),
                windowNSColor: NSColor(red: 0.955, green: 0.962, blue: 0.980, alpha: 1.0),
                primaryText: Color(red: 0.09, green: 0.11, blue: 0.16),
                secondaryText: Color(red: 0.28, green: 0.32, blue: 0.40),
                mutedText: Color(red: 0.46, green: 0.50, blue: 0.58),
                accent: Color(red: 0.02, green: 0.52, blue: 0.78),
                accentForeground: .white,
                surfaceFill: .black.opacity(0.05),
                surfaceHover: .black.opacity(0.09),
                borderStroke: .black.opacity(0.12),
                badgeBackground: .black.opacity(0.72),
                colorScheme: .light
            )
        case .nordic:
            return ThemePalette(
                theme: theme,
                canvasBackground: Color(red: 0.118, green: 0.141, blue: 0.188),
                windowNSColor: NSColor(red: 0.118, green: 0.141, blue: 0.188, alpha: 1.0),
                primaryText: Color(red: 0.925, green: 0.937, blue: 0.957),
                secondaryText: Color(red: 0.74, green: 0.79, blue: 0.86),
                mutedText: Color(red: 0.54, green: 0.60, blue: 0.70),
                accent: Color(red: 0.533, green: 0.753, blue: 0.816),
                accentForeground: Color(red: 0.10, green: 0.12, blue: 0.16),
                surfaceFill: Color(red: 0.23, green: 0.26, blue: 0.33).opacity(0.45),
                surfaceHover: Color(red: 0.28, green: 0.32, blue: 0.40).opacity(0.6),
                borderStroke: Color(red: 0.53, green: 0.75, blue: 0.82).opacity(0.22),
                badgeBackground: Color(red: 0.11, green: 0.14, blue: 0.19).opacity(0.8),
                colorScheme: .dark
            )
        }
    }
}
