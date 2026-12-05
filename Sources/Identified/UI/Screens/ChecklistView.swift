#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `Checklist.tsx`. No back button: it is the hub every resumed step returns to.
struct ChecklistView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        FlowScaffold(title: flow.templateMessage(\.checklistTitle) ?? copy.string("checklist.title"),
                     subtitle: flow.templateMessage(\.checklistBody) ?? copy.string("checklist.subtitle")) {
            if loading && flow.verificationCase == nil {
                LoadingView(text: copy.string("checklist.loading"), showsHeader: false).frame(height: 160)
            } else if let error, flow.verificationCase == nil {
                VStack(alignment: .leading, spacing: 12) {
                    ErrorText(message: error)
                    SecondaryButton(title: copy.string("checklist.retry")) { Task { await load() } }
                }
            } else if let session = flow.session, let current = flow.verificationCase {
                content(session: session, current: current)
                MonitoringPrivacyControl()
                InstallationPrivacyControl()
            }
        } footer: {
            PrimaryButton(title: actionTitle, enabled: !loading && flow.checklistDestination != nil) {
                flow.continueFromChecklist()
            }
        }
        .navigationBarBackButtonHidden(true)
        .task { await load() }
    }

    private var actionTitle: String {
        guard let destination = flow.checklistDestination,
              case let .documents(type, true) = destination else { return copy.string("flow.continue") }
        switch type {
        case DocType.licenseFront: return copy.string("checklist.camera.front")
        case DocType.licenseBack: return copy.string("checklist.camera.back")
        default: return copy.string("checklist.camera.id")
        }
    }

    @ViewBuilder
    private func content(session: HostedSession, current: VerificationCase) -> some View {
        let changesRequested = current.status == CaseStatus.changesRequested
        let items = FlowRules.checklist(current, requiredDocuments: FlowRules.orderedCaptureSteps(session.requiredDocuments))
        VStack(alignment: .leading, spacing: 12) {
            if changesRequested {
                Card {
                    Text(copy.string("checklist.changes.title")).font(theme.heading(17, weight: .medium)).foregroundStyle(theme.palette.warning)
                    BodyText(current.reviewNotes.flatMap { $0.isEmpty ? nil : $0 } ?? copy.string("checklist.changes.body"), size: 15)
                    HStack(spacing: 18) {
                        if FlowRules.collectsName(session) {
                            LinkButton(title: copy.string("checklist.changes.name")) { flow.open(.yourName) }
                        }
                        LinkButton(title: copy.string("checklist.changes.details")) { flow.open(.idDetails) }
                    }
                }
            }
            ForEach(Array(items.enumerated()), id: \.element.key) { index, item in
                ChecklistRow(number: index + 1, item: item, replaceable: changesRequested && item.complete) {
                    flow.replace(item.key)
                }
            }
        }
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            try await flow.refreshForChecklist()
        } catch {
            self.error = flow.message(for: error) ?? copy.string("checklist.error")
        }
    }
}

private struct ChecklistRow: View {
    @Environment(\.verificationCopy) private var copy
    let number: Int
    let item: ChecklistItem
    let replaceable: Bool
    let replace: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Card {
            HStack(spacing: 16) {
                ZStack {
                    // The web's checklist discs: slate #E2E8F0 to do, #F1F5F9 with #1E293B ink when done.
                    Circle().fill(item.complete ? Color(hex: 0xF1F5F9) : Color(hex: 0xE2E8F0)).frame(width: 44, height: 44)
                    if item.complete {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0x1E293B))
                    } else {
                        Text("\(number)").font(theme.body(15, weight: .semibold)).foregroundStyle(theme.palette.textPrimary)
                    }
                }
                .accessibilityHidden(true)
                Text(DocLabel.text(item.key, copy: copy)).font(theme.body(16, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                Spacer()
                Text(item.complete ? copy.string("checklist.done") : copy.string("checklist.required"))
                    .font(theme.body(13, weight: item.complete ? .medium : .regular))
                    .foregroundStyle(item.complete ? Color(hex: 0x1E293B) : theme.palette.textSecondary)
            }
            if replaceable {
                LinkButton(title: copy.format("checklist.replace", DocLabel.text(item.key, copy: copy)), action: replace)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
