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
        let codeStage = !challengeId.isEmpty && !verified
        let brand = flow.session?.branding?.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? copy.string("contact.brand_fallback")
        let shown = channel.normalizedDestination(destination) ?? destination
        FlowScaffold(title: verified ? contactCopy.confirmed : codeStage ? copy.string("contact.code_title") : contactCopy.title,
                     subtitle: verified ? nil : codeStage ? copy.contactSent(channel, destination: shown)
                        : copy.contactSubtitle(channel, brand: brand),
                     step: channel.screen,
                     onBack: codeStage ? { if !busy { changeDestination() } } : nil) {
            VStack(alignment: .leading, spacing: 16) {
                if verified {
                    BodyText(copy.contactVerified(channel, destination: destination), secondary: true, size: 14.5)
                } else if codeStage {
                    CodeBoxes(code: $code, label: copy.string("contact.code"), disabled: busy)
                    HStack {
                        Button(copy.string("contact.resend")) { Task { await send() } }
                            .font(theme.body(14, weight: .semibold))
                            .foregroundStyle(theme.palette.accent)
                            .disabled(!canSend)
                        Spacer()
                        Button(contactCopy.change) { changeDestination() }
                            .font(theme.body(13.5)).underline()
                            .foregroundStyle(theme.palette.textSecondary)
                            .disabled(busy)
                    }
                    .frame(minHeight: 44)
                    if expired {
                        BodyText(copy.string("contact.expired"), secondary: true, size: 13)
                    }
                    if !canResend, let resendAt {
                        BodyText(copy.format("contact.resend_at", time(resendAt)), secondary: true, size: 13)
                    }
                } else {
                    FieldBox(label: contactCopy.field, isFilled: !destination.isEmpty) {
                        TextField("", text: $destination)
                            .keyboardType(channel == .phone ? .phonePad : .emailAddress)
                            .textContentType(channel == .phone ? .telephoneNumber : .emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .disabled(busy || loading)
                            .accessibilityLabel(contactCopy.field)
                    }
                    .onChange(of: destination) { _ in
                        challengeId = ""
                        expiresAt = nil
                        code = ""
                    }
                    BodyText(copy.string("contact.expires_note"), secondary: true, size: 12.5).padding(.top, -8)
                    if !canResend, let resendAt {
                        BodyText(copy.format("contact.resend_at", time(resendAt)), secondary: true, size: 13)
                    }
                }
                if let error { ErrorText(message: error) }
            }
        } footer: {
            if verified {
                PrimaryButton(title: copy.string("flow.continue")) { flow.continueAfterContact(channel) }
            } else if codeStage {
                PrimaryButton(title: contactCopy.verify, busy: busy, enabled: ContactRules.validCode(code) && !expired) {
                    Task { await verify() }
                }
            } else {
                PrimaryButton(title: copy.string("contact.send"), busy: busy || loading, enabled: canSend) {
                    Task { await send() }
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

    private func changeDestination() {
        challengeId = ""
        expiresAt = nil
        code = ""
        error = nil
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
/// Six boxes over one real field, so paste and one-time-code autofill still work.
private struct CodeBoxes: View {
    @Binding var code: String
    let label: String
    var disabled = false
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { index in
                    let chars = Array(code)
                    let active = focused && (index == chars.count || (index == 5 && chars.count == 6))
                    Text(index < chars.count ? String(chars[index]) : "")
                        .font(.system(size: 20, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.palette.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(theme.palette.background, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(active ? theme.palette.accent : theme.palette.border, lineWidth: active ? 2 : 1))
                }
            }
            .accessibilityHidden(true)
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused)
                .foregroundStyle(.clear).tint(.clear)
                .frame(maxWidth: .infinity, minHeight: 54)
                .opacity(0.02)
                .disabled(disabled)
                .accessibilityLabel(label)
                .onChange(of: code) { code = ContactRules.normalizedCode($0) }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { focused = true }
    }
}
#endif
