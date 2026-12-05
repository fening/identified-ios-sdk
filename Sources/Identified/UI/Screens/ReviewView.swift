#if os(iOS)
import IdentifiedCore
import SwiftUI
import UIKit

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
                        copy.string("review.processing.submitting"),
                        copy.string("review.processing.checking"),
                        copy.string("review.processing.almost"),
                    ],
                    detail: copy.string("review.processing.detail"), step: .review,
                    centersContent: true
                )
                .navigationBarBackButtonHidden(true)
            } else {
                FlowScaffold(title: copy.string("review.title"), subtitle: copy.string("review.subtitle"),
                             step: .review) {
                    VStack(alignment: .leading, spacing: 14) {
                        if let session = flow.session, let current = flow.verificationCase, loaded {
                            details(session)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], spacing: 8) {
                                ForEach(items(session, current), id: \.key) { item in
                                    let document = current.reviewDocument(for: item)
                                    let local = flow.capturedItems.first { $0.docType == item.key }
                                    ReviewDocumentTile(item: item, document: document, local: local)
                                }
                            }
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel(copy.string("review.documents"))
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

    @ViewBuilder
    private func details(_ session: HostedSession) -> some View {
        let name = [session.firstName, session.middleName, session.lastName].compactMap { $0 }
            .filter { !$0.isEmpty }.joined(separator: " ")
        let displayName = session.fullName.flatMap { $0.isEmpty ? nil : $0 } ?? name
        let number = session.idDetails?.idNumber ?? ""
        let dob = session.idDetails?.dob.flatMap { ReviewInput.displayDOB($0, language: copy.language) }
        let contacts = flow.requiredContacts
        if !displayName.isEmpty || !number.isEmpty || dob != nil || !contacts.isEmpty {
            VStack(spacing: 1) {
                if !displayName.isEmpty {
                    detailRow(copy.string("review.name"), value: displayName,
                              edit: FlowRules.collectsName(session) ? .yourName : nil,
                              editLabel: copy.string("review.edit_name"))
                }
                if !number.isEmpty {
                    detailRow(idLabel(session.idDetails), value: number, monospaced: true, edit: .idDetails,
                              editLabel: copy.string("review.edit_id"))
                }
                if let dob {
                    detailRow(copy.string("id.dob"), value: dob)
                }
                // Email and phone sit in the same card, as on the web: Confirmed, Checking… or Confirm.
                ForEach(contacts, id: \.self) { channel in
                    contactRow(channel)
                }
            }
            .background(theme.palette.background)
            .clipShape(RoundedRectangle(cornerRadius: theme.radius * 4 / 3))
        }
    }

    private func contactRow(_ channel: ContactChannel) -> some View {
        let state = flow.verifiedContacts[channel]
        return HStack(spacing: 12) {
            Text(channel == .email ? copy.string("review.email") : copy.string("review.phone"))
                .font(theme.body(14)).foregroundStyle(theme.palette.textSecondary)
            Spacer(minLength: 0)
            switch state {
            case true?:
                Text(copy.string("review.contact.confirmed")).font(theme.body(12, weight: .medium))
                    .foregroundStyle(theme.palette.success)
                    .padding(.horizontal, 10).padding(.vertical, 2)
                    .background(theme.palette.success.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            case nil:
                Text(copy.string("review.contact.checking")).font(theme.body(13)).foregroundStyle(theme.palette.textSecondary)
            case false?:
                Button(copy.string("review.contact.confirm")) { flow.openContact(channel) }
                    .font(theme.body(13, weight: .semibold))
                    .foregroundStyle(theme.palette.accent)
                    .frame(minHeight: 44)
                    .accessibilityLabel(copy.contact(channel).verify)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(theme.cardSurface)
        .accessibilityElement(children: .contain)
    }

    private func idLabel(_ details: HostedSession.IDDetails?) -> String {
        switch details?.idType {
        case IDDetailsInput.nationalID: IDCountries.country(details?.idCountry).nationalIDLabel(language: copy.language)
        case IDDetailsInput.passport: copy.string("id.option.passport")
        default: copy.string("review.id_number")
        }
    }

    private func detailRow(_ label: String, value: String, monospaced: Bool = false,
                           edit: Destination? = nil, editLabel: String = "") -> some View {
        let valueFont = theme.body(monospaced ? 13 : 14, weight: .medium)
        return HStack(spacing: 8) {
            HStack(spacing: 12) {
                Text(label).font(theme.body(14)).foregroundStyle(theme.palette.textSecondary)
                Spacer(minLength: 0)
                Text(value)
                    .font(monospaced ? valueFont.monospaced() : valueFont)
                    .foregroundStyle(theme.palette.textPrimary)
                    .multilineTextAlignment(.trailing)
            }
            .accessibilityElement(children: .combine)
            if let edit {
                Button { flow.open(edit) } label: {
                    EditPencil()
                        .stroke(style: StrokeStyle(lineWidth: 1.8 * 17 / 24, lineCap: .round, lineJoin: .round))
                        .frame(width: 17, height: 17)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.palette.accent)
                .accessibilityLabel(editLabel)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, edit == nil ? 16 : 4)
        .frame(minHeight: 48)
        .background(theme.cardSurface)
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
        .background(theme.lilacSurface, in: RoundedRectangle(cornerRadius: theme.radius * 4 / 3))
        .padding(.top, 6)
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
private struct ReviewDocumentTile: View {
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme
    let item: ChecklistItem
    let document: VerificationDocument?
    let local: AcceptedCapture?
    @State private var remote: (url: URL, data: Data)?

    private static let previewSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    var body: some View {
        let url = remoteURL
        let thumbnail = local?.thumbnail ?? (remote?.url == url ? remote?.data : nil)
        HStack(spacing: 8) {
            ZStack {
                if item.complete { theme.warmSurface }
                if let document, document.mediaPurgedAt == nil, let data = thumbnail,
                   let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: 48, height: 36)
                        .accessibilityIdentifier("identified.review.thumbnail.\(item.key)")
                        .accessibilityLabel(copy.format("camera.preview", label))
                } else if item.complete {
                    Image(systemName: item.key == DocType.selfie ? "person.crop.circle" : "doc")
                        .foregroundStyle(theme.palette.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 48, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay {
                if !item.complete {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(theme.palette.error, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            Text(label).font(theme.body(13))
                .foregroundStyle(theme.palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !item.complete {
                Text(copy.string("review.missing")).font(theme.body(12))
                    .foregroundStyle(theme.palette.error)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: theme.radius))
        .accessibilityElement(children: .contain)
        .accessibilityValue(item.complete ? copy.string("review.captured") : "")
        .task(id: url) { await loadThumbnail(url) }
    }

    private var label: String {
        switch item.key {
        case DocType.governmentId, DocType.licenseFront: copy.string("review.documents.front")
        case DocType.licenseBack: copy.string("review.documents.back")
        case DocType.selfie: copy.string("review.documents.selfie")
        case DocType.proofOfAddress: copy.string("review.documents.address")
        default: DocLabel.text(item.key, copy: copy)
        }
    }

    private var remoteURL: URL? {
        guard local?.thumbnail == nil, local?.isPDF != true, let document, document.mediaPurgedAt == nil,
              let address = document.fileUrl, let url = URL(string: address), url.scheme == "https", url.host != nil,
              !["pdf", "doc", "docx", "txt", "zip"].contains(url.pathExtension.lowercased()) else { return nil }
        return url
    }

    private func loadThumbnail(_ url: URL?) async {
        remote = nil
        guard let url else { return }
        // A signed URL needs no API credentials. Keep the thumbnail in memory.
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        guard let (data, response) = try? await Self.previewSession.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !Task.isCancelled else { return }
        if let thumbnail = AcceptedCapture(docType: item.key, data: data, mimeType: "image/jpeg").thumbnail {
            remote = (url, thumbnail)
        }
    }
}
/// The web's `FlowIcon` "edit" pencil (24-unit grid), in place of the SF Symbol.
struct EditPencil: Shape {
    func path(in rect: CGRect) -> Path {
        let u = min(rect.width, rect.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * u, y: rect.minY + y * u) }
        var path = Path()
        path.move(to: p(13.5, 6.5)); path.addLine(to: p(17.5, 10.5))
        path.move(to: p(5, 15)); path.addLine(to: p(16, 4))
        // The rounded tip: a2.8 2.8 0 0 1 4 4 as one near-circular curve.
        path.addQuadCurve(to: p(20, 8), control: p(22, 2))
        path.addLine(to: p(9, 19)); path.addLine(to: p(4, 20)); path.closeSubpath()
        return path
    }
}
#endif
