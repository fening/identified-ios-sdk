import Foundation
import Testing
@testable import Identified
import IdentifiedCore
import IdentifiedTestSupport

@MainActor
private final class Results {
    var all: [IdentifiedResult] = []
}

@MainActor
private func makeModel(_ replies: StubTransport.Reply...) -> (FlowModel, StubTransport, Results) {
    let transport = StubTransport()
    transport.enqueue(replies)
    let results = Results()
    let model = FlowModel(client: client(transport)) { results.all.append($0) }
    return (model, transport, results)
}

private func resumeSession() -> [String: Any] {
    Fixtures.sessionJSON([
        "case_id": "case-1", "case_status": "draft", "consent_recorded": true,
        "identity_name_complete": true, "first_name": "Ama", "last_name": "Mensah",
    ])
}

@MainActor @Test func aNewSessionOpensOnEntryAndBeginsWithConsent() async {
    let (model, _, _) = makeModel(.data(Fixtures.sessionJSON()))
    await model.load()
    #expect(model.stage == .ready)
    #expect(model.path.isEmpty)
    model.begin()
    #expect(model.path == [.consent])
}

@MainActor @Test func aCasePastIntakeOpensOnStatus() async {
    let (model, _, _) = makeModel(.data(Fixtures.sessionJSON(["case_id": "case-1", "case_status": "submitted", "consent_recorded": true])))
    await model.load()
    #expect(model.path == [.status])
}

@MainActor @Test func sessionLocaleRecordsTheFrenchPhoneAndMonitoringConsentVersions() async throws {
    let (model, transport, _) = makeModel(
        .data(Fixtures.sessionJSON([
            "flow_template": ["locale": "fr-CA"],
            "required_checks": ["contact_phone", "background_screening"],
            "watchlist_monitoring_offered": true,
        ])),
        .data([:]), .data(Fixtures.caseJSON()), .json(204, [:])
    )
    await model.load()
    model.begin()
    try await model.consent(allowMonitoring: true)
    #expect(model.consentVersion == "2026-11-23-native-fr-phone")
    #expect(transport.requests[1].bodyString.contains(#""version":"2026-11-23-native-fr-phone""#))
    #expect(transport.requests[3].bodyString.contains(#""version":"2026-11-24-watchlist-monitoring-fr""#))
}

@MainActor @Test func languageChoiceDoesNotChangeAnotherFlowOrExistingConsentScreen() async {
    let (first, _, _) = makeModel(.data(Fixtures.sessionJSON(["flow_template": ["locale": "fr-CA"]])))
    let (second, _, _) = makeModel(.data(Fixtures.sessionJSON(["flow_template": ["locale": "fr-FR"]])))
    await first.load()
    await second.load()
    first.selectLanguage("en")
    #expect(first.copy.language == "en")
    #expect(second.copy.language == "fr")
    first.begin()
    first.selectLanguage("fr")
    #expect(first.consentVersion == "2026-11-23-native")
    #expect(second.consentVersion == "2026-11-23-native-fr")
}

@MainActor @Test func publishedMessagesUseRegionalFallbackAndDoNotExpandConsentLanguages() async throws {
    let (model, _, _) = makeModel(.data(Fixtures.sessionJSON([
        "flow_template": [
            "locale": "fr-CA",
            "config": [
                "copy_locale": "en",
                "copy": ["entry_title": "Welcome", "entry_body": " Welcome to {{business}} "],
                "localized_copy": [
                    "fr": ["entry_title": "  Bienvenue  ", "entry_body": "  "],
                    "pt-BR": ["entry_title": "Boas-vindas"],
                ],
            ],
        ],
        "branding": ["display_name": "Example business"],
    ])))
    await model.load()
    #expect(model.availableLanguages == ["en", "fr", "pt-BR"])
    #expect(model.messageLocale == "fr")
    #expect(model.templateMessage(\.entryTitle) == "Bienvenue")
    #expect(model.templateMessage(\.entryBody) == "Welcome to Example business")
    #expect(model.templateMessage(\.checklistTitle) == nil)
    model.selectLanguage("pt-BR")
    #expect(model.templateMessage(\.entryTitle) == "Boas-vindas")
    #expect(model.consentVersion == "2026-11-23-native")
}

