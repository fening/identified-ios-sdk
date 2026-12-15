#if os(iOS)
import IdentifiedCore
import SwiftUI
import UIKit

/// `FlowShell.tsx`: the lockup, a title and subtitle, scrolling content,
/// and a footer pinned above the home indicator.
struct FlowScaffold<Content: View, Footer: View>: View {
    var title: String?
    var subtitle: String?
    /// Position context for the heading when announced by VoiceOver.
    var step: FlowScreen?
    var compactTitle = false
    /// Consent hides the lockup, as the web's does.
    var showsLockup = true
    /// False hides the footer bar when a screen has nothing to put in it.
    var showsFooter = true
    var centersContent = false
    var onBack: (() -> Void)?
    var allowsBack = true
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer
    private var hasFooter = true

    @EnvironmentObject private var flow: FlowModel
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme

    init(title: String? = nil, subtitle: String? = nil, step: FlowScreen? = nil, compactTitle: Bool = false,
         showsLockup: Bool = true, showsFooter: Bool = true, centersContent: Bool = false,
         onBack: (() -> Void)? = nil, allowsBack: Bool = true,
         @ViewBuilder content: @escaping () -> Content, @ViewBuilder footer: @escaping () -> Footer) {
        self.title = title
        self.subtitle = subtitle
        self.step = step
        self.compactTitle = compactTitle
        self.showsLockup = showsLockup
        self.showsFooter = showsFooter
        self.centersContent = centersContent
        self.onBack = onBack
        self.allowsBack = allowsBack
        self.content = content
        self.footer = footer
    }

    var body: some View {
        VStack(spacing: 0) {
            FlowHeader(showsLockup: showsLockup, allowsBack: allowsBack, onBack: onBack)
            if centersContent {
                GeometryReader { geometry in
                    ScrollView { scrollContent.frame(minHeight: geometry.size.height) }
                }
            } else {
                ScrollView { scrollContent }
                    .scrollDismissesKeyboard(.interactively)
            }
            if hasFooter && showsFooter {
                // A plain white foot, as on the web: the pill sits on the page.
                VStack(spacing: 10, content: footer)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .background(theme.palette.background)
                    .accessibilityIdentifier("identified.flow.footer")
            }
        }
        .background(theme.palette.background.ignoresSafeArea())
    }

    private var scrollContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .font(theme.heading(compactTitle ? 21 : 25)).tracking(-0.1)
                    .foregroundStyle(theme.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityValue(position.map { StepLabel.text($0, copy: copy) } ?? "")
            }
            if let subtitle {
                // The web: 14.5px at leading-normal (21.75px lines), 12px under the title,
                // plus the 2px of half-leading CSS puts above and below the lines.
                BodyText(subtitle, secondary: true, size: 14.5).lineSpacing(4.5).padding(.top, 14).padding(.bottom, 2)
            }
            content().padding(.top, title == nil && subtitle == nil ? 0 : (compactTitle ? 16 : 20))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, compactTitle ? 12 : 16)
        .padding(.bottom, 24)
    }

    private var position: StepPosition? {
        guard let step, let session = flow.session else { return nil }
        return FlowRules.position(of: step, requiredDocuments: session.requiredDocuments, collectName: FlowRules.collectsName(session), requiredChecks: session.requiredChecks)
    }
}

extension FlowScaffold where Footer == EmptyView {
    init(title: String? = nil, subtitle: String? = nil, step: FlowScreen? = nil, compactTitle: Bool = false,
         centersContent: Bool = false,
         allowsBack: Bool = true, onBack: (() -> Void)? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, subtitle: subtitle, step: step, compactTitle: compactTitle,
                  centersContent: centersContent, onBack: onBack, allowsBack: allowsBack,
                  content: content, footer: { EmptyView() })
        hasFooter = false
    }
}

