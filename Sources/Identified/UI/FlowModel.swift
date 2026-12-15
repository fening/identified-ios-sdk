import Foundation
import IdentifiedCore

enum FlowError: LocalizedError {
    /// A step that needs the case was reached before one exists.
    case noCase
    case incompleteSelfie
    case missingPassportIssuer
    case idPhotoUploadUnavailable
    case contactUnverified(ContactChannel)

    var errorDescription: String? { message(using: .application) }

    func message(using copy: L10n) -> String {
        switch self {
        case .noCase: copy.string("status.no_case")
        case .incompleteSelfie: copy.string("selfie.too_few")
        case .missingPassportIssuer: copy.string("id.passport_issuer_required")
        case .idPhotoUploadUnavailable: copy.string("documents.file_unavailable")
        case let .contactUnverified(channel): copy.contact(channel).required
        }
    }
}

/// The state of one verification flow: the session, the case, where the
/// subject is, and how the flow ends. Routing comes from `FlowRouting`; this
/// type applies it to the navigation path.
@MainActor
final class FlowModel: ObservableObject {
    enum Stage: Equatable {
        case loading
        /// The service could not be reached. Entry offers a retry.
        case unavailable(String)
        case ready
    }

    enum MonitoringPreference: Equatable {
        case unchanged, unconfirmed, withdrawing, withdrawn, withdrawalFailed
    }

    private struct SelfieUploadProgress {
        let caseID: String
        let photoIDs: [UUID]
        var acknowledged = 0
    }

    @Published private(set) var monitoringPreference = MonitoringPreference.unchanged
    @Published private(set) var stage: Stage = .loading
    @Published var path: [FlowRoute] = []
    @Published private(set) var session: HostedSession?
    @Published private(set) var copy = L10n.application
    private(set) var messageLocale = L10n.application.language
    @Published private(set) var verificationCase: VerificationCase?
    @Published private(set) var statusError: String?
    @Published private(set) var verifiedContacts: [ContactChannel: Bool] = [:]
    @Published private(set) var capturedItems: [AcceptedCapture] = []
    private(set) var mode: NavigationMode = .firstRun
    private(set) var entryDestination: EntryDestination = .consent

    let client: APIClient
    private let installationStore: InstallationRecognitionStore
    private let onFinish: @MainActor (IdentifiedResult) -> Void
    private var launchHadCase = false
    private var finished = false
    private var selfieUploadProgress: SelfieUploadProgress?

    init(client: APIClient, installationStore: InstallationRecognitionStore = .shared, onFinish: @escaping @MainActor (IdentifiedResult) -> Void) {
        self.client = client
        self.installationStore = installationStore
        self.onFinish = onFinish
    }

    var caseId: String? { verificationCase?.id ?? session?.caseId }
    var requiredContacts: [ContactChannel] { ContactChannel.required(in: session?.requiredChecks ?? []) }
    var consentVersion: String {
        ConsentVersion.localized(language: copy.language, requiresPhone: requiredContacts.contains(.phone))
    }
    var availableLanguages: [String] { session?.flowTemplate?.availableLocales ?? ["en", "fr"] }

    func templateMessage(_ field: KeyPath<HostedSession.FlowTemplate.Copy, String?>) -> String? {
        let name = session?.branding?.displayName
        let business = name.flatMap { $0.isEmpty ? nil : $0 } ?? copy.string("entry.brand_fallback")
        return session?.flowTemplate?.message(field, locale: messageLocale, business: business)
    }

    // MARK: Launch

    func load() async {
        selfieUploadProgress = nil
        stage = .loading
        switch await Launch.load(using: client) {
        case let .success(state):
            session = state.session
            if let template = state.session.flowTemplate {
                applyLanguage(template.selectedLocale(preferredLanguages: Locale.preferredLanguages))
            }
            mode = state.mode
            launchHadCase = state.session.caseId != nil
            switch state.route {
            case let .entry(destination): entryDestination = destination
            case .status: path = [.status]
            }
            stage = .ready
        case let .failure(failure):
            if let error = IdentifiedError(launchFailure: failure) {
                finish(.failed(error))
            } else if case let .unavailable(message) = failure {
                stage = .unavailable(message)
            }
        }
    }