@Test func completionMessagesCannotReplaceAnOutcomeOrCorrectionRequest() {
    for status in ["submitted", "automated_review", "in_review", "manual_review"] {
        #expect(HostedSession.FlowTemplate.showsCompletionCopy(status: status))
    }
    for status in ["approved", "rejected", "closed", "changes_requested", "background_pending", "draft"] {
        #expect(!HostedSession.FlowTemplate.showsCompletionCopy(status: status))
    }
}

@MainActor @Test func anExpiredSessionEndsTheFlow() async {
    let (model, _, results) = makeModel(.error(401, "session expired"))
    await model.load()
    #expect(results.all == [.failed(.sessionExpired)])
}

@MainActor @Test func anUnreachableServiceOffersARetry() async {
    let (model, _, results) = makeModel(.error(503, "upstream unavailable"))
    await model.load()
    #expect(model.stage == .unavailable("upstream unavailable"))
    #expect(results.all.isEmpty)
}

@MainActor @Test func consentRecordsTheSessionsScopesThenCreatesTheCase() async throws {
    let (model, transport, _) = makeModel(.data(Fixtures.sessionJSON()), .data([:]), .data(Fixtures.caseJSON()))
    await model.load()
    model.begin()
    try await model.consent()
    #expect(model.path == [.checklist])
    #expect(model.caseId == "case-1")
    #expect(transport.requests[1].bodyString.contains(#""scopes":["identity","biometric"]"#))
    #expect(transport.requests[2].url?.path == "/api/verification/cases")
}

@MainActor @Test func newVerificationHonorsFrozenChecklistOmissionAfterConsent() async throws {
    let (model, transport, _) = makeModel(
        .data(Fixtures.sessionJSON([
            "collect_name": false,
            "flow_template": ["steps": ["consent", "id_details", "documents", "review", "status"],
                              "config": ["checklist_mode": "always"]],
        ])),
        .data([:]), .data(Fixtures.caseJSON())
    )
    await model.load()
    model.begin()
    #expect(model.path == [.consent])
    try await model.consent()
    #expect(model.path == [.idDetails])
    #expect(transport.requests.map { $0.url?.path } == [
        "/api/v1/sessions/current", "/api/v1/sessions/consent", "/api/verification/cases",
    ])
}

@MainActor @Test func publishedPassportIssuerMustBeSelectedBeforeSavingDetails() async throws {
    let session = Fixtures.sessionJSON([
        "flow_template": ["config": ["ask_passport_issuer": true, "allowed_passport_issuers": ["GBR", "GHA"]]],
    ])
    let (model, transport, _) = makeModel(.data(session), .data([:]), .data(session), .data([:]), .data(session))
    await model.load()
    await #expect(throws: FlowError.self) {
        try await model.saveIDDetails(dob: "1990-01-02", idType: "passport", idNumber: "TEST1234")
    }
    #expect(transport.requests.count == 1)
    await #expect(throws: FlowError.self) {
        try await model.saveIDDetails(dob: "1990-01-02", idType: "passport", idNumber: "TEST1234", passportIssuer: "USA")
    }
    #expect(transport.requests.count == 1)
    try await model.saveIDDetails(dob: "1990-01-02", idType: "passport", idNumber: "TEST1234", passportIssuer: "other")
    #expect(transport.requests[1].bodyString.contains(#""passport_issuer":"other""#))
    try await model.saveIDDetails(dob: "1990-01-02", idType: "state_id", idNumber: "TEST5678", passportIssuer: "GBR")
    #expect(!transport.requests[3].bodyString.contains("passport_issuer"))
}

