import SwiftUI
import Observation
import UIKit

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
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

enum AccentPreset: String, CaseIterable, Identifiable {
    case red, blue, green, purple, orange, yellow, pink, monochrome, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .red: return "Red"
        case .blue: return "Blue"
        case .green: return "Green"
        case .purple: return "Purple"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .pink: return "Pink"
        case .monochrome: return "Mono"
        case .custom: return "Custom"
        }
    }
    var hex: String? {
        switch self {
        case .red: return "#D71920"
        case .blue: return "#2979FF"
        case .green: return "#00A86B"
        case .purple: return "#8B5CF6"
        case .orange: return "#FF8C42"
        case .yellow: return "#E3B341"
        case .pink: return "#EC4899"
        case .monochrome, .custom: return nil
        }
    }
}

enum SwipeSensitivity: String, CaseIterable, Identifiable {
    case low, normal, high
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    /// Fraction of card width the drag must travel.
    var distanceFraction: CGFloat {
        switch self {
        case .low: return 0.38
        case .normal: return 0.27
        case .high: return 0.17
        }
    }
    /// Flick speed (points per second) that commits a swipe regardless of distance.
    var velocity: CGFloat {
        switch self {
        case .low: return 1500
        case .normal: return 1000
        case .high: return 650
        }
    }
}

enum DisplayFont: String, CaseIterable, Identifiable {
    case standard, rounded, serif, mono
    var id: String { rawValue }
    var label: String {
        switch self {
        case .standard: return "Default"
        case .rounded: return "Rounded"
        case .serif: return "Serif"
        case .mono: return "Mono"
        }
    }
    var design: Font.Design {
        switch self {
        case .standard: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .mono: return .monospaced
        }
    }
}

/// App preferences, saved in UserDefaults on this device.
@MainActor
@Observable
final class SettingsStore {
    @ObservationIgnored private let defaults = UserDefaults.standard

    var themeMode: ThemeMode { didSet { save(themeMode.rawValue, "themeMode") } }
    var pitchBlack: Bool { didSet { save(pitchBlack, "pitchBlack") } }
    var accentPreset: AccentPreset { didSet { save(accentPreset.rawValue, "accentPreset") } }
    var customAccentHex: String { didSet { save(customAccentHex, "customAccentHex") } }
    var displayFont: DisplayFont { didSet { save(displayFont.rawValue, "displayFont") } }
    var hapticsEnabled: Bool { didSet { save(hapticsEnabled, "hapticsEnabled") } }
    var swipeSensitivity: SwipeSensitivity { didSet { save(swipeSensitivity.rawValue, "swipeSensitivity") } }
    var swipeIndicatorEnabled: Bool { didSet { save(swipeIndicatorEnabled, "swipeIndicatorEnabled") } }
    var showMediaInfo: Bool { didSet { save(showMediaInfo, "showMediaInfo") } }
    var defaultFilter: MediaFilter { didSet { save(defaultFilter.rawValue, "defaultFilter") } }
    var defaultSort: MediaSort { didSet { save(defaultSort.rawValue, "defaultSort") } }
    var includeVideos: Bool { didSet { save(includeVideos, "includeVideos") } }
    var includeScreenshots: Bool { didSet { save(includeScreenshots, "includeScreenshots") } }
    var onboardingCompleted: Bool { didSet { save(onboardingCompleted, "onboardingCompleted") } }

    init() {
        let d = UserDefaults.standard
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            d.object(forKey: key) == nil ? fallback : d.bool(forKey: key)
        }
        themeMode = ThemeMode(rawValue: d.string(forKey: "themeMode") ?? "") ?? .system
        pitchBlack = bool("pitchBlack", false)
        accentPreset = AccentPreset(rawValue: d.string(forKey: "accentPreset") ?? "") ?? .red
        customAccentHex = d.string(forKey: "customAccentHex") ?? "#D71920"
        displayFont = DisplayFont(rawValue: d.string(forKey: "displayFont") ?? "") ?? .rounded
        hapticsEnabled = bool("hapticsEnabled", true)
        swipeSensitivity = SwipeSensitivity(rawValue: d.string(forKey: "swipeSensitivity") ?? "") ?? .normal
        swipeIndicatorEnabled = bool("swipeIndicatorEnabled", true)
        showMediaInfo = bool("showMediaInfo", true)
        let storedFilter = MediaFilter(rawValue: d.string(forKey: "defaultFilter") ?? "") ?? .all
        defaultFilter = storedFilter == .album ? .all : storedFilter
        defaultSort = MediaSort(rawValue: d.string(forKey: "defaultSort") ?? "") ?? .newestFirst
        includeVideos = bool("includeVideos", true)
        includeScreenshots = bool("includeScreenshots", true)
        onboardingCompleted = bool("onboardingCompleted", false)
    }

    func accentColor(for scheme: ColorScheme) -> Color {
        switch accentPreset {
        case .monochrome:
            return scheme == .dark ? .white : Color(white: 0.07)
        case .custom:
            return Color(hex: customAccentHex) ?? Color(hex: "#D71920")!
        default:
            return Color(hex: accentPreset.hex ?? "#D71920") ?? .red
        }
    }

    func background(for scheme: ColorScheme) -> Color {
        if scheme == .dark && pitchBlack { return .black }
        return Color(uiColor: .systemGroupedBackground)
    }

    func cardBackground(for scheme: ColorScheme) -> Color {
        if scheme == .dark && pitchBlack { return Color(white: 0.08) }
        return Color(uiColor: .secondarySystemGroupedBackground)
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }
}
