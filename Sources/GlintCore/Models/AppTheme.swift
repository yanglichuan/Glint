import Foundation

/// Visual theme options for Glint, persisted across launches.
public enum AppTheme: String, CaseIterable, Sendable, Hashable, Identifiable {
    case obsidian
    case oledBlack
    case daylight
    case nordic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .obsidian: return "Obsidian"
        case .oledBlack: return "OLED Black"
        case .daylight: return "Daylight"
        case .nordic: return "Nordic"
        }
    }

    public var symbolName: String {
        switch self {
        case .obsidian: return "moon.stars.fill"
        case .oledBlack: return "circle.lefthalf.filled"
        case .daylight: return "sun.max.fill"
        case .nordic: return "snowflake"
        }
    }

    public var isLight: Bool {
        self == .daylight
    }

    /// Returns the next theme in cycle order.
    public var next: AppTheme {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .obsidian }
        return all[(idx + 1) % all.count]
    }
}
