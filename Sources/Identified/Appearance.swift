import SwiftUI

/// How the verification flow looks. Every screen reads its colours, fonts and
/// corner radius from here; the defaults reproduce the hosted web flow: white
/// pages, light headings in Figtree and olive-green pill buttons.
///
/// The session's `branding.primary_color` is not applied, as on the web: this
/// is the only theming input.
public struct Appearance: Sendable {
    public struct Palette: Sendable {
        public var accent: Color
        /// Text and icons on an accent-filled button.
        public var onAccent: Color
        public var background: Color
        /// Cards and fields on the background.
        public var surface: Color
        public var textPrimary: Color
        public var textSecondary: Color
        public var border: Color
        public var error: Color
        public var success: Color
        public var warning: Color

        public init(
            accent: Color, onAccent: Color, background: Color, surface: Color,
            textPrimary: Color, textSecondary: Color, border: Color,
            error: Color, success: Color, warning: Color
        ) {
            self.accent = accent
            self.onAccent = onAccent
            self.background = background
            self.surface = surface
            self.textPrimary = textPrimary
            self.textSecondary = textSecondary
            self.border = border
            self.error = error
            self.success = success
            self.warning = warning
        }

        /// The hosted flow: a white page, tonal grey cards and one olive accent.
        public static let light = Palette(
            accent: Color(hex: 0x5B7A31), onAccent: .white, background: .white, surface: Color(hex: 0xF6F6F6),
            textPrimary: Color(hex: 0x1B1C18), textSecondary: Color(hex: 0x5F6061), border: Color(hex: 0xCACACA),
            error: Color(hex: 0xB3261E), success: Color(hex: 0x3B6E1F), warning: Color(hex: 0x855400)
        )

        /// Used only when a host opts into `.dark` or `.system`; the default
        /// appearance is light, as the hosted flow is.
        public static let dark = Palette(
            accent: Color(hex: 0xA9C47F), onAccent: Color(hex: 0x1B1C18), background: Color(hex: 0x121310), surface: Color(hex: 0x1E1F1B),
            textPrimary: Color(hex: 0xF2F2EE), textSecondary: Color(hex: 0xB4B5AE), border: Color(hex: 0x45463F),
            error: Color(hex: 0xF2B8B5), success: Color(hex: 0x9CCB7A), warning: Color(hex: 0xF0C06B)
        )
    }

    public enum ColorSchemePreference: Sendable {
        /// `system` follows the device. The default is `light`.
        case system, light, dark
    }

    public var light: Palette
    public var dark: Palette
    /// A font family for body text, registered by your app. `nil` is the system font.
    public var fontFamily: String?
    /// A font family for headings. `nil` uses `fontFamily`.
    public var headingFontFamily: String?
    /// Fields and cards. Buttons are always pills.
    public var cornerRadius: CGFloat
    /// Whether the identified.cc lockup appears in the flow's header.
    public var showsLockup: Bool
    public var colorScheme: ColorSchemePreference

    public init(
        light: Palette = .light,
        dark: Palette = .dark,
        fontFamily: String? = nil,
        headingFontFamily: String? = nil,
        cornerRadius: CGFloat = 8,
        showsLockup: Bool = true,
        colorScheme: ColorSchemePreference = .light
    ) {
        self.light = light
        self.dark = dark
        self.fontFamily = fontFamily
        self.headingFontFamily = headingFontFamily
        self.cornerRadius = cornerRadius
        self.showsLockup = showsLockup
        self.colorScheme = colorScheme
    }

    /// The default look with your accent colour in both schemes.
    public init(
        accent: Color,
        fontFamily: String? = nil,
        headingFontFamily: String? = nil,
        cornerRadius: CGFloat = 8,
        showsLockup: Bool = true,
        colorScheme: ColorSchemePreference = .light
    ) {
        var light = Palette.light
        var dark = Palette.dark
        light.accent = accent
        dark.accent = accent
        self.init(light: light, dark: dark, fontFamily: fontFamily, headingFontFamily: headingFontFamily,
                  cornerRadius: cornerRadius, showsLockup: showsLockup, colorScheme: colorScheme)
    }
}

extension Color {
    /// `0xRRGGBB` in sRGB.
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
