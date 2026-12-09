#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `Status.tsx`: polls the case every 5 s until it is final. "Done" ends the
/// flow with `completed`; a change request goes back to the checklist.
struct StatusView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @Environment(\.returnButtonTitle) private var returnButtonTitle

    var body: some View {
        let current = flow.verificationCase
        let summary = current.map(StatusRules.summary)
        let completion = current.map(completionCopy)
        let timelineStatuses = [CaseStatus.submitted, CaseStatus.inReview, CaseStatus.manualReview]
        let showsReviewTimeline = current.map { timelineStatuses.contains($0.status) } == true
            && summary?.background.pending == false && completion?.title == nil && completion?.body == nil
        return FlowScaffold {
            if let current, let summary, let completion {
                content(current, summary: summary, completion: completion, showsReviewTimeline: showsReviewTimeline)
                MonitoringPrivacyControl()
                InstallationPrivacyControl()
            } else if let error = flow.statusError {
                ErrorText(message: error)
            } else {
                LoadingView(text: copy.string("status.loading"), showsHeader: false).frame(height: 200)
            }
        } footer: {
            if flow.verificationCase?.status == CaseStatus.changesRequested {
                let retake = flow.verificationCase?.replacementPendingDocuments.first
                PrimaryButton(title: retake.map { copy.format("status.retake", DocLabel.text($0, copy: copy)) }
                              ?? copy.string("status.resubmit")) { flow.resubmit() }
            } else if flow.verificationCase?.status == CaseStatus.approved {
                PrimaryButton(title: returnButtonTitle ?? copy.string("flow.done")) { flow.close() }
            } else {
                // Status.tsx: anything but approved hands back with an outlined "Return to <business>".
                SecondaryButton(title: returnButtonTitle ?? copy.format("status.return", workspaceName)) { flow.close() }
            }
            if let supportEmail {
                Text(copy.format("status.support", supportEmail))
                    .font(theme.body(12.5)).foregroundStyle(theme.palette.textSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    .textSelection(.enabled)
            }
        }
        .navigationBarBackButtonHidden(true)
        .task { await flow.pollStatus() }
    }

    @ViewBuilder
    private func content(_ current: VerificationCase, summary: StatusSummary,
                         completion: (title: String?, body: String?), showsReviewTimeline: Bool) -> some View {
        let (title, body) = statusCopy(summary.kind)
        if summary.kind == .verified {
            verifiedHeadline(current)
        } else if current.status == CaseStatus.changesRequested {
            fixHeadline(current, note: summary.reviewerNote)
        } else if showsReviewTimeline {
            VStack(alignment: .leading, spacing: 16) {
                Text(copy.string("status.manual.completed")).font(theme.heading(26))
                    .foregroundStyle(theme.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                let detail = current.status == CaseStatus.manualReview
                    ? copy.format("status.manual.workspace", workspaceName) : copy.string("status.timeline.received")
                BodyText(detail, secondary: true, size: 15).lineSpacing(3)
                if let error = flow.statusError { ErrorText(message: error) }
                reviewTimeline(issue: summary.reviewIssue, case: current)
                caseReference(current.id).frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 16)
        } else {
            standardStatus(current, summary: summary, title: title, body: body,
                           completionTitle: completion.title, completionBody: completion.body)
        }
    }

    private func standardStatus(_ current: VerificationCase, summary: StatusSummary, title: String, body: String,
                                completionTitle: String?, completionBody: String?) -> some View {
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
                    note: copy.string("status.screening.note"),
                    items: summary.background.items
                )
            } else if current.status == CaseStatus.automatedReview {
                progressCard(title: copy.string("status.auto.title"), badge: copy.string("status.badge.live"), note: copy.string("status.auto.note"))
            }
            if [CaseStatus.submitted, CaseStatus.inReview, CaseStatus.manualReview].contains(current.status),
               !summary.background.pending || summary.reviewIssue != nil {
                reviewTimeline(issue: summary.reviewIssue).padding(.top, 24)
            }
            caseReference(current.id).padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    private func completionCopy(_ current: VerificationCase) -> (title: String?, body: String?) {
        guard HostedSession.FlowTemplate.showsCompletionCopy(status: current.status) else { return (nil, nil) }
        return (flow.templateMessage(\.completionTitle), flow.templateMessage(\.completionBody))
    }

    private var supportEmail: String? {
        let email = flow.session?.branding?.supportEmail?.trimmingCharacters(in: .whitespacesAndNewlines)
        return email?.isEmpty == false ? email : nil
    }

    /// Approved with no background screening: the web's celebration layout.
    private func verifiedHeadline(_ current: VerificationCase) -> some View {
        let selfie = current.checks.contains {
            [CheckType.biometricFaceMatch, CheckType.biometricLiveness].contains($0.checkType)
                && ["passed", "approved", "clear"].contains($0.status)
        } || current.documents.contains { $0.docType == DocType.selfie }
        return VStack(spacing: 16) {
            VerifiedBadge()
            Text(copy.string("status.verified.title")).font(theme.heading(26))
                .foregroundStyle(theme.palette.textPrimary).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            BodyText(copy.format("status.verified.thanks", workspaceName), secondary: true, size: 14.5)
                .multilineTextAlignment(.center)
            TonalList {
                StatusListRow(title: copy.string("status.verified.document"), dot: .done) {
                    StatusChip(text: copy.string("status.chip.verified"))
                }
                if selfie {
                    StatusListRow(title: copy.string("status.verified.selfie"), dot: .done) {
                        StatusChip(text: copy.string("status.chip.verified"))
                    }
                }
            }
            caseReference(current.id).padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .accessibilityIdentifier("identified.status.verified")
    }

    /// Changes requested: the reviewer's note and the step to redo.
    private func fixHeadline(_ current: VerificationCase, note: String?) -> some View {
        let replacements = current.replacementPendingDocuments
        let documents = current.requiredDocuments.isEmpty ? (flow.session?.requiredDocuments ?? []) : current.requiredDocuments
        return VStack(alignment: .leading, spacing: 16) {
            Text(replacements.count == 1 ? copy.string("status.fix.one") : copy.string("status.changes.title"))
                .font(theme.heading(26)).foregroundStyle(theme.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let note {
                (Text(copy.string("status.fix.from")).fontWeight(.semibold) + Text(" " + note))
                    .font(theme.body(13.5)).foregroundStyle(theme.palette.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(theme.palette.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            TonalList {
                StatusListRow(title: copy.string("status.fix.details"), dot: .done) { EmptyView() }
                ForEach(Array(documents.enumerated()), id: \.element) { index, key in
                    let redo = replacements.contains(key)
                    StatusListRow(title: DocLabel.text(key, copy: copy),
                                  detail: redo ? copy.string("status.fix.retake_needed") : nil,
                                  dot: redo ? .next(index + 1) : .done) { EmptyView() }
                }
            }
            caseReference(current.id).frame(maxWidth: .infinity).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 16)
        .accessibilityIdentifier("identified.status.fix")
    }

    private func screeningRow(_ item: ScreeningItem) -> some View {
        let name = switch item.kind {
        case "global_watchlist": copy.string("status.screening.global_watchlist")
        case "criminal_record": copy.string("status.screening.criminal_record")
        case "driving_licence": copy.string("status.screening.driving_licence")
        case "proof_of_address": copy.string("status.screening.proof_of_address")
        default: copy.string("status.screening.other")
        }
        let (label, foreground, background): (String, Color, Color) = switch item.state {
        case .clear: (copy.string("status.screening.state.clear"), theme.palette.accent, theme.accentSoft)
        case .needsYou: (copy.string("status.screening.state.needs_you"), theme.palette.warning, theme.palette.warning.opacity(0.12))
        case .inReview: (copy.string("status.screening.state.in_review"), theme.palette.textPrimary, theme.palette.background)
        case .running: (copy.string("status.screening.state.running"), theme.palette.accent, theme.palette.background)
        }
        return HStack(spacing: 12) {
            ZStack {
                if item.state == .clear {
                    Circle().fill(theme.palette.accent).frame(width: 20, height: 20)
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.palette.onAccent)
                } else {
                    MorphingShape().frame(width: 12, height: 12)
                }
            }
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
            Text(name).font(theme.body(14, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(label).font(theme.body(11, weight: .semibold)).foregroundStyle(foreground)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(background, in: Capsule())
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("identified.status.screening.\(item.kind)")
    }

    private var workspaceName: String {
        let workspace = flow.session?.branding?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return workspace.flatMap { $0.isEmpty ? nil : $0 } ?? copy.string("status.workspace_fallback")
    }

    private func caseReference(_ id: String) -> some View {
        (Text(copy.string("status.case_id")) + Text(id).font(.system(.footnote, design: .monospaced)))
            .font(theme.body(12)).foregroundStyle(theme.palette.textSecondary)
            .textSelection(.enabled)
    }

    private func statusCopy(_ kind: StatusKind) -> (String, String) {
        switch kind {
        case .fullyVerified: (copy.string("status.fully_verified.title"), copy.string("status.fully_verified.body"))
        case .verified: (copy.string("status.verified.title"), copy.string("status.verified.body"))
        case .notApproved: (copy.string("status.not_approved.title"), copy.string("status.not_approved.body"))
        case .closed: (copy.string("status.closed.title"), copy.string("status.closed.body"))
        case .automatedReview: (copy.string("status.automated.title"), copy.string("status.automated.body"))
        case .manualReview: (copy.string("status.manual.title"), copy.string("status.manual.body"))
        // The result email only goes out when the subject opted in on the review screen.
        case .backgroundPending: (copy.string("status.background_pending.title"),
                                  flow.session?.reportEmailOptIn == true
                                    ? copy.format("status.background_pending.body_email", workspaceName)
                                    : copy.format("status.background_pending.body", workspaceName))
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

    private func progressCard(title: String, subtitle: String? = nil, badge: String, note: String?,
                              items: [ScreeningItem] = []) -> some View {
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
            ForEach(items, id: \.kind) { item in
                Divider().overlay(theme.palette.border)
                screeningRow(item)
            }
            if let note {
                Divider().overlay(theme.palette.border)
                BodyText(note, secondary: true, size: 12).lineSpacing(4)
            }
        }
        .padding(.top, 24)
    }

    private func reviewTimeline(issue: ReviewIssue?, case current: VerificationCase? = nil) -> some View {
        let registry = current.flatMap { StatusRules.confirmedRegistry(for: $0, details: flow.session?.idDetails) }
        let timelineTitle = current != nil || flow.session?.branding?.displayName?.isEmpty == false
            ? copy.format("status.timeline.review_by", workspaceName) : copy.string("status.timeline.review")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                timelineDot(symbol: "checkmark", completed: current != nil)
                VStack(alignment: .leading, spacing: 3) {
                    Text(copy.string("status.timeline.submitted")).font(theme.body(14, weight: .semibold))
                    if let date = (current?.submittedAt ?? current?.updatedAt).flatMap(submittedDate) {
                        Text(date).font(theme.body(12)).foregroundStyle(theme.palette.textSecondary)
                    }
                }
            }
            .padding(14)
            if let registry {
                theme.palette.background.frame(height: 1)
                HStack(spacing: 12) {
                    timelineDot(symbol: "checkmark", completed: true)
                    Text(copy.format("status.timeline.registry", registry)).font(theme.body(14, weight: .semibold))
                }.padding(14)
            }
            theme.palette.background.frame(height: 1)
            HStack(alignment: .top, spacing: 12) {
                timelineDot(symbol: current == nil ? "clock" : nil, number: registry == nil ? 2 : 3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(timelineTitle).font(theme.body(14, weight: .semibold))
                    Text(copy.string("status.badge.in_progress")).font(theme.body(12)).foregroundStyle(theme.palette.textSecondary)
                    if let issue { reason(issue).padding(.top, 6) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("identified.status.review")
            }
            .padding(14)
        }
        .foregroundStyle(theme.palette.textPrimary)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: theme.radius * 4 / 3))
    }

    private func timelineDot(symbol: String?, number: Int = 2, completed: Bool = false) -> some View {
        Group {
            if let symbol { Image(systemName: symbol) }
            else { Text(number.formatted()) }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(completed ? theme.palette.onAccent : symbol == nil ? theme.palette.background : theme.palette.accent)
        .frame(width: 26, height: 26)
        .background(completed ? theme.palette.accent : symbol == nil ? theme.palette.textPrimary : theme.accentSoft,
                    in: Circle())
        .accessibilityHidden(true)
    }

    private func submittedDate(_ value: String) -> String? {
        guard let date = (try? Date(value, strategy: .iso8601))
            ?? (try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) else { return nil }
        let locale = Locale(identifier: copy.language == "fr" ? "fr-FR" : "en-GB")
        let timeFormatter = DateFormatter()
        timeFormatter.locale = locale
        timeFormatter.dateFormat = "HH:mm"
        let time = timeFormatter.string(from: date)
        if Calendar.current.isDateInToday(date) { return copy.format("status.timeline.today", time) }
        let day = date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        return copy.format("status.timeline.date_time", day, time)
    }

    @ViewBuilder
    private func reason(_ issue: ReviewIssue) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            switch issue {
            case let .typeMismatch(selected, detected):
                reasonTitle(copy.string("status.reason.mismatch.title"))
                if let selected {
                    Text(copy.format("status.reason.selected", selected)).font(theme.body(12))
                }
                if let detected {
                    Text(copy.format("status.reason.detected", detected)).font(theme.body(12))
                }
                BodyText(copy.string("status.reason.mismatch.message"), secondary: true, size: 13)
            case .nameNeedsConfirmation:
                reasonTitle(copy.string("status.reason.name.title"))
                BodyText(copy.string("status.reason.name.message"), secondary: true, size: 13)
            case .numberNeedsConfirmation:
                reasonTitle(copy.string("status.reason.number.title"))
                BodyText(copy.string("status.reason.number.message"), secondary: true, size: 13)
            }
        }
    }

    private func reasonTitle(_ title: String) -> some View {
        Text(title).font(theme.body(14, weight: .semibold))
    }
}
#endif

#if os(iOS)
/// `TonalList` in FlowKit: rounded tonal rows split by white hairlines.
struct TonalList<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder var content: Content

    var body: some View {
        // Each row paints the tonal surface; the 1pt gaps show the page colour as the white hairlines.
        VStack(spacing: 1) { content }
            .frame(maxWidth: .infinity)
            .background(theme.palette.background)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// `StepDot` in FlowKit.
enum StatusStepDot: Equatable {
    case done
    case next(Int)
}

/// `ListRow` in FlowKit with a step dot leading.
struct StatusListRow<Trailing: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    var detail: String?
    let dot: StatusStepDot
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            Group {
                switch dot {
                case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                case let .next(number): Text(number.formatted()).font(theme.body(12, weight: .semibold))
                }
            }
            .foregroundStyle(dot == .done ? theme.palette.onAccent : theme.palette.background)
            .frame(width: 24, height: 24)
            .background(dot == .done ? theme.palette.accent : theme.palette.textPrimary, in: Circle())
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(theme.body(15, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                if let detail { Text(detail).font(theme.body(13)).foregroundStyle(theme.palette.textSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(theme.cardSurface)
        .accessibilityElement(children: .combine)
    }
}

/// `Chip tone="ok"` in FlowKit.
struct StatusChip: View {
    @Environment(\.theme) private var theme
    let text: String

    var body: some View {
        Text(text).font(theme.body(12, weight: .medium)).foregroundStyle(theme.palette.success)
            .padding(.horizontal, 10).padding(.vertical, 2)
            .background(theme.palette.success.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// The mockup's "Verified shield" celebration (`identified-ui-white.html`): a
/// scalloped olive badge spins in, the blue shield pops, the tick draws and
/// confetti flings out and fades. Plays once; Reduce Motion shows the end state.
struct VerifiedBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verificationCopy) private var copy
    @State private var t = 0.0

    var body: some View {
        // SwiftUI's animation system drives the clock (as Animatable does on
        // Android): a TimelineView(.animation) didn't tick on iPhone hardware,
        // so the badge stayed blank and the end state popped in after 4.5 s.
        VerifiedCelebrationFrame(t: reduceMotion ? VerifiedCelebration.duration : t)
            .frame(width: 132, height: 112)
            .onAppear {
                guard t == 0, !reduceMotion else { return }
                withAnimation(.linear(duration: VerifiedCelebration.duration).delay(VerifiedCelebration.leadIn)) {
                    t = VerifiedCelebration.duration
                }
            }
            .accessibilityElement()
            .accessibilityLabel(copy.string("status.chip.verified"))
    }
}

/// Draws one frame of the celebration; `t` animates, so SwiftUI redraws every
/// display frame while it moves.
private struct VerifiedCelebrationFrame: View, @preconcurrency Animatable {
    var t: Double
    var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    var body: some View {
        Canvas { context, size in
            VerifiedCelebration.draw(in: &context, size: size, at: t)
        }
    }
}

/// The celebration's keyframes, in seconds, from the mockup's 4.5 s CSS loop
/// (played once, so the badge settles at 0° instead of drifting on).
enum VerifiedCelebration {
    static let duration = 4.2
    /// Wait out the sheet's slide-in so the burst from zero is seen, not skipped.
    static let leadIn = 0.3

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func span(_ t: Double, _ a: Double, _ b: Double) -> Double { clamp((t - a) / (b - a)) }
    private static func easeOut(_ p: Double) -> Double { 1 - pow(1 - p, 3) }
    private static func easeOutBack(_ p: Double) -> Double {
        let c = 1.9
        return 1 + (c + 1) * pow(p - 1, 3) + c * pow(p - 1, 2)
    }

    /// Badge scale and rotation (degrees).
    static func burst(_ t: Double) -> (scale: Double, rotation: Double) {
        let p = span(t, 0, 0.63)
        return (max(0, easeOutBack(p)), -40 * (1 - easeOut(p)))
    }

    static func shield(_ t: Double) -> Double {
        if t < 0.27 { return 0 }
        if t < 0.9 { return 1.12 * easeOut(span(t, 0.27, 0.9)) }
        return 1.12 - 0.12 * easeOut(span(t, 0.9, 1.26))
    }

    static func tick(_ t: Double) -> Double { easeOut(span(t, 0.99, 1.62)) }

    /// A confetti bit: offset as a multiple of its fling vector, scale and opacity.
    static func bit(_ t: Double) -> (offset: Double, scale: Double, opacity: Double) {
        if t < 1.17 { return (-2, 0.4, 0) }
        if t < 3.15 {
            let p = easeOut(span(t, 1.17, 3.15))
            return (-2 + 2 * p, 0.4 + 0.6 * p, span(t, 1.17, 1.62))
        }
        let p = easeOut(span(t, 3.15, 4.14))
        return (p, 1, 1 - span(t, 3.15, 4.14))
    }

    static func draw(in context: inout GraphicsContext, size: CGSize, at t: Double) {
        let u = min(size.width / 132, size.height / 112)
        context.translateBy(x: (size.width - 132 * u) / 2, y: (size.height - 112 * u) / 2)
        context.scaleBy(x: u, y: u)
        func transformed(_ path: Path, about c: CGPoint, scale: Double, rotation: Double = 0, dx: Double = 0, dy: Double = 0) -> Path {
            let m = CGAffineTransform(translationX: c.x + dx, y: c.y + dy)
                .rotated(by: rotation * .pi / 180).scaledBy(x: scale, y: scale)
                .translatedBy(x: -c.x, y: -c.y)
            return path.applying(m)
        }
        let b = burst(t)
        context.fill(transformed(badgePath, about: CGPoint(x: 66, y: 56), scale: b.scale, rotation: b.rotation),
                     with: .color(Color(hex: 0xF0F3EA)))
        let shieldScale = shield(t)
        if shieldScale > 0 {
            context.fill(transformed(shieldPath, about: CGPoint(x: 66, y: 55), scale: shieldScale), with: .color(Color(hex: 0x1A62D2)))
            let drawn = tick(t)
            if drawn > 0 {
                context.stroke(transformed(tickPath, about: CGPoint(x: 66, y: 55), scale: shieldScale).trimmedPath(from: 0, to: drawn),
                               with: .color(.white), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
        let fling = bit(t)
        guard fling.opacity > 0 else { return }
        for piece in bits {
            let path = transformed(piece.path, about: piece.center, scale: fling.scale, dx: piece.fling.x * fling.offset, dy: piece.fling.y * fling.offset)
            var layer = context
            layer.opacity = fling.opacity
            if piece.stroked {
                layer.stroke(path, with: .color(Color(hex: piece.color)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            } else {
                layer.fill(path, with: .color(Color(hex: piece.color)))
            }
        }
    }

    private static let badgePath: Path = {
        let points: [(Double, Double)] = [(66, 8), (76, 16), (88, 13), (92, 25), (104, 29), (101, 41), (109, 51), (101, 61), (104, 73),
                                          (92, 77), (88, 89), (76, 86), (66, 94), (56, 86), (44, 89), (40, 77), (28, 73), (31, 61),
                                          (23, 51), (31, 41), (28, 29), (40, 25), (44, 13), (56, 16)]
        var p = Path()
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
        return p
    }()

    private static let shieldPath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 66, y: 30)); p.addLine(to: CGPoint(x: 88, y: 38)); p.addLine(to: CGPoint(x: 88, y: 53))
        p.addCurve(to: CGPoint(x: 66, y: 80), control1: CGPoint(x: 88, y: 67), control2: CGPoint(x: 79, y: 76))
        p.addCurve(to: CGPoint(x: 44, y: 53), control1: CGPoint(x: 53, y: 76), control2: CGPoint(x: 44, y: 67))
        p.addLine(to: CGPoint(x: 44, y: 38)); p.closeSubpath()
        return p
    }()

    private static let tickPath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 56, y: 55)); p.addLine(to: CGPoint(x: 63, y: 62)); p.addLine(to: CGPoint(x: 77, y: 47))
        return p
    }()

    private struct Bit {
        let path: Path, center: CGPoint, fling: CGPoint, color: UInt32, stroked: Bool
    }

    private static func dot(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    private static func arc(_ from: CGPoint, _ control: CGPoint, _ to: CGPoint) -> Path {
        var p = Path(); p.move(to: from); p.addQuadCurve(to: to, control: control); return p
    }

    private static let bits: [Bit] = [
        Bit(path: arc(CGPoint(x: 100, y: 20), CGPoint(x: 106, y: 28), CGPoint(x: 100, y: 34)), center: CGPoint(x: 102, y: 27), fling: CGPoint(x: 8, y: -8), color: 0x7C9A52, stroked: true),
        Bit(path: arc(CGPoint(x: 28, y: 84), CGPoint(x: 22, y: 90), CGPoint(x: 30, y: 96)), center: CGPoint(x: 27, y: 90), fling: CGPoint(x: -8, y: 8), color: 0x7C9A52, stroked: true),
        Bit(path: dot(104, 88, 3), center: CGPoint(x: 104, y: 88), fling: CGPoint(x: 8, y: 8), color: 0xF2B705, stroked: false),
        Bit(path: dot(24, 30, 3), center: CGPoint(x: 24, y: 30), fling: CGPoint(x: -8, y: -8), color: 0xE8590C, stroked: false),
        Bit(path: dot(114, 56, 2), center: CGPoint(x: 114, y: 56), fling: CGPoint(x: 10, y: 0), color: 0x1A62D2, stroked: false),
        Bit(path: dot(18, 60, 2), center: CGPoint(x: 18, y: 60), fling: CGPoint(x: -10, y: 0), color: 0xF2B705, stroked: false),
        Bit(path: dot(92, 104, 2), center: CGPoint(x: 92, y: 104), fling: CGPoint(x: 4, y: 10), color: 0xE8590C, stroked: false),
    ]
}
private struct ReturnButtonTitleKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// The host's `IdentifiedConfiguration.returnButtonTitle`.
    var returnButtonTitle: String? {
        get { self[ReturnButtonTitleKey.self] }
        set { self[ReturnButtonTitleKey.self] = newValue }
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
#endif