    func selectLanguage(_ locale: String) {
        guard stage == .ready, path.isEmpty, messageLocale != locale, availableLanguages.contains(locale) else { return }
        applyLanguage(locale)
    }

    private func applyLanguage(_ locale: String) {
        messageLocale = locale
        copy = L10n(preferredLanguages: [locale])
    }

    /// Entry's button.
    func begin() {
        switch entryDestination {
        case .consent: path = [.consent]
        case .checklist: path = [.checklist]
        }
    }

    // MARK: Steps

    /// Review reads the case to show what is captured.
    func loadCase() async throws {
        guard let caseId else { throw FlowError.noCase }
        verificationCase = try await client.getCase(id: caseId)
        verifiedContacts = [:]
        for channel in requiredContacts {
            _ = try await contactStatus(channel)
        }
    }

    func contactStatus(_ channel: ContactChannel) async throws -> ContactStatus {
        let status = try await client.contactStatus(channel)
        try Task.checkCancellation()
        verifiedContacts[channel] = status.verified
        return status
    }

    func requestContactCode(_ channel: ContactChannel, destination: String) async throws -> ContactChallenge {
        try await client.requestContactCode(channel, destination: destination)
    }

    func verifyContactCode(_ channel: ContactChannel, challengeId: String, code: String) async throws -> ContactStatus {
        let sourcePath = path
        let status = try await client.verifyContactCode(channel, challengeId: challengeId, code: code)
        try requireCurrentOperation(sourcePath)
        verifiedContacts[channel] = status.verified
        guard status.verified else { throw FlowError.contactUnverified(channel) }
        return status
    }

    func openContact(_ channel: ContactChannel) { go(channel.destination) }

    func continueAfterContact(_ channel: ContactChannel) {
        if path.dropLast().last == .review {
            path.removeLast()
        } else if channel == .email && requiredContacts.contains(.phone) {
            go(.contactPhone)
        } else {
            go(.review)
        }
    }


    func consent(recognizeInstallation: Bool = false, allowMonitoring: Bool = false) async throws {
        guard let session else { return }
        let sourcePath = path
        let consentLanguage = copy.language
        try await client.recordConsent(scopes: FlowRouting.consentScopes(session), version: consentVersion)
        try requireCurrentOperation(sourcePath)
        let record = try await client.getOrCreateCase(for: session)
        try requireCurrentOperation(sourcePath)
        verificationCase = record
        if let scope = session.appInstallationSignalScope {
            if recognizeInstallation {
                if let token = try? await installationStore.token(scope: scope) {
                    try requireCurrentOperation(sourcePath)
                    // A storage or network problem may leave this optional signal unavailable.
                    try? await client.recordInstallationRecognition(token: token, language: consentLanguage)
                }
            } else {
                try? await installationStore.forget(scope: scope)
                if session.caseId != nil {
                    try? await client.removeInstallationRecognition()
                }
            }
        }
        try requireCurrentOperation(sourcePath)
        if allowMonitoring && session.watchlistMonitoringOffered == true && session.watchlistMonitoringEnrolled != true {
            do {
                try await client.recordWatchlistMonitoringConsent(language: consentLanguage)
                try requireCurrentOperation(sourcePath)
                self.session?.watchlistMonitoringEnrolled = true
            } catch {
                try requireCurrentOperation(sourcePath)
                monitoringPreference = .unconfirmed
            }
        }
        try requireCurrentOperation(sourcePath)
        path = [FlowRoute(FlowRouting.firstStepAfterConsent(caseStatus: record.status, session: session, mode: mode))]
    }