@MainActor @Test func idFileUploadIsScopedAndRetriesWithTheSameSourceAndUploadID() async throws {
    let session = Fixtures.sessionJSON([
        "case_id": "case-1", "case_status": "draft", "consent_recorded": true,
        "required_documents": ["government_id", "selfie"], "required_checks": ["id_document", "biometric_liveness"],
        "flow_template": ["config": ["allow_id_photo_upload": true]],
    ])
    let (model, transport, _) = makeModel(.data(session), .error(503, "Upload response lost"), .data([:]))
    await model.load()
    let photo = CapturedPhoto(data: Data("original-png".utf8), method: .fileUpload, mimeType: "image/png")
    #expect(model.canUploadIDPhoto(DocType.governmentId))
    #expect(!model.canUploadIDPhoto(DocType.licenseBack))
    await #expect(throws: FlowError.self) {
        try await model.upload(docType: DocType.selfie, data: photo.data, mimeType: photo.mimeType, captureMethod: photo.method)
    }
    #expect(transport.requests.count == 1)
    await #expect(throws: APIError.self) {
        try await model.upload(docType: DocType.governmentId, data: photo.data, mimeType: photo.mimeType,
                               captureMethod: photo.method, uploadID: photo.uploadID)
    }
    try await model.upload(docType: DocType.governmentId, data: photo.data, mimeType: photo.mimeType,
                           captureMethod: photo.method, uploadID: photo.uploadID)
    for req in transport.requests.dropFirst() {
        #expect(req.bodyString.contains("\"capture_source\"\r\n\r\nfile_upload"))
        #expect(req.bodyString.contains(photo.uploadID.uuidString))
        #expect(req.bodyString.contains("Content-Type: image/png"))
        #expect(req.bodyString.contains("original-png"))
    }
}

@MainActor @Test func watchlistMonitoringRecordsSeparateConsentAfterCaseCreationAndCanBeWithdrawn() async throws {
    let (model, transport, _) = makeModel(
        .data(Fixtures.sessionJSON(["watchlist_monitoring_offered": true, "required_checks": ["background_screening"]])),
        .data([:]), .data(Fixtures.caseJSON()), .json(204, [:]), .json(204, [:])
    )
    await model.load()
    model.begin()
    try await model.consent(allowMonitoring: true)
    #expect(model.path == [.checklist])
    #expect(model.canWithdrawMonitoring)
    #expect(transport.requests.map { $0.url?.path } == [
        "/api/v1/sessions/current", "/api/v1/sessions/consent", "/api/verification/cases",
        "/api/v1/sessions/watchlist-monitoring-consent",
    ])
    #expect(transport.requests[3].httpMethod == "POST")
    #expect(transport.requests[3].bodyString.contains(#""accepted":true"#))
    await model.withdrawMonitoring()
    #expect(transport.requests.last?.httpMethod == "DELETE")
    #expect(transport.requests.last?.url?.path == "/api/v1/sessions/watchlist-monitoring-consent")
    #expect(model.monitoringPreference == .withdrawn)
    #expect(!model.canWithdrawMonitoring)
}

@MainActor @Test func unconfirmedWatchlistMonitoringLeavesVerificationAvailable() async throws {
    let (model, _, _) = makeModel(
        .data(Fixtures.sessionJSON(["watchlist_monitoring_offered": true])),
        .data([:]), .data(Fixtures.caseJSON()), .error(503, "fixture unavailable")
    )
    await model.load()
    model.begin()
    try await model.consent(allowMonitoring: true)
    #expect(model.path == [.checklist])
    #expect(model.monitoringPreference == .unconfirmed)
    #expect(model.canWithdrawMonitoring)
}

