import SwiftUI
import SwiftTerm
import UIKit

enum TerminalFont {
    static let storageKey = "terminal.fontSize"
    static let minimum = 1.0
    static let maximum = 24.0
    static let fallback = 8.0

    static func clamped(_ value: Double) -> Double {
        min(max(value, minimum), maximum)
    }
}

enum TerminalFontFamily: String, CaseIterable, Identifiable {
    case system
    case mesloLGSNF
    case jetbrainsMonoNF
    case hackNF

    static let storageKey = "terminal.fontFamily"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system:
            return String(localized: "System Mono")
        case .mesloLGSNF:
            return "MesloLGS NF"
        case .jetbrainsMonoNF:
            return "JetBrainsMono NF"
        case .hackNF:
            return "Hack NF"
        }
    }

    var postScriptName: String? {
        switch self {
        case .system:
            return nil
        case .mesloLGSNF:
            return "MesloLGS-NF-Regular"
        case .jetbrainsMonoNF:
            return "JetBrainsMonoNFM-Regular"
        case .hackNF:
            return "HackNFM-Regular"
        }
    }

    func font(size: CGFloat) -> UIFont {
        let clampedSize = max(size, CGFloat(TerminalFont.minimum))
        if let postScriptName, let custom = UIFont(name: postScriptName, size: clampedSize) {
            return custom
        }
        return .monospacedSystemFont(ofSize: clampedSize, weight: .regular)
    }

    static func resolved(id: String) -> TerminalFontFamily {
        TerminalFontFamily(rawValue: id) ?? .system
    }
}

struct TerminalTheme: Identifiable, Equatable {
    static let storageKey = "terminal.theme"

    let id: String
    let name: String
    let isSystem: Bool
    let isDark: Bool
    let background: UIColor
    let foreground: UIColor
    let cursor: UIColor
    let ansiColors: [SwiftTerm.Color]
    let previewPalette: [SwiftUI.Color]

    static func resolved(id: String) -> TerminalTheme {
        all.first { $0.id == id } ?? .system
    }

    static let all: [TerminalTheme] = [
        .system,
        .oneDark,
        .catppuccinMocha,
        .tokyoNight,
        .dracula,
        .gruvboxDark,
        .catppuccinLatte,
        .solarizedLight,
    ]

    static let system = TerminalTheme(
        id: "system",
        name: String(localized: "System"),
        isSystem: true,
        isDark: false,
        background: .secondarySystemGroupedBackground,
        foreground: .label,
        cursor: .label,
        ansiColors: defaultAnsiPalette,
        previewPalette: [
            SwiftUI.Color(.secondarySystemGroupedBackground),
            SwiftUI.Color(.label),
            .blue,
            .green,
            .orange,
        ]
    )

    static let oneDark = makeTheme(
        id: "one-dark",
        name: "One Dark",
        isDark: true,
        background: 0x282C34,
        foreground: 0xABB2BF,
        cursor: 0x528BFF,
        ansi: [
            0x282C34, 0xE06C75, 0x98C379, 0xE5C07B, 0x61AFEF, 0xC678DD, 0x56B6C2, 0xABB2BF,
            0x5C6370, 0xE06C75, 0x98C379, 0xE5C07B, 0x61AFEF, 0xC678DD, 0x56B6C2, 0xFFFFFF,
        ]
    )

    static let catppuccinMocha = makeTheme(
        id: "catppuccin-mocha",
        name: "Catppuccin Mocha",
        isDark: true,
        background: 0x1E1E2E,
        foreground: 0xCDD6F4,
        cursor: 0xF5E0DC,
        ansi: [
            0x45475A, 0xF38BA8, 0xA6E3A1, 0xF9E2AF, 0x89B4FA, 0xF5C2E7, 0x94E2D5, 0xBAC2DE,
            0x585B70, 0xF38BA8, 0xA6E3A1, 0xF9E2AF, 0x89B4FA, 0xF5C2E7, 0x94E2D5, 0xA6ADC8,
        ]
    )

    static let tokyoNight = makeTheme(
        id: "tokyo-night",
        name: "Tokyo Night",
        isDark: true,
        background: 0x1A1B26,
        foreground: 0xC0CAF5,
        cursor: 0xC0CAF5,
        ansi: [
            0x15161E, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xA9B1D6,
            0x414868, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xC0CAF5,
        ]
    )

    static let dracula = makeTheme(
        id: "dracula",
        name: "Dracula",
        isDark: true,
        background: 0x282A36,
        foreground: 0xF8F8F2,
        cursor: 0xF8F8F2,
        ansi: [
            0x21222C, 0xFF5555, 0x50FA7B, 0xF1FA8C, 0xBD93F9, 0xFF79C6, 0x8BE9FD, 0xF8F8F2,
            0x6272A4, 0xFF6E6E, 0x69FF94, 0xFFFFA5, 0xD6ACFF, 0xFF92DF, 0xA4FFFF, 0xFFFFFF,
        ]
    )

    static let gruvboxDark = makeTheme(
        id: "gruvbox-dark",
        name: "Gruvbox Dark",
        isDark: true,
        background: 0x282828,
        foreground: 0xEBDBB2,
        cursor: 0xEBDBB2,
        ansi: [
            0x282828, 0xCC241D, 0x98971A, 0xD79921, 0x458588, 0xB16286, 0x689D6A, 0xA89984,
            0x928374, 0xFB4934, 0xB8BB26, 0xFABD2F, 0x83A598, 0xD3869B, 0x8EC07C, 0xEBDBB2,
        ]
    )

