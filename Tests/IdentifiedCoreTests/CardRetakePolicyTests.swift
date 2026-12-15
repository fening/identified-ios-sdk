import Testing
@testable import IdentifiedCore

@Test func aCardlessPhotoMustBeRetaken() {
    #expect(CardRetakePolicy.check(cardFound: false, previousMisses: 0, exempt: false) == .retakeRequired)
    #expect(CardRetakePolicy.check(cardFound: false, previousMisses: 1, exempt: false) == .retakeRequired)
}

@Test func afterTwoFailedRetakesThePhotoIsKeptForReview() {
    let check = CardRetakePolicy.check(cardFound: false, previousMisses: CardRetakePolicy.retakesBeforeReview, exempt: false)
    #expect(check == .keepForReview)
    #expect(check.cardNotDetected)
}

@Test func aPhotoWithACardIsAccepted() {
    #expect(CardRetakePolicy.check(cardFound: true, previousMisses: 2, exempt: false) == .accepted)
    #expect(!CardPhotoCheck.accepted.cardNotDetected)
}

@Test func aStillThatCannotBeAnalysedIsNeverBlocked() {
    #expect(CardRetakePolicy.check(cardFound: nil, previousMisses: 0, exempt: false) == .accepted)
}

@Test func aGhanaCardIsNotChecked() {
    #expect(CardRetakePolicy.isExempt(idType: "national_id", idCountry: "GH"))
    #expect(CardRetakePolicy.isExempt(idType: "national_id", idCountry: nil))
    #expect(!CardRetakePolicy.isExempt(idType: "national_id", idCountry: "KE"))
    #expect(!CardRetakePolicy.isExempt(idType: "drivers_license", idCountry: "GH"))
    #expect(CardRetakePolicy.check(cardFound: false, previousMisses: 0, exempt: true) == .accepted)
}