/// Raw SPM PNGs are decoded by URL rather than looked up as image-catalog
/// names. Retain the original colours inside the header's foreground style.
@MainActor
enum BrandMarkAsset {
    static let image: UIImage? = {
        guard let url = Bundle.module.url(forResource: "brand-mark", withExtension: "png") else { return nil }
        return UIImage(contentsOfFile: url.path)?.withRenderingMode(.alwaysOriginal)
    }()
}

/// The hosted header (`FlowShell` header): 16pt from the top, a 40pt row with
/// 20pt sides, the back arrow on the left and the business name with its
/// initial badge on the right. Like the web there is no close button.
struct FlowHeader: View {
    @Environment(\.verificationCopy) private var copy
    var showsLockup = true
    var allowsBack = true
    var onBack: (() -> Void)?
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme

    private var canGoBack: Bool {
        allowsBack && (onBack != nil || flow.path.last?.showsBack(pathDepth: flow.path.count) == true)
    }

    var body: some View {
        HStack(spacing: 0) {
            if canGoBack {
                Button {
                    if let onBack { onBack() } else if !flow.path.isEmpty { flow.path.removeLast() }
                } label: {
                    BackArrow()
                        .stroke(theme.palette.textPrimary, style: StrokeStyle(lineWidth: 2 * 22 / 24, lineCap: .round, lineJoin: .round))
                        .frame(width: 22, height: 22)
                        .frame(width: 40, height: 40).contentShape(Rectangle())
                }
                .accessibilityLabel(copy.string("camera.back"))
                // The arrow's ink starts at the header's 20pt edge.
                .padding(.leading, -9)
            }
            Spacer(minLength: 0)
            if showsLockup {
                if let name = flow.session?.branding?.displayName?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
                    TenantBadge(name: name, primaryColor: flow.session?.branding?.primaryColor,
                                logoURL: flow.session?.branding?.logoUrl.flatMap(URL.init(string:)))
                } else if theme.appearance.showsLockup {
                    HStack(spacing: 6) {
                        if let mark = BrandMarkAsset.image {
                            Image(uiImage: mark).renderingMode(.original)
                                .resizable().scaledToFit().frame(width: 16, height: 16)
                        }
                        Text(verbatim: "identified.cc").font(theme.body(13, weight: .medium))
                    }
                    .accessibilityHidden(true)
                }
            }
        }
        .frame(minHeight: 40)
        .buttonStyle(.plain)
        .foregroundStyle(theme.palette.textSecondary)
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .accessibilityIdentifier("identified.flow.header")
    }
}

/// The web's "M20 12H4m6-6-6 6 6 6" in a 24-unit box.
struct BackArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let u = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: 20 * u, y: 12 * u)); path.addLine(to: CGPoint(x: 4 * u, y: 12 * u))
        path.move(to: CGPoint(x: 10 * u, y: 6 * u)); path.addLine(to: CGPoint(x: 4 * u, y: 12 * u))
        path.addLine(to: CGPoint(x: 10 * u, y: 18 * u))
        return path
    }
}

/// The web `TenantBadge`: the name in 13pt, then the business's uploaded logo
/// on a 24pt rounded tile, or, with no logo or while it fails to load, a 24pt
/// disc with its initial.
struct TenantBadge: View {
    let name: String
    let primaryColor: String?
    var logoURL: URL? = nil
    @Environment(\.theme) private var theme

    private var tint: Color {
        guard var hex = primaryColor?.trimmingCharacters(in: .whitespaces), hex.hasPrefix("#") else { return Color(hex: 0xE8590C) }
        hex.removeFirst()
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return Color(hex: 0xE8590C) }
        return Color(hex: value)
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(name).font(theme.body(13, weight: .medium)).lineLimit(1)
            Group {
                if let logoURL {
                    AsyncImage(url: logoURL) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFit()
                                .frame(width: 24, height: 24)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(Color.black.opacity(0.1), lineWidth: 1))
                                .accessibilityIdentifier("identified.tenant.logo")
                        } else {
                            initial
                        }
                    }
                } else {
                    initial
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityIdentifier("identified.tenant.badge")
    }

    private var initial: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(Circle().fill(tint))
    }
}

#endif