    var canWithdrawMonitoring: Bool {
        switch monitoringPreference {
        case .withdrawn: false
        case .unchanged: session?.watchlistMonitoringEnrolled == true
        case .unconfirmed, .withdrawing, .withdrawalFailed: true
        }
    }

    func withdrawMonitoring() async {
        guard canWithdrawMonitoring, monitoringPreference != .withdrawing else { return }
        monitoringPreference = .withdrawing
        do {
            try await client.withdrawWatchlistMonitoringConsent()
            session?.watchlistMonitoringEnrolled = false
            monitoringPreference = .withdrawn
        } catch {
            monitoringPreference = .withdrawalFailed
        }
    }

    func removeInstallationRecognition() async throws {
        guard let scope = session?.appInstallationSignalScope else { return }
        try await installationStore.forget(scope: scope)
        try await client.removeInstallationRecognition()
    }

    /// The checklist reads the case, and the session too when resuming: a
    /// change request or an earlier visit may have changed what is complete.
    func refreshForChecklist() async throws {
        guard let caseId else { throw FlowError.noCase }
        let latest = try await client.getCase(id: caseId)
        verificationCase = latest
        if launchHadCase || latest.status == CaseStatus.changesRequested {
            session = try await client.currentSession()
        }
        mode = FlowRouting.navigationMode(launchHadCase: launchHadCase, caseStatus: latest.status)
    }

    var checklistDestination: Destination? {
        guard let session, let verificationCase else { return nil }
        return FlowRouting.checklistContinue(case: verificationCase, session: session, mode: mode)
    }

    func continueFromChecklist() {
        if let checklistDestination { go(checklistDestination) }
    }

    /// A checklist row's Replace link after a change request.
    func replace(_ docType: String) {
        switch docType {
        case DocType.selfie: go(.selfie)
        case DocType.proofOfAddress: go(.proofOfAddress)
        default: go(.documents(startAt: docType))
        }
    }

    /// The checklist's Update name and Update ID details links.
    func open(_ destination: Destination) {
        go(destination)
    }

    func saveName(first: String, middle: String, last: String) async throws {
        try await save(.name(first: first, middle: middle, last: last))
        try await refetchAndComplete(.yourName)
    }

    func saveIDDetails(dob: String, idType: String, idNumber: String, passportIssuer: String? = nil, idCountry: String? = nil) async throws {
        let issuers = IDDetailsInput.passportIssuerOptions(session: session, idType: idType)
        guard issuers.isEmpty || passportIssuer.map(issuers.contains) == true else { throw FlowError.missingPassportIssuer }
        let sourcePath = path
        let cameraRequested = canPhotographAfterIDDetails
        try await save(.idDetails(dob: dob, idType: idType, idNumber: idNumber,
                                  idTypeDisplay: IDDetailsInput.label(for: idType, country: idCountry),
                                  passportIssuer: issuers.isEmpty ? nil : passportIssuer, idCountry: idCountry))
        try requireCurrentOperation(sourcePath)
        try await refetchAndComplete(.idDetails, cameraRequested: cameraRequested)
    }

    var canPhotographAfterIDDetails: Bool {
        guard caseId != nil, let session, path.dropLast().last != .review else { return false }
        return FlowRouting.cameraDocumentAfterIDDetails(session: session, mode: mode) != nil
    }

    func canUploadIDPhoto(_ type: String) -> Bool {
        guard caseId != nil, let session, session.flowTemplate?.config?.allowIdPhotoUpload == true,
              session.requiredDocuments.contains(type), session.requiredChecks.contains(CheckType.idDocument)
        else { return false }
        return DocType.isGovernmentIDPhoto(type)
    }

