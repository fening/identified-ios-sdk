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
        let duration = session?.requiredDocuments.contains(DocType.proofOfAddress) == true
            ? copy.string("entry.duration_long") : copy.string("entry.duration_short")
        let documents = session?.requiredDocuments ?? []
        let brandName = session?.branding?.displayName.flatMap { $0.isEmpty ? nil : $0 }
        FlowScaffold {
            VStack(alignment: .leading, spacing: 16) {
                IdentityHero()
                Text(verbatim: flow.templateMessage(\.entryTitle) ?? copy.string("entry.title"))
                    .font(theme.heading(25)).tracking(-0.1)
                    .foregroundStyle(theme.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: flow.templateMessage(\.entryBody) ?? copy.format("entry.body", brand))
                    .font(theme.body(15)).foregroundStyle(theme.palette.textSecondary)
                    .lineSpacing(3)
                // What the subject needs, as a tonal list.
                VStack(spacing: 2) {
                    if !FlowRules.documentSteps(documents, phase: .documents).isEmpty {
                        need(copy.string("entry.need.id"), copy.string("entry.need.id_detail"), systemImage: "person.text.rectangle")
                    }
                    if documents.contains(DocType.selfie) {
                        need(copy.string("entry.need.selfie"), copy.string("entry.need.selfie_detail"), systemImage: "face.smiling")
                    }
                    if documents.contains(DocType.proofOfAddress) {
                        need(copy.string("entry.need.address"), copy.string("entry.need.address_detail"), systemImage: "house")
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: theme.radius * 2, style: .continuous))
                Text(copy.format("entry.small_print", duration))
                    .font(theme.body(13)).foregroundStyle(theme.palette.textSecondary)
                    .lineSpacing(3)
                languagePicker
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            PrimaryButton(title: session?.caseId == nil ? copy.string("entry.begin") : copy.string("entry.continue")) {
                flow.begin()
            }
            if let brandName {
                Text(copy.format("entry.on_behalf", brandName))
                    .font(theme.body(12)).foregroundStyle(theme.faint)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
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