    static let catppuccinLatte = makeTheme(
        id: "catppuccin-latte",
        name: "Catppuccin Latte",
        isDark: false,
        background: 0xEFF1F5,
        foreground: 0x4C4F69,
        cursor: 0xDC8A78,
        ansi: [
            0x5C5F77, 0xD20F39, 0x40A02B, 0xDF8E1D, 0x1E66F5, 0xEA76CB, 0x179299, 0xACB0BE,
            0x6C6F85, 0xD20F39, 0x40A02B, 0xDF8E1D, 0x1E66F5, 0xEA76CB, 0x179299, 0xBCC0CC,
        ]
    )

    static let solarizedLight = makeTheme(
        id: "solarized-light",
        name: "Solarized Light",
        isDark: false,
        background: 0xFDF6E3,
        foreground: 0x657B83,
        cursor: 0x657B83,
        ansi: [
            0x073642, 0xDC322F, 0x859900, 0xB58900, 0x268BD2, 0xD33682, 0x2AA198, 0xEEE8D5,
            0x002B36, 0xCB4B16, 0x586E75, 0x657B83, 0x839496, 0x6C71C4, 0x93A1A1, 0xFDF6E3,
        ]
    )

    private static let defaultAnsiPalette: [SwiftTerm.Color] = [
        0x2E3436, 0xCC0000, 0x4E9A06, 0xC4A000, 0x3465A4, 0x75507B, 0x06989A, 0xD3D7CF,
        0x555753, 0xEF2929, 0x8AE234, 0xFCE94F, 0x729FCF, 0xAD7FA8, 0x34E2E2, 0xEEEEEC,
    ].map(swiftTermColor(hex:))

    /// High-contrast ANSI palette for light-mode System theme so bright yellow/green/cyan remain legible.
    private static let lightSystemAnsiPalette: [SwiftTerm.Color] = [
        0x1F2328, 0xCF222E, 0x1A7F37, 0x9A6700, 0x0969DA, 0x8250DF, 0x1B7C83, 0x6E7781,
        0x57606A, 0xA40E26, 0x116329, 0x7D4E00, 0x0550AE, 0x6639BA, 0x136067, 0x24292F,
    ].map(swiftTermColor(hex:))

    func resolvedBackground(for colorScheme: ColorScheme) -> UIColor {
        guard isSystem else { return background }
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        return background.resolvedColor(with: traits)
    }

    func resolvedForeground(for colorScheme: ColorScheme) -> UIColor {
        guard isSystem else { return foreground }
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        return foreground.resolvedColor(with: traits)
    }

    func resolvedCursor(for colorScheme: ColorScheme) -> UIColor {
        guard isSystem else { return cursor }
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        return cursor.resolvedColor(with: traits)
    }

    func resolvedAnsiColors(for colorScheme: ColorScheme) -> [SwiftTerm.Color] {
        if isSystem && colorScheme == .light {
            return Self.lightSystemAnsiPalette
        }
        return ansiColors
    }

    func resolvedKeyboardAppearance(for colorScheme: ColorScheme) -> UIKeyboardAppearance {
        if isSystem {
            return colorScheme == .dark ? .dark : .light
        }
        return isDark ? .dark : .light
    }

    private static func makeTheme(
        id: String,
        name: String,
        isDark: Bool,
        background: UInt32,
        foreground: UInt32,
        cursor: UInt32,
        ansi: [UInt32]
    ) -> TerminalTheme {
        precondition(ansi.count == 16, "TerminalTheme requires 16 ANSI colors")
        return TerminalTheme(
            id: id,
            name: name,
            isSystem: false,
            isDark: isDark,
            background: uiColor(hex: background),
            foreground: uiColor(hex: foreground),
            cursor: uiColor(hex: cursor),
            ansiColors: ansi.map(swiftTermColor(hex:)),
            previewPalette: [
                swiftUIColor(hex: background),
                swiftUIColor(hex: foreground),
                swiftUIColor(hex: ansi[4]),
                swiftUIColor(hex: ansi[2]),
                swiftUIColor(hex: ansi[1]),
            ]
        )
    }

    private static func rgbComponents(_ hex: UInt32) -> (r: UInt16, g: UInt16, b: UInt16) {
        (
            r: UInt16((hex >> 16) & 0xFF),
            g: UInt16((hex >> 8) & 0xFF),
            b: UInt16(hex & 0xFF)
        )
    }

    private static func uiColor(hex: UInt32) -> UIColor {
        let (r, g, b) = rgbComponents(hex)
        return UIColor(red: CGFloat(r) / 255.0, green: CGFloat(g) / 255.0, blue: CGFloat(b) / 255.0, alpha: 1.0)
    }

    private static func swiftUIColor(hex: UInt32) -> SwiftUI.Color {
        let (r, g, b) = rgbComponents(hex)
        return SwiftUI.Color(red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0)
    }

    private static func swiftTermColor(hex: UInt32) -> SwiftTerm.Color {
        let (r, g, b) = rgbComponents(hex)
        return SwiftTerm.Color(red: r * 257, green: g * 257, blue: b * 257)
    }
}
