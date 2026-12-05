#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `Consent.tsx`. Records consent with exactly the session's scopes, then
/// creates the case.
struct ConsentView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @State private var agreed = false
    @State private var recognizeInstallation = false
    @State private var allowMonitoring = false
    @State private var busy = false
    @State private var error: String?
    @State private var showsTerms = false
    @State private var showsPrivacyDetails = false

    var body: some View {
        if let session = flow.session {
            FlowScaffold(title: copy.string("consent.title"),
                         subtitle: copy.string("consent.subtitle"), allowsBack: !busy) {
                VStack(spacing: 16) {
                    summary(session)
                    if FlowRouting.consentScopes(session).contains("background") { sources(session) }
                    // The web's <details> summary: label, then its own drawn chevron at the
                    // far end, turned over when open (not SwiftUI's right-pointing disclosure).
                    VStack(spacing: 0) {
                        Button { withAnimation(.easeOut(duration: 0.15)) { showsPrivacyDetails.toggle() } } label: {
                            HStack {
                                Text(copy.string("consent.summary.details"))
                                    .font(theme.body(14, weight: .semibold))
                                Spacer(minLength: 8)
                                DisclosureChevron(open: showsPrivacyDetails, size: 16)
                            }
                            .foregroundStyle(theme.palette.accent)
                            .padding(.horizontal, 4).padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(copy.string(showsPrivacyDetails ? "capture.tips.expanded" : "capture.tips.collapsed"))
                        if showsPrivacyDetails {
                            VStack(spacing: 12) {
                                ForEach(ConsentContent.sections(session, copy: copy)) { ConsentCard(section: $0) }
                            }
                            .padding(.top, 12)
                        }
                    }
                    // Optional choices: a checkbox on a tonal card, as on the web.
                    if session.watchlistMonitoringOffered == true && session.watchlistMonitoringEnrolled != true {
                        option(copy.string("monitoring.allow"), copy.string("monitoring.explainer"), isOn: $allowMonitoring)
                            .accessibilityIdentifier("identified-monitoring-opt-in")
                    }
                    if session.appInstallationSignalScope != nil {
                        option(copy.string("installation.opt_in"), copy.string("installation.explainer"), isOn: $recognizeInstallation)
                            .accessibilityIdentifier("identified-installation-opt-in")
                    }
                    agreement(session)
                    if let error { ErrorText(message: error) }
                }
            } footer: {
                PrimaryButton(title: copy.string("consent.button"), busyTitle: copy.string("consent.button_busy"), busy: busy, enabled: agreed) {
                    Task { await agree() }
                }
                SecondaryButton(title: copy.string("consent.cancel"), enabled: !busy) {
                    if !flow.path.isEmpty { flow.path.removeLast() }
                }
            }
            // A sheet does not reliably inherit environment objects on iOS 16.
            .sheet(isPresented: $showsTerms) {
                TermsView()
                    .environmentObject(flow)
                    .environment(\.theme, theme)
                    .environment(\.verificationCopy, copy)
            }
        }
    }

    private func summary(_ session: HostedSession) -> some View {
        let rows = ConsentContent.summary(session, copy: copy)
        return VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                if index != 0 { theme.palette.background.frame(height: 1) }
                HStack(spacing: 12) {
                    Text(row.label).font(theme.body(14)).foregroundStyle(theme.palette.textSecondary)
                    Spacer(minLength: 8)
                    Text(row.value).font(theme.body(14, weight: .medium))
                        .foregroundStyle(theme.palette.textPrimary).multilineTextAlignment(.trailing)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: theme.radius * 4 / 3))
    }

    /// The background-check sources, listed before the subject agrees.
    private func sources(_ session: HostedSession) -> some View {
        var rows = [
            (copy.string("consent.sources.criminal"), copy.string("consent.sources.criminal_detail")),
            (copy.string("consent.sources.watchlist"), copy.string("consent.sources.watchlist_detail")),
            (copy.string("consent.sources.licence"), copy.string("consent.sources.licence_detail")),
        ]
        if session.requiredDocuments.contains(DocType.proofOfAddress) {
            rows.append((copy.string("consent.sources.address"), copy.string("consent.sources.address_detail")))
        }
        let brand = ConsentContent.brand(session, copy: copy)
        return VStack(alignment: .leading, spacing: 12) {
            BodyText(copy.format("consent.sources.intro", brand), secondary: true, size: 14)
            VStack(spacing: 1) {
                ForEach(rows, id: \.0) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.0).font(theme.body(15, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                        Text(row.1).font(theme.body(13)).foregroundStyle(theme.palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(theme.cardSurface)
                    .accessibilityElement(children: .combine)
                }
            }
            .background(theme.palette.background)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("identified-screening-sources")
    }

    private func option(_ title: String, _ detail: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack(alignment: .top, spacing: 12) {
                checkbox(isOn.wrappedValue).padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(theme.body(13.5, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                    Text(detail).font(theme.body(13.5)).foregroundStyle(theme.palette.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }

    private func checkbox(_ on: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .strokeBorder(on ? theme.palette.accent : theme.palette.textSecondary, lineWidth: 2)
            .background(on ? theme.palette.accent : .clear, in: RoundedRectangle(cornerRadius: 4))
            .overlay {
                if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.palette.onAccent) }
            }
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
    }

    private func agreement(_ session: HostedSession) -> some View {
        var text = AttributedString(copy.format("consent.agree.prefix", ConsentContent.agreedData(session, copy: copy)))
        var terms = AttributedString(copy.string("consent.agree.terms"))
        terms.link = URL(string: "identified-sdk://terms")
        terms.underlineStyle = .single
        terms.foregroundColor = theme.palette.textPrimary
        text += terms
        text += AttributedString(copy.string("consent.agree.suffix"))
        return HStack(alignment: .top, spacing: 12) {
            Button { agreed.toggle() } label: {
                checkbox(agreed)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .padding(-12)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(copy.string("consent.agree.checkbox"))
            .accessibilityAddTraits(agreed ? .isSelected : [])
            Text(text)
                .font(theme.body(14))
                .lineSpacing(3)
                .foregroundStyle(theme.palette.textSecondary)
                .tint(theme.palette.accent)
                .environment(\.openURL, OpenURLAction { _ in
                    showsTerms = true
                    return .handled
                })
        }
    }

    private func agree() async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await flow.consent(recognizeInstallation: recognizeInstallation, allowMonitoring: allowMonitoring)
        } catch {
            self.error = flow.message(for: error) ?? copy.string("consent.error")
        }
    }
}

private struct ConsentCard: View {
    @Environment(\.verificationCopy) private var copy
    let section: ConsentSection
    @State private var expanded = false
    @Environment(\.theme) private var theme

    var body: some View {
        Card {
            Text(section.title).font(theme.heading(15, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
            BodyText(section.body, secondary: true, size: 14).lineSpacing(4)
            if expanded {
                Divider().overlay(theme.palette.border)
                ForEach(section.more, id: \.self) { BodyText($0, secondary: true, size: 13).lineSpacing(4) }
            }
            Button { expanded.toggle() } label: {
                HStack(spacing: 4) {
                    Text(expanded ? copy.string("consent.show_less") : copy.string("consent.learn_more")).underline()
                    DisclosureChevron(open: expanded, size: 14)
                }
                .font(theme.body(13, weight: .medium)).foregroundStyle(theme.palette.textSecondary)
                .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
                .padding(.vertical, -12)
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(expanded ? copy.string("consent.show_less") : copy.string("consent.learn_more")))
        }
    }
}
#endif