    func upload(docType: String, captureRole: String? = nil, data: Data, mimeType: String,
                captureMethod: DocumentCaptureSource? = nil, uploadID: UUID? = nil, previewData: Data? = nil,
                cardNotDetected: Bool = false) async throws {
        guard let caseId else { throw FlowError.noCase }
        if captureMethod == .fileUpload && (captureRole != nil || !canUploadIDPhoto(docType)) {
            throw FlowError.idPhotoUploadUnavailable
        }
        try await client.uploadDocument(caseId: caseId, docType: docType, captureRole: captureRole, data: data, mimeType: mimeType,
                                        captureMethod: captureMethod, uploadID: uploadID, cardNotDetected: cardNotDetected)
        guard !finished, !Task.isCancelled else { return }
        // The left/right liveness evidence is not an additional submission.
        guard docType != DocType.selfie || captureRole == SelfieRole.center else { return }
        recordCapture(docType: docType, data: previewData ?? data, mimeType: previewData == nil ? mimeType : "image/jpeg")
    }

    private func recordCapture(docType: String, data: Data, mimeType: String) {
        let item = AcceptedCapture(docType: docType, data: data, mimeType: mimeType)
        if let index = capturedItems.firstIndex(where: { $0.docType == docType }) {
            capturedItems[index] = item
        } else {
            if capturedItems.count == AcceptedCapture.maximumItems { capturedItems.removeFirst() }
            capturedItems.append(item)
        }
    }

    /// The three turn-challenge frames, centre last, then liveness and face match.
    func uploadSelfie(_ frames: [String: CapturedPhoto], beforeAdvancing: @MainActor () -> Void = {}) async throws {
        let sourcePath = path
        try requireCurrentOperation(sourcePath)
        guard let caseId else { throw FlowError.noCase }
        guard let left = frames[SelfieRole.left], let right = frames[SelfieRole.right],
              let center = frames[SelfieRole.center], !left.data.isEmpty, !right.data.isEmpty, !center.data.isEmpty,
              ![left, right, center].contains(where: { $0.method == .fileUpload })
        else {
            throw FlowError.incompleteSelfie
        }
        let captures = [(SelfieRole.left, left), (SelfieRole.right, right), (SelfieRole.center, center)]
        let photoIDs = [left.uploadID, right.uploadID, center.uploadID]
        if selfieUploadProgress?.caseID != caseId || selfieUploadProgress?.photoIDs != photoIDs {
            selfieUploadProgress = SelfieUploadProgress(caseID: caseId, photoIDs: photoIDs)
        }
        let acknowledged = selfieUploadProgress?.acknowledged ?? 0
        for (role, photo) in captures.dropFirst(acknowledged) {
            try await client.uploadDocument(caseId: caseId, docType: DocType.selfie, captureRole: role,
                                            data: photo.data, mimeType: "image/jpeg", captureMethod: photo.method,
                                            uploadID: photo.uploadID)
            try requireCurrentOperation(sourcePath)
            selfieUploadProgress?.acknowledged += 1
        }
        _ = try await client.runBiometricCheck(caseId: caseId)
        try requireCurrentOperation(sourcePath)
        recordCapture(docType: DocType.selfie, data: center.data, mimeType: "image/jpeg")
        selfieUploadProgress = nil
        // Let the retained screen leave its busy state before navigation.
        beforeAdvancing()
        completed(.selfie)
    }

    /// Saved before the document, as the web does. A failure other than a
    /// dead session is not shown: the address is supporting evidence.
    func saveAddress(_ address: StatedAddress) async {
        do {
            try await save(.statedAddress(address))
        } catch {
            _ = message(for: error)
        }
    }

    func submit(reportOptIn: Bool, email: String) async throws {
        let sourcePath = path
        try requireCurrentOperation(sourcePath)
        guard let caseId else { throw FlowError.noCase }
        for channel in requiredContacts {
            verifiedContacts[channel] = nil
            let status = try await contactStatus(channel)
            try requireCurrentOperation(sourcePath)
            guard status.verified else { throw FlowError.contactUnverified(channel) }
        }
        let address = reportOptIn ? email.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        try await save(.reportDelivery(optIn: reportOptIn, email: address))
        try requireCurrentOperation(sourcePath)
        let result = try await client.submitCase(id: caseId)
        try requireCurrentOperation(sourcePath)
        verificationCase?.status = result.status
        session?.caseStatus = result.status
        go(.status)
    }

