import SwiftUI

/// The appearance resolved for the current colour scheme. Views read colours,
/// fonts and radii from here and never from literals.
struct Theme {
    let appearance: Appearance
    let palette: Appearance.Palette

    init(appearance: Appearance, scheme: ColorScheme) {
        self.appearance = appearance
        palette = scheme == .dark ? appearance.dark : appearance.light
    }

    var radius: CGFloat { appearance.cornerRadius }
    var progressEnd: Color {
        palette.accent
    }

    /// Decorative web surfaces fall back to the host's surface for a custom
    /// canvas; these are internal tokens, not additions to the public palette.
    private var defaultLightCanvas: Bool { palette.background == Appearance.Palette.light.background }
    var cardSurface: Color { palette.surface }
    var warmSurface: Color { palette.surface }
    /// A sunk tone for badges and empty steps (`--sunk`).
    var lilacBadge: Color {
        defaultLightCanvas ? Color(hex: 0xEDEDED) : palette.border
    }
    var lilacSurface: Color { palette.surface }
    /// Hairlines between rows and around quiet surfaces (`--line`).
    var lilacBorder: Color {
        defaultLightCanvas ? Color(hex: 0xE6E6E6) : palette.border
    }
    var coralHalo: Color { palette.accent.opacity(0.12) }
    /// Fine print and loader sub-lines (`--faint`).
    var faint: Color { defaultLightCanvas ? Color(hex: 0x8E8F90) : palette.textSecondary }
    /// The loader's soft olive, or the host's accent.
    var blob: Color { palette.accent == Appearance.Palette.light.accent ? Color(hex: 0x7C9A52) : palette.accent }
    /// A selected row or a positive badge (`--accent-soft` on the web flow).
    var accentSoft: Color { defaultLightCanvas ? Color(hex: 0xEEF3E6) : palette.accent.opacity(0.18) }
    /// The illustration wash behind hero art (`#F0F3EA`).
    var heroWash: Color { defaultLightCanvas ? Color(hex: 0xF0F3EA) : palette.surface }
    /// The blue used for preview outlines and the "Front of …" frame label.
    var info: Color { defaultLightCanvas ? Color(hex: 0x1A62D2) : Color(hex: 0x9DB9F2) }

    /// Body text at the web's sizes, scaling with Dynamic Type.
    func body(_ size: CGFloat = 16, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        font(appearance.fontFamily, defaultName: Self.bundledFontName(weight), size: size, weight: weight, style: style)
    }

    /// Headings: large and light, 25 for a screen title, as on the web.
    func heading(_ size: CGFloat = 25, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        font(appearance.headingFontFamily ?? appearance.fontFamily, defaultName: Self.bundledFontName(weight), size: size, weight: weight, style: style)
    }

    /// The bundled Figtree face for a weight.
    static func bundledFontName(_ weight: Font.Weight) -> String {
        if weight == .bold || weight == .heavy || weight == .black { return "IdentifiedFigtree-Bold" }
        if weight == .semibold { return "IdentifiedFigtree-SemiBold" }
        if weight == .medium { return "IdentifiedFigtree-Medium" }
        if weight == .light || weight == .thin || weight == .ultraLight { return "IdentifiedFigtree-Light" }
        return "IdentifiedFigtree-Regular"
    }

    private func font(_ family: String?, defaultName: String, size: CGFloat, weight: Font.Weight, style: Font.TextStyle) -> Font {
        guard let family else {
            _ = BundledFonts.register
            return .custom(defaultName, size: size, relativeTo: style)
        }
        return .custom(family, size: size, relativeTo: style).weight(weight)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme(appearance: Appearance(), scheme: .light)
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Resolves the appearance against the scheme the flow is shown in, and pins
/// the scheme when the host asked for one.
struct Themed: ViewModifier {
    let appearance: Appearance
    @Environment(\.colorScheme) private var systemScheme

    func body(content: Content) -> some View {
        let scheme: ColorScheme = switch appearance.colorScheme {
        case .system: systemScheme
        case .light: .light
        case .dark: .dark
        }
        content
            .environment(\.theme, Theme(appearance: appearance, scheme: scheme))
            .preferredColorScheme(appearance.colorScheme == .system ? nil : scheme)
            .tint(Theme(appearance: appearance, scheme: scheme).palette.accent)
    }
}
