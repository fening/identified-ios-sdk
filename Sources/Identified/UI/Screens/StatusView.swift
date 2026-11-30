#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `Status.tsx`: polls the case every 5 s until it is final. "Done" ends the
/// flow with `completed`; a change request goes back to the checklist.
struct StatusView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme

    var body: some View {
        FlowScaffold {
            if let current = flow.verificationCase {
                content(current, summary: StatusRules.summary(current))
                MonitoringPrivacyControl()
                InstallationPrivacyControl()
            } else if let error = flow.statusError {
                ErrorText(message: error)
            } else {
                LoadingView(text: copy.string("status.loading"), showsHeader: false).frame(height: 200)
            }
        } footer: {
            if flow.verificationCase?.status == CaseStatus.changesRequested {
                PrimaryButton(title: copy.string("status.resubmit")) { flow.resubmit() }
            } else {
                PrimaryButton(title: copy.string("flow.done")) { flow.close() }
            }
        }
        .navigationBarBackButtonHidden(true)
        .task { await flow.pollStatus() }
    }

    @ViewBuilder
    private func content(_ current: VerificationCase, summary: StatusSummary) -> some View {
        let (title, body) = statusCopy(summary.kind)
        let showsCompletion = HostedSession.FlowTemplate.showsCompletionCopy(status: current.status)
        let completionTitle = showsCompletion ? flow.templateMessage(\.completionTitle) : nil
        let completionBody = showsCompletion ? flow.templateMessage(\.completionBody) : nil
        VStack(spacing: 0) {
            badge(summary.tone).padding(.bottom, 28)
            Text(verbatim: completionTitle ?? title).font(theme.heading(25)).foregroundStyle(theme.palette.textPrimary).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: completionBody ?? body).font(theme.body(16)).foregroundStyle(theme.palette.textSecondary)
                .lineSpacing(4).multilineTextAlignment(.center).frame(maxWidth: 304).padding(.top, 12)
            if completionTitle != nil || completionBody != nil {
                VStack(spacing: 4) {
                    Text(copy.string("status.current")).font(theme.body(13, weight: .semibold))
                    if completionTitle != nil { Text(title).font(theme.body(14, weight: .medium)) }
                    if completionBody != nil { Text(body).font(theme.body(13)) }
                }
                .foregroundStyle(theme.palette.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
            }
            if let error = flow.statusError { ErrorText(message: error) }
            if summary.background.pending {
                identityCard(current.status)
                progressCard(
                    title: summary.background.count == 0 ? copy.string("status.screening.none")
                        : summary.background.count == 1 ? copy.format("status.screening.one", summary.background.count)
                        : copy.format("status.screening.many", summary.background.count),
                    badge: copy.string("status.badge.in_progress"),
                    note: copy.string("status.screening.note")
                )
            } else if current.status == CaseStatus.automatedReview {
                progressCard(title: copy.string("status.auto.title"), badge: copy.string("status.badge.live"), note: copy.string("status.auto.note"))
            }
            if let note = summary.reviewerNote {
                (Text(copy.string("status.note")).bold() + Text(" " + note))
                    .font(theme.body(15)).foregroundStyle(theme.palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).background(theme.palette.warning.opacity(0.1), in: RoundedRectangle(cornerRadius: theme.radius))
                    .padding(.top, 20)
            }
            if let issue = summary.reviewIssue { reason(issue) }
            (Text(copy.string("status.case_id")) + Text(current.id).font(.system(.footnote, design: .monospaced)))
                .font(theme.body(12)).foregroundStyle(theme.palette.textSecondary)
                .padding(.top, 24)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    private func statusCopy(_ kind: StatusKind) -> (String, String) {
        switch kind {
        case .fullyVerified: (copy.string("status.fully_verified.title"), copy.string("status.fully_verified.body"))
        case .verified: (copy.string("status.verified.title"), copy.string("status.verified.body"))
        case .notApproved: (copy.string("status.not_approved.title"), copy.string("status.not_approved.body"))
        case .closed: (copy.string("status.closed.title"), copy.string("status.closed.body"))
        case .automatedReview: (copy.string("status.automated.title"), copy.string("status.automated.body"))
        case .manualReview: (copy.string("status.manual.title"), copy.string("status.manual.body"))
        case .backgroundPending: (copy.string("status.background_pending.title"), copy.string("status.background_pending.body"))
        case .inReview: (copy.string("status.in_review.title"), copy.string("status.in_review.body"))
        case .submitted: (copy.string("status.submitted.title"), copy.string("status.submitted.body"))
        case .changesRequested: (copy.string("status.changes.title"), copy.string("status.changes.body"))
        case .backgroundInProgress: (copy.string("status.background.title"), copy.string("status.background.body"))
        case .pending: (copy.string("status.pending.title"), copy.string("status.pending.body"))
        }
    }

    private func badge(_ tone: StatusTone) -> some View {
        let (symbol, color): (String, Color) = switch tone {
        case .success: ("checkmark", theme.palette.success)
        case .failure: ("xmark", theme.palette.error)
        case .attention: ("exclamationmark", theme.palette.warning)
        case .waiting: ("clock", theme.palette.textSecondary)
        }
        return ZStack {
            if tone == .waiting {
                // Every wait shows the same soft shape as the web, not a clock.
                MorphingShape().frame(width: 68, height: 68)
            } else {
                Circle().fill(tone == .success ? theme.accentSoft : color.opacity(0.14))
                Image(systemName: symbol).font(.system(size: 36, weight: .regular))
                    .foregroundStyle(tone == .success ? theme.palette.accent : color)
            }
        }
        .frame(width: 88, height: 88)
        .accessibilityHidden(true)
    }

    private func identityCard(_ status: String) -> some View {
        let verified = status == CaseStatus.backgroundPending || status == CaseStatus.approved
        let review = status == CaseStatus.manualReview
        return progressCard(
            title: copy.string("status.identity.title"),
            subtitle: verified ? copy.string("status.identity.done") : review ? copy.string("status.identity.review") : copy.string("status.identity.running"),
            badge: verified ? copy.string("status.badge.verified") : review ? copy.string("status.badge.needs_review") : copy.string("status.badge.in_progress"),
            note: nil
        )
    }

    private func progressCard(title: String, subtitle: String? = nil, badge: String, note: String?) -> some View {
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(theme.body(14, weight: .semibold)).foregroundStyle(theme.palette.textPrimary)
                    Text(subtitle ?? copy.string("status.auto.updates")).font(theme.body(12)).foregroundStyle(theme.palette.textSecondary)
                }
                Spacer()
                Text(badge.uppercased()).font(theme.body(10, weight: .semibold)).tracking(1)
                    .foregroundStyle(theme.palette.success)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(theme.palette.success.opacity(0.12), in: Capsule())
            }
            if let note {
                Divider().overlay(theme.palette.border)
                BodyText(note, secondary: true, size: 12).lineSpacing(4)
            }
        }
        .padding(.top, 24)
    }

    @ViewBuilder
    private func reason(_ issue: ReviewIssue) -> some View {
        Card {
            Text(copy.string("status.reason.eyebrow").uppercased()).font(theme.body(11, weight: .medium)).tracking(1.3).foregroundStyle(theme.palette.textSecondary)
            switch issue {
            case let .typeMismatch(selected, detected):
                Text(copy.string("status.reason.mismatch.title")).font(theme.heading(18, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                HStack {
                    VStack(alignment: .leading) { Text(copy.string("status.reason.selected")).font(theme.body(12)); Text(selected).bold() }
                    Image(systemName: "arrow.right").accessibilityHidden(true)
                    VStack(alignment: .leading) { Text(copy.string("status.reason.detected")).font(theme.body(12)); Text(detected).bold() }
                }
                .foregroundStyle(theme.palette.textPrimary)
                BodyText(copy.string("status.reason.mismatch.message"), secondary: true, size: 14)
            case .nameNeedsConfirmation:
                Text(copy.string("status.reason.name.title")).font(theme.heading(18, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                BodyText(copy.string("status.reason.name.message"), secondary: true, size: 14)
            case .numberNeedsConfirmation:
                Text(copy.string("status.reason.number.title")).font(theme.heading(18, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                BodyText(copy.string("status.reason.number.message"), secondary: true, size: 14)
            }
        }
        // Same 24pt gap the progress cards use. Without it the card's border sat on the
        // paragraph's last line, which read as that line being clipped.
        .padding(.top, 24)
        .accessibilityElement(children: .combine)
    }
}
#endif