    /// A response may arrive after Back/Close even if the transport ignores
    /// cancellation. It must not restart work or restore the abandoned route.
    private func requireCurrentOperation(_ sourcePath: [FlowRoute]) throws {
        try Task.checkCancellation()
        guard !finished, path == sourcePath else { throw CancellationError() }
    }

    /// A screen finished its work: go where the flow goes next.
    func completed(_ screen: FlowScreen) {
        guard let session else { return }
        if path.dropLast().last == .review && (screen == .yourName || screen == .idDetails) {
            path.removeLast()
            return
        }
        go(FlowRouting.afterCompleting(screen, session: session, mode: mode))
    }

    // MARK: Status

    /// Reads the case every `interval` until it reaches a final status. Errors
    /// show on the screen and retry on the same interval.
    func pollStatus(every interval: Duration = .seconds(5)) async {
        guard let caseId else {
            statusError = FlowError.noCase.message(using: copy)
            return
        }
        while !Task.isCancelled {
            do {
                let latest = try await client.getCase(id: caseId)
                verificationCase = latest
                statusError = nil
                if !FlowRouting.shouldKeepPolling(status: latest.status) { return }
            } catch {
                statusError = message(for: error)
                if finished { return }
            }
            try? await Task.sleep(for: interval)
        }
    }

    /// Status's "Update & resubmit".
    func resubmit() {
        mode = .resume
        path = [.checklist]
    }

    // MARK: Ending

    /// The close button. On the status screen the subject has finished;
    /// anywhere else they left before submitting.
    func close() {
        if path.last == .status, let caseId {
            finish(.completed(caseId: caseId, status: verificationCase?.status ?? session?.caseStatus ?? ""))
        } else {
            finish(.cancelled)
        }
    }

    func failWithoutCamera() {
        finish(.failed(.noCamera))
    }

    /// The text a screen shows for an error, or nil when the error ended the
    /// flow (a dead session) or was a cancellation.
    func message(for error: Error) -> String? {
        if error is CancellationError { return nil }
        if let error = error as? FlowError { return error.message(using: copy) }
        if let apiError = error as? APIError {
            if let failure = IdentifiedError(apiError: apiError) {
                finish(.failed(failure))
                return nil
            }
            return apiError.message
        }
        return error.localizedDescription
    }

    private func finish(_ result: IdentifiedResult) {
        guard !finished else { return }
        finished = true
        selfieUploadProgress = nil
        capturedItems.removeAll()
        onFinish(result)
    }

    // MARK: Navigation

    /// A concurrent edit makes the server refuse a save with "verification
    /// details changed" (a 500): refetch the session so the subject's retry
    /// starts from what is saved, then report the error as usual.
    private func save(_ patch: MetadataPatch) async throws {
        do {
            try await client.saveMetadata(patch)
        } catch let APIError.http(status, message) where status == 500 && message.localizedCaseInsensitiveContains("verification details changed") {
            if let latest = try? await client.currentSession() { session = latest }
            throw APIError.http(status: status, message: message)
        }
    }

    /// Metadata saves refetch the session, so the next screen's guard sees
    /// the names and details just saved.
    private func refetchAndComplete(_ screen: FlowScreen, cameraRequested: Bool = false) async throws {
        let sourcePath = path
        let previousCaseId = caseId
        let latest = try await client.currentSession()
        try requireCurrentOperation(sourcePath)
        session = latest
        if cameraRequested, let previousCaseId, latest.caseId == previousCaseId, latest.consentRecorded == true,
           let docType = FlowRouting.cameraDocumentAfterIDDetails(session: latest, mode: mode) {
            go(.documents(startAt: docType, openCamera: true))
        } else {
            completed(screen)
        }
    }

    private func go(_ destination: Destination) {
        switch destination {
        case .checklist: path = [.checklist]
        case .status: path = [.status]
        default: path.append(FlowRoute(destination))
        }
    }
}