@MainActor @Test func resumedVerificationCanWithdrawEvenWhenNewMonitoringConsentIsUnavailable() async {
    let (model, transport, _) = makeModel(
        .data(Fixtures.sessionJSON(["case_id": "case-1", "case_status": "approved", "watchlist_monitoring_enrolled": true])),
        .json(204, [:])
    )
    await model.load()
    #expect(model.path == [.status])
    #expect(model.canWithdrawMonitoring)
    await model.withdrawMonitoring()
    #expect(transport.requests.last?.httpMethod == "DELETE")
    #expect(model.monitoringPreference == .withdrawn)
}

@MainActor @Test func onAFirstRunEachSaveMovesToTheNextScreen() async throws {
    let named = Fixtures.sessionJSON(["first_name": "Ama", "last_name": "Mensah", "identity_name_complete": true])
    let (model, transport, _) = makeModel(
        .data(Fixtures.sessionJSON()), .data([:]), .data(Fixtures.caseJSON()),  // load, consent, case
        .data(Fixtures.caseJSON()),                                             // checklist
        .data([:]), .data(named)                                                // save name, refetch
    )
    await model.load()
    model.begin()
    try await model.consent()
    try await model.refreshForChecklist()
    model.continueFromChecklist()
    #expect(model.path == [.checklist, .yourName])
    try await model.saveName(first: "Ama", middle: "", last: "Mensah")
    #expect(model.path == [.checklist, .yourName, .idDetails])
    #expect(transport.requests[4].httpMethod == "PATCH")
    #expect(transport.requests[5].url?.path == "/api/v1/sessions/current")
}

@MainActor @Test func inResumeModeEachSaveReturnsToTheChecklist() async throws {
    let (model, _, _) = makeModel(
        .data(resumeSession()),
        .data(Fixtures.caseJSON()), .data(resumeSession()),  // checklist: case, then session
        .data([:]), .data(resumeSession())                   // save ID details, refetch
    )
    await model.load()
    model.begin()
    #expect(model.path == [.checklist])
    try await model.refreshForChecklist()
    #expect(model.mode == .resume)
    model.continueFromChecklist()
    #expect(model.path == [.checklist, .idDetails])
    try await model.saveIDDetails(dob: "1990-01-05", idType: "passport", idNumber: "G123")
    #expect(model.path == [.checklist])
}

@MainActor @Test func submittingSavesTheReportChoiceThenShowsStatus() async throws {
    let (model, transport, results) = makeModel(
        .data(resumeSession()), .data(Fixtures.caseJSON()), .data(resumeSession()),
        .data([:]), .data(["case_id": "case-1", "status": "submitted"])
    )
    await model.load()
    model.begin()
    try await model.refreshForChecklist()
    try await model.submit(reportOptIn: false, email: "ama@example.com")
    #expect(model.path == [.status])
    #expect(transport.requests[3].bodyString.contains(#""report_email":"""#))
    #expect(transport.requests[4].url?.path == "/api/verification/cases/case-1/submit")
    // Closing before the status screen's first poll must use the submit response.
    model.close()
    #expect(results.all == [.completed(caseId: "case-1", status: "submitted")])
}

@MainActor @Test func requiredEmailRechecksServerBeforeSubmitting() async throws {
    let session = Fixtures.sessionJSON(["case_id": "case-1", "case_status": "draft", "consent_recorded": true,
        "required_checks": ["id_document", "contact_email"]])
    let (model, transport, _) = makeModel(
        .data(session),
        .json(200, ["data": ["verified": false, "destination": ""]]),
        .json(200, ["data": ["verified": true, "destination": "ama@example.test"]]),
        .data([:]), .data(["case_id": "case-1", "status": "submitted"])
    )
    await model.load()
    await #expect(throws: FlowError.self) { try await model.submit(reportOptIn: false, email: "") }
    #expect(transport.requests.count == 2)
    #expect(transport.requests[1].url?.path == "/api/contact/email/status")
    try await model.submit(reportOptIn: false, email: "")
    #expect(transport.requests[2].url?.path == "/api/contact/email/status")
    #expect(transport.requests[4].url?.path == "/api/verification/cases/case-1/submit")
}

