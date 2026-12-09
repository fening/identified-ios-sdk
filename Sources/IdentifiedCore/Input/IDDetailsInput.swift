import Foundation

package struct IDTypeOption: Equatable, Sendable {
    package var key: String
    package var label: String
}

/// `frontend/src/pages/IdDetails.tsx` and `lib/extractedIdentity.ts`.
package enum IDDetailsInput {
    package static let nationalID = "national_id"
    package static let passport = "passport"
    package static let otherPassportIssuer = "other"

    package static func passportIssuerOptions(session: HostedSession?, idType: String?) -> [String] {
        guard idType == passport, session?.flowTemplate?.config?.askPassportIssuer == true,
              let codes = session?.flowTemplate?.config?.allowedPassportIssuers, !codes.isEmpty
        else { return [] }
        return codes + [otherPassportIssuer]
    }

    package static func passportIssuerName(_ code: String, locale: Locale) -> String {
        guard let region = Locale(identifier: "und_\(code)").region?.identifier, region.count == 2 else { return code }
        return locale.localizedString(forRegionCode: region) ?? code
    }

    package static let catalogue = [
        IDTypeOption(key: nationalID, label: "Ghana Card"),
        IDTypeOption(key: passport, label: "Passport"),
        IDTypeOption(key: "drivers_license", label: "Driver's License"),
        IDTypeOption(key: "state_id", label: "State ID"),
        IDTypeOption(key: "permanent_resident_card", label: "Permanent Resident Card"),
        IDTypeOption(key: "work_permit", label: "Work Permit"),
    ]

    package enum Problem: Equatable, Sendable {
        case missingDateOfBirth
        case missingType
        case invalidGhanaCard
        /// A national ID number that does not fit its country's known format.
        case invalidNationalNumber
    }

    private static let faceMatchOnly: Set<String> = ["state_id", "permanent_resident_card", "work_permit"]
    /// US documents. Every issuing country here is African, so they appear only
    /// when the profile names them, never by default.
    private static let explicitOnly: Set<String> = ["state_id", "permanent_resident_card"]

    /// Return the allowed catalogue entries that this session can verify.
    package static func options(allowed: [String], requiredChecks: [String] = []) -> [IDTypeOption] {
        let faceMatchRequired = requiredChecks.contains(CheckType.biometricFaceMatch)
        return catalogue.filter {
            (allowed.isEmpty ? !explicitOnly.contains($0.key) : allowed.contains($0.key)) &&
            (faceMatchRequired || !faceMatchOnly.contains($0.key))
        }
    }

    /// The display label sent as `id_type_display`.
    package static func label(for key: String) -> String {
        catalogue.first { $0.key == key }?.label
            ?? key.split(separator: "_").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    /// Match the hosted flow's editable Ghana Card PIN format.
    package static func formatGhanaCardPIN(_ value: String) -> String {
        let compact = value.precomposedStringWithCompatibilityMapping.uppercased()
            .replacingOccurrences(of: #"[\s\p{Pd}−]"#, with: "", options: .regularExpression)
        if compact.isEmpty || compact == "G" || compact == "GH" || compact == "GHA" { return compact }
        let number = compact.hasPrefix("GHA") ? String(compact.dropFirst(3)) : compact
        guard number.range(of: #"^(?:[0-9]{1,9}|[0-9]{9}[A-Z0-9])$"#, options: .regularExpression) != nil else { return value }
        return number.count == 10 ? "GHA-\(number.prefix(9))-\(number.suffix(1))" : "GHA-\(number)"
    }

    package static func isValidGhanaCard(_ value: String) -> Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"^GHA-\d{9}-[0-9A-Za-z]$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The web's checks, in its order. An empty number is not checked here:
    /// the screen keeps Continue disabled until there is one, as the web's
    /// `required` attribute does.
    /// `country` nil is Ghana, as it is on the backend.
    package static func validate(dob: Date?, idType: String?, idNumber: String, country: String? = nil) -> Problem? {
        if dob == nil { return .missingDateOfBirth }
        guard let idType, !idType.isEmpty else { return .missingType }
        guard idType == nationalID else { return nil }
        let issuer = IDCountries.country(country)
        if issuer.code == IDCountries.defaultCode { return isValidGhanaCard(idNumber) ? nil : .invalidGhanaCard }
        return IDCountries.isValidNationalNumber(idNumber, country: issuer) ? nil : .invalidNationalNumber
    }

    /// The display label sent as `id_type_display`: the country's own name
    /// for its national ID, otherwise the catalogue label.
    package static func label(for key: String, country: String?) -> String {
        key == nationalID && country != nil ? IDCountries.country(country).nationalID.label : label(for: key)
    }

    /// `YYYY-MM-DD` for the calendar day the subject picked, in their time zone.
    package static func dobString(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
        return String(format: "%04ld-%02ld-%02ld", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    package static func date(fromDOB value: String) -> Date? {
        let pieces = value.split(separator: "-").compactMap { Int($0) }
        guard pieces.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: pieces[0], month: pieces[1], day: pieces[2]))
    }
}
