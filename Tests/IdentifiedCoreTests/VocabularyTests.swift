import Testing
@testable import IdentifiedCore

@Test func nativeConsentVersionsIdentifyTheWording() {
    #expect(ConsentVersion.current == "2026-11-23-native")
    #expect(ConsentVersion.localized(language: "fr") == "2026-11-23-native-fr")
}

@Test func vocabularyMatchesTheBackendConstants() {
    #expect(DocType.governmentId == "government_id")
    #expect(DocType.licenseFront == "license_front")
    #expect(DocType.licenseBack == "license_back")
    #expect(DocType.selfie == "selfie")
    #expect(DocType.proofOfAddress == "proof_of_address")
    #expect(CheckType.backgroundScreening == "background_screening")
    #expect(CaseStatus.changesRequested == "changes_requested")
}
