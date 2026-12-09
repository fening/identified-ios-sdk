import IdentifiedCore
import Testing

@Test(arguments: [
    "Personal ID Number\nGHA-123456789-0",
    "ｇｈａ – 123456789 – 0",
    "PERSONAL ID NO. GHA1234567890",
    "GHA 123 456 789 0",
    "GHA123456789-0",
    "IDGHAAB12345671GHA1234567890<<\n9001011F3401011GHA<<<<<<<<<<<6",
    "IDGHAAB12345671GHA1234567890<<\n\n9001011F3401011GHA<<<<LLLKLLL<L6",
])
func extractsOnlyAnExplicitGhanaPersonalPIN(_ text: String) {
    #expect(GhanaCardPIN.extract(from: text) == "GHA-123456789-0")
    #expect(GhanaCardPIN.extract(from: "GHA-123456789-A") == "GHA-123456789-A")
}

@Test(arguments: [
    "1234567890",
    "IDGHAAB12345671<<<<<<<<<<<<<<<\n9001011F3401011GHA<<<<<<<<<<<4",
    "IDGHAAB123456711234567890<<<<<\n9001011F3401011GHA<<<<<<<<<<<1",
    "IDGHAAB12345671GHA1234567890<<\n9001011F3401011GHA<<<<<<<<<<<3",
    "9001011F3401011 GHA 1234567890",
    "IDGHAAB12345671 GHA1234567890 AA",
    "GHA-12345678-0",
    "GHA-123456789-01",
    "GHA-123456789-0\nGHA-123456789-1",
])
func rejectsSerialsInvalidMRZAndAmbiguousPINs(_ text: String) {
    #expect(GhanaCardPIN.extract(from: text) == nil)
}
