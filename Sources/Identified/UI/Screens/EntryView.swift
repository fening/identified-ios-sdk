#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `Entry.tsx` once the link has checked out. There is no desktop handoff:
/// the SDK already runs on the phone.
struct EntryView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme

    var body: some View {
        let session = flow.session
        let brand = session?.branding?.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? copy.string("entry.brand_fallback")
        let documents = session?.requiredDocuments ?? []
        let checks = session?.requiredChecks ?? []
        let needsAddress = documents.contains(DocType.proofOfAddress)
        FlowScaffold {
            VStack(alignment: .leading, spacing: 16) {
                IdentityHero()
                Text(verbatim: flow.templateMessage(\.entryTitle) ?? copy.format("entry.title", brand))
                    .font(theme.heading(26)).tracking(-0.1)
                    .foregroundStyle(theme.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: flow.templateMessage(\.entryBody) ?? copy.format("entry.body", needsAddress ? 4 : 2))
                    .font(theme.body(14.5)).foregroundStyle(theme.palette.textSecondary)
                    .lineSpacing(3)
                // As on the web, the language comes before the list.
                if flow.availableLanguages.count > 1 { languagePicker }
                // What the subject needs, as a tonal list.
                VStack(spacing: 1) {
                    if !FlowRules.documentSteps(documents, phase: .documents).isEmpty {
                        need(copy.string("entry.need.id"), copy.string("entry.need.id_detail"), systemImage: "person.text.rectangle")
                    }
                    if documents.contains(DocType.selfie) || checks.contains(where: { $0.hasPrefix("biometric") }) {
                        need(copy.string("entry.need.selfie"), copy.string("entry.need.selfie_detail"), systemImage: "face.smiling")
                    }
                    if needsAddress {
                        need(copy.string("entry.need.address"), copy.string("entry.need.address_detail"), systemImage: "house")
                    }
                    if checks.contains(CheckType.contactEmail) {
                        need(copy.string("entry.need.email"), copy.string("entry.need.email_detail"), systemImage: "envelope")
                    }
                    if checks.contains(CheckType.contactPhone) {
                        need(copy.string("entry.need.phone"), copy.string("entry.need.phone_detail"), systemImage: "phone")
                    }
                }
                .background(theme.palette.background)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            PrimaryButton(title: session?.caseId == nil ? copy.string("entry.begin") : copy.string("entry.continue")) {
                flow.begin()
            }
            Text(copy.format("entry.on_behalf", brand))
                .font(theme.body(12.5)).foregroundStyle(theme.faint)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }

    private func need(_ title: String, _ detail: String, systemImage: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage).font(.system(size: 17))
                .foregroundStyle(theme.palette.textPrimary)
                .frame(width: 40, height: 40).background(theme.palette.background, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(theme.body(15, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                Text(detail).font(theme.body(13)).foregroundStyle(theme.palette.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(theme.cardSurface)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var languagePicker: some View {
        let picker = Picker(copy.string("entry.language"), selection: Binding(
            get: { flow.messageLocale },
            set: flow.selectLanguage
        )) {
            ForEach(flow.availableLanguages, id: \.self) { language in
                Text(verbatim: flowLanguageLabel(language)).tag(language)
            }
        }
        if flow.availableLanguages.count == 2 {
            picker.pickerStyle(.segmented)
        } else {
            picker.pickerStyle(.menu)
                .accessibilityIdentifier("identified.language")
        }
    }
}

/// The service could not be reached when the flow opened.
struct EntryUnavailableView: View {
    @Environment(\.verificationCopy) private var copy
    let retry: () -> Void

    var body: some View {
        FlowScaffold(title: copy.string("entry.unavailable.title"), subtitle: copy.string("entry.unavailable.body")) {
            EmptyView()
        } footer: {
            PrimaryButton(title: copy.string("entry.unavailable.retry"), action: retry)
        }
    }
}
#endif