@MainActor @Test func requiredPhoneProofIsIndependentAndReturnsToTheExistingReviewScreen() async throws {
    let session = Fixtures.sessionJSON(["case_id": "case-1", "case_status": "draft", "consent_recorded": true,
        "required_checks": ["contact_phone", "contact_email"]])
    let email: StubTransport.Reply = .data(["verified": true, "destination": "ama@example.test"])
    let phone: StubTransport.Reply = .data(["verified": true, "destination": "+233200000000"])
    let (model, transport, _) = makeModel(
        .data(session), email, .data(["verified": false, "destination": ""]),
        phone, email, phone, .data([:]), .data(["case_id": "case-1", "status": "submitted"])
    )
    await model.load()
    model.path = [.review]
    await #expect(throws: FlowError.self) { try await model.submit(reportOptIn: false, email: "") }
    #expect(transport.requests.map { $0.url?.path } == [
        "/api/v1/sessions/current", "/api/contact/email/status", "/api/contact/phone/status",
    ])
    model.openContact(.phone)
    #expect(model.path == [.review, .contactPhone])
    _ = try await model.verifyContactCode(.phone, challengeId: "sms-1", code: "012345")
    #expect(transport.requests[3].url?.path == "/api/contact/phone/verify")
    model.continueAfterContact(.phone)
    #expect(model.path == [.review])
    try await model.submit(reportOptIn: false, email: "")
    #expect(model.path == [.status])
    #expect(transport.requests.last?.url?.path == "/api/verification/cases/case-1/submit")
}

@MainActor @Test func incompleteSelfieFramesNeverReachTheServer() async throws {
    let (model, transport, _) = makeModel(.data(resumeSession()))
    await model.load()
    // Provide enough replies to expose accidental requests without crashing the stub.
    transport.enqueue([.json(200, [:]), .data(["check_type": "biometric_face_match", "status": "completed"])])
    await #expect(throws: (any Error).self) {
        try await model.uploadSelfie([SelfieRole.center: CapturedPhoto(data: Data([1]), method: .manual)])
    }
    #expect(transport.requests.count == 1)
}

@MainActor @Test func selfieFramesUploadCentreLastThenRunTheCheck() async throws {
    let (model, transport, _) = makeModel(
        .data(resumeSession()), .data(Fixtures.caseJSON()), .data(resumeSession()),
        .json(200, ["success": true]), .json(200, ["success": true]), .json(200, ["success": true]),
        .data(["check_type": "biometric_face_match", "status": "completed"])
    )
    await model.load()
    model.begin()
    try await model.refreshForChecklist()
    try await model.uploadSelfie(Fixtures.selfiePhotos())
    let roles = transport.requests[3...5].map { $0.bodyString.contains("name=\"capture_role\"\r\n\r\ncenter") }
    #expect(roles == [false, false, true])
    let manual = transport.requests[3...5].map { $0.bodyString.contains("name=\"capture_source\"\r\n\r\ncamera_manual") }
    #expect(manual == [false, false, true])
    #expect(transport.requests[3...4].allSatisfy { $0.bodyString.contains("name=\"capture_source\"\r\n\r\ncamera_auto") })
    #expect(transport.requests[6].url?.path == "/api/verification/cases/case-1/checks/biometric")
    #expect(model.path == [.checklist])
}

