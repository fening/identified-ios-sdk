#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `Review.tsx`.
struct ReviewView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @State private var optIn = false
    @State private var email = ""
    @State private var loaded = false
    @State private var submitting = false
    @State private var error: String?
    @State private var submitTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            if submitting {
                ProcessingView(
                    messages: [
                        copy.string("review.processing.scanning"), copy.string("review.processing.checking"),
                        copy.string("review.processing.running"), copy.string("review.processing.almost"),
                    ],
                    detail: copy.string("review.processing.detail"), step: .review
                )
                .navigationBarBackButtonHidden(true)
            } else {
                FlowScaffold(title: copy.string("review.title"), subtitle: copy.string("review.subtitle"), step: .review) {
                    VStack(alignment: .leading, spacing: 14) {
                        if let session = flow.session, let current = flow.verificationCase, loaded {
                            VStack(spacing: 0) {
                                ForEach(items(session, current), id: \.key) { item in row(item) }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: theme.radius))
                            .overlay(RoundedRectangle(cornerRadius: theme.radius).stroke(theme.palette.border, lineWidth: 1))
                            CapturedStripView().padding(.top, 2)
                            ForEach(flow.requiredContacts.filter { flow.verifiedContacts[$0] != true }, id: \.self) { channel in
                                let contactCopy = copy.contact(channel)
                                VStack(alignment: .leading, spacing: 10) {
                                    BodyText(contactCopy.required, secondary: true, size: 14)
                                    SecondaryButton(title: contactCopy.verify) { flow.openContact(channel) }
                                }
                            }
                            emailChoice
                            MonitoringPrivacyControl()
                            InstallationPrivacyControl()
                        } else if let error, !loaded {
                            ErrorText(message: error)
                            SecondaryButton(title: "Try again") { Task { await load() } }
                        } else {
                            LoadingView(text: copy.string("review.loading"), showsHeader: false).frame(height: 140)
                        }
                        if loaded, let error { ErrorText(message: error) }
                    }
                } footer: {
                    PrimaryButton(title: copy.string("review.submit"), enabled: loaded && allCaptured && contactReady) {
                        submitTask = Task { await submit() }
                    }
                }
                .task { await load() }
            }
        }
        .onDisappear { submitTask?.cancel() }
    }

    private func items(_ session: HostedSession, _ current: VerificationCase) -> [ChecklistItem] {
        FlowRules.checklist(current, requiredDocuments: FlowRules.orderedCaptureSteps(session.requiredDocuments))
    }

    private var allCaptured: Bool {
        guard let session = flow.session, let current = flow.verificationCase else { return false }
        return items(session, current).allSatisfy(\.complete)
    }

    private var contactReady: Bool {
        flow.requiredContacts.allSatisfy { flow.verifiedContacts[$0] == true }
    }

    private func row(_ item: ChecklistItem) -> some View {
        HStack {
            Text(DocLabel.text(item.key, copy: copy)).font(theme.body(16, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
            Spacer()
            Label(item.complete ? copy.string("review.captured") : copy.string("review.missing"),
                  systemImage: item.complete ? "checkmark" : "exclamationmark.circle")
                .font(theme.body(14, weight: .medium))
                .foregroundStyle(item.complete ? theme.palette.success : theme.palette.error)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { theme.palette.border.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private var emailChoice: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $optIn) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(copy.string("review.email.opt_in")).font(theme.body(15, weight: .semibold)).foregroundStyle(theme.palette.textPrimary)
                    BodyText(copy.string("review.email.detail"), secondary: true, size: 13).lineSpacing(3)
                }
            }
            .toggleStyle(InlineAgreementStyle())
            .onChange(of: optIn) { _ in error = nil }
            if optIn {
                TextField(copy.string("review.email.placeholder"), text: $email)
                    .font(theme.body(15))
                    .foregroundStyle(theme.palette.textPrimary)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(theme.palette.background, in: RoundedRectangle(cornerRadius: theme.radius * 0.75))
                    .overlay(RoundedRectangle(cornerRadius: theme.radius * 0.75).stroke(theme.palette.border, lineWidth: 1))
                    .accessibilityLabel(copy.string("review.email.label"))
                BodyText(copy.string("review.email.note"), secondary: true, size: 12).lineSpacing(3)
            }
        }
        .padding(16)
        .background(theme.lilacSurface, in: RoundedRectangle(cornerRadius: theme.radius))
        .overlay(RoundedRectangle(cornerRadius: theme.radius).stroke(theme.lilacBorder, lineWidth: 1))
        .padding(.top, 22)
    }

    private func load() async {
        error = nil
        if !loaded {
            optIn = flow.session?.reportEmailOptIn ?? false
            email = flow.session?.reportEmail ?? ""
        }
        do {
            try await flow.loadCase()
            loaded = true
        } catch {
            self.error = flow.message(for: error) ?? copy.string("review.load_error")
        }
    }

    private func submit() async {
        error = nil
        if optIn && !ReviewInput.isValidEmail(email) {
            error = copy.string("review.email.invalid")
            return
        }
        submitting = true
        do {
            try await flow.submit(reportOptIn: optIn, email: email)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            submitting = false
            self.error = flow.message(for: error) ?? copy.string("review.error")
        }
    }
}
#endif
