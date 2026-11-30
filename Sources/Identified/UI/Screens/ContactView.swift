#if os(iOS)
import IdentifiedCore
import SwiftUI

/// The server owns challenge expiry, resend limits, and the verified state.
struct ContactView: View {
    @Environment(\.verificationCopy) private var copy
    let channel: ContactChannel

    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @State private var destination = ""
    @State private var code = ""
    @State private var challengeId = ""
    @State private var expiresAt: Date?
    @State private var resendAt: Date?
    @State private var now = Date()
    @State private var verified = false
    @State private var loading = true
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let contactCopy = copy.contact(channel)
        FlowScaffold(title: contactCopy.title, subtitle: contactCopy.subtitle, step: channel.screen) {
            VStack(alignment: .leading, spacing: 16) {
                if verified {
                    BodyText(copy.contactVerified(channel, destination: destination), secondary: true, size: 15)
                } else {
                    BodyText(contactCopy.instructions, secondary: true, size: 15)
                    field(contactCopy.field, text: $destination)
                        .keyboardType(channel == .phone ? .phonePad : .emailAddress)
                        .textContentType(channel == .phone ? .telephoneNumber : .emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: destination) { _ in
                            challengeId = ""
                            expiresAt = nil
                            code = ""
                        }
                    if !challengeId.isEmpty {
                        field(copy.string("contact.code"), text: $code)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .onChange(of: code) { code = ContactRules.normalizedCode($0) }
                        if expired {
                            BodyText(copy.string("contact.expired"), secondary: true, size: 13)
                        } else if let expiresAt {
                            BodyText(copy.format("contact.expiry", time(expiresAt)), secondary: true, size: 13)
                        }
                        SecondaryButton(title: copy.string("contact.resend"), enabled: canSend) {
                            Task { await send() }
                        }
                    }
                    if !canResend, let resendAt {
                        BodyText(copy.format("contact.resend_at", time(resendAt)), secondary: true, size: 13)
                    }
                }
                if let error { ErrorText(message: error) }
            }
        } footer: {
            if verified {
                PrimaryButton(title: copy.string("flow.continue")) { flow.continueAfterContact(channel) }
            } else if challengeId.isEmpty {
                PrimaryButton(title: copy.string("contact.send"), busy: busy || loading, enabled: canSend) {
                    Task { await send() }
                }
            } else {
                PrimaryButton(title: contactCopy.verify, busy: busy, enabled: ContactRules.validCode(code) && !expired) {
                    Task { await verify() }
                }
            }
        }
        .task { await loadStatus() }
        .task {
            while !Task.isCancelled {
                now = Date()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .padding(14)
            .background(theme.palette.surface, in: RoundedRectangle(cornerRadius: theme.radius))
            .overlay(RoundedRectangle(cornerRadius: theme.radius).stroke(theme.palette.border))
            .accessibilityLabel(title)
            .disabled(busy || loading)
    }

    private func time(_ value: Date) -> String { value.formatted(date: .omitted, time: .shortened) }
    private var canResend: Bool { resendAt.map { now >= $0 } ?? true }
    private var expired: Bool { expiresAt.map { now >= $0 } ?? false }
    private var canSend: Bool { !loading && !busy && canResend && channel.normalizedDestination(destination) != nil }

    private func loadStatus() async {
        defer { loading = false }
        do {
            let status = try await flow.contactStatus(channel)
            verified = status.verified
            if !status.destination.isEmpty { destination = status.destination }
        } catch { self.error = flow.message(for: error) ?? copy.string("contact.load_failed") }
    }

    private func send() async {
        guard canSend, let normalized = channel.normalizedDestination(destination) else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let challenge = try await flow.requestContactCode(channel, destination: normalized)
            challengeId = challenge.challengeId
            expiresAt = ContactRules.expiry(challenge.expiresAt)
            resendAt = Date().addingTimeInterval(ContactRules.resendDelay)
            code = ""
        } catch let APIError.http(status, _) where status == 429 {
            resendAt = Date().addingTimeInterval(60)
            error = copy.string("contact.rate_limited")
        } catch { self.error = flow.message(for: error) ?? copy.string("contact.send_failed") }
    }

    private func verify() async {
        guard ContactRules.validCode(code), !challengeId.isEmpty, !busy else { return }
        if let expiresAt, Date() >= expiresAt {
            challengeId = ""
            error = copy.string("contact.expired")
            return
        }
        busy = true
        error = nil
        defer { busy = false }
        do {
            _ = try await flow.verifyContactCode(channel, challengeId: challengeId, code: code)
            flow.continueAfterContact(channel)
        } catch let APIError.http(status, _) where status == 400 {
            error = copy.string("contact.invalid_code")
        } catch { self.error = flow.message(for: error) ?? copy.string("contact.verify_failed") }
    }
}
#endif