@MainActor @Test func interruptedSelfieReusesThePendingFrameAndRetriesOnlyProcessingAfterAllUploads() async throws {
    let (model, transport, _) = makeModel(
        .data(resumeSession()),
        .json(201, ["success": true]), .error(503, "Upload interrupted"),
        .json(201, ["success": true]), .json(201, ["success": true]), .error(503, "Processing unavailable"),
        .data(["check_type": "biometric_face_match", "status": "passed"])
    )
    transport.enqueue(Array(repeating: .error(503, "Unexpected duplicate upload"), count: 5))
    await model.load()
    model.path = [.selfie]
    let frames = Fixtures.selfiePhotos()
    await #expect(throws: APIError.self) { try await model.uploadSelfie(frames) }
    #expect(model.capturedItems.isEmpty)
    await #expect(throws: APIError.self) { try await model.uploadSelfie(frames) }
    #expect(model.capturedItems.isEmpty)
    try await model.uploadSelfie(frames)
    let uploads = transport.requests.filter { $0.url?.path.hasSuffix("/documents") == true }
    #expect(uploads.count == 4)
    let field = "name=\"client_upload_id\"\r\n\r\n"
    let ids = uploads.compactMap { $0.bodyString.components(separatedBy: field).dropFirst().first?.components(separatedBy: "\r\n").first }
    #expect(ids.count == 4)
    #expect(Set(ids).count == 3)
    if ids.count == 4 { #expect(ids[1] == ids[2]) }
    #expect(transport.requests.filter { $0.url?.path.hasSuffix("/checks/biometric") == true }.count == 2)
    #expect(model.capturedItems.count == 1)
}

@MainActor @Test func aDeadSessionMidFlowEndsTheFlowInsteadOfShowingAnError() async throws {
    let (model, _, results) = makeModel(.data(resumeSession()), .error(401, "invalid session token"))
    await model.load()
    model.begin()
    do {
        try await model.refreshForChecklist()
        Issue.record("expected an error")
    } catch {
        #expect(model.message(for: error) == nil)
    }
    #expect(results.all == [.failed(.sessionInvalid)])
}

@MainActor @Test func aConcurrentEditRefetchesTheSessionBeforeTheRetry() async {
    let renamed = Fixtures.sessionJSON(["first_name": "Akosua"])
    let (model, transport, _) = makeModel(.data(Fixtures.sessionJSON()), .error(500, "verification details changed"), .data(renamed))
    await model.load()
    await #expect(throws: APIError.self) { try await model.saveName(first: "Ama", middle: "", last: "Mensah") }
    #expect(model.session?.firstName == "Akosua")
    #expect(transport.requests.count == 3)
}

@MainActor @Test func otherErrorsComeBackAsTheServersMessage() async {
    let (model, _, results) = makeModel()
    #expect(model.message(for: APIError.http(status: 400, message: "selfie is required")) == "selfie is required")
    #expect(results.all.isEmpty)
}

@MainActor @Test func pollingStopsOnAFinalStatus() async {
    let (model, transport, _) = makeModel(
        .data(Fixtures.sessionJSON(["case_id": "case-1", "case_status": "submitted", "consent_recorded": true])),
        .data(Fixtures.caseJSON(status: "submitted")),
        .error(502, "bad gateway"),
        .data(Fixtures.caseJSON(status: "approved"))
    )
    await model.load()
    await model.pollStatus(every: .zero)
    #expect(model.verificationCase?.status == "approved")
    #expect(model.statusError == nil)
    #expect(transport.requests.count == 4)
}

@MainActor @Test func closingOnStatusCompletesAndElsewhereCancels() async {
    let (onStatus, _, statusResults) = makeModel(.data(Fixtures.sessionJSON(["case_id": "case-1", "case_status": "approved", "consent_recorded": true])))
    await onStatus.load()
    onStatus.close()
    onStatus.close()
    #expect(statusResults.all == [.completed(caseId: "case-1", status: "approved")])

    let (onEntry, _, entryResults) = makeModel(.data(Fixtures.sessionJSON()))
    await onEntry.load()
    onEntry.close()
    #expect(entryResults.all == [.cancelled])
}

@MainActor @Test func reviewReadsTheCase() async throws {
    let (model, transport, _) = makeModel(.data(resumeSession()), .data(Fixtures.caseJSON(status: "documents_pending")))
    await model.load()
    try await model.loadCase()
    #expect(model.verificationCase?.status == "documents_pending")
    #expect(transport.requests[1].url?.path == "/api/verification/cases/case-1")
}
