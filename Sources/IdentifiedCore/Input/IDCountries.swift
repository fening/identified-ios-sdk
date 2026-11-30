import Foundation

/// What a country's national ID is called and how its number looks.
package struct NationalIDSpec: Equatable, Sendable {
    package var label: String
    package var labelFr: String
    package var numberLabel: String
    package var numberLabelFr: String
    package var hint: String
    package var hintFr: String
    /// Set only where the format is certain; other countries take free text.
    package var pattern: String?
    package var caseInsensitive: Bool
    /// The registry that issues the ID, named in copy.
    package var registry: String?
}

package struct IDCountry: Equatable, Sendable {
    package var code: String
    package var name: String
    package var nameFr: String
    package var nationalID: NationalIDSpec

    package func name(language: String) -> String { language.hasPrefix("fr") ? nameFr : name }
    package func nationalIDLabel(language: String) -> String { language.hasPrefix("fr") ? nationalID.labelFr : nationalID.label }
    package func numberLabel(language: String) -> String { language.hasPrefix("fr") ? nationalID.numberLabelFr : nationalID.numberLabel }
    package func hint(language: String) -> String { language.hasPrefix("fr") ? nationalID.hintFr : nationalID.hint }
}

/// The countries a subject can pick as the issuer of their ID: every African
/// country, Ghana first by default. A copy of `frontend/src/lib/idCountries.ts`
/// and the backend's `africanIDCountries`; keep the three in step. The backend
/// treats `national_id` as a Ghana Card only for GH or no country.
package enum IDCountries {
    package static let defaultCode = "GH"

    private static let generic = NationalIDSpec(label: "National ID card", labelFr: "Carte nationale d’identité", numberLabel: "ID number", numberLabelFr: "Numéro de la pièce", hint: "Enter the number exactly as it is printed on your card.", hintFr: "Saisissez le numéro tel qu’il figure sur votre carte.", pattern: nil, caseInsensitive: false, registry: nil)

    private static let specific: [String: NationalIDSpec] = [
        "GH": NationalIDSpec(label: "Ghana Card", labelFr: "Ghana Card", numberLabel: "Ghana Card PIN", numberLabelFr: "Numéro de Ghana Card", hint: "Format: GHA-XXXXXXXXX-X (as printed on your Ghana Card)", hintFr: "Format GHA-XXXXXXXXX-X, tel qu’il figure sur votre Ghana Card", pattern: "^GHA-\\d{9}-[0-9A-Za-z]$", caseInsensitive: true, registry: "NIA"),
        "NG": NationalIDSpec(label: "National ID (NIN)", labelFr: "Carte d’identité nationale (NIN)", numberLabel: "NIN", numberLabelFr: "NIN", hint: "11 digits, on your NIN slip or ID card.", hintFr: "11 chiffres, sur votre fiche NIN ou votre carte.", pattern: "^\\d{11}$", caseInsensitive: false, registry: "NIMC"),
        "KE": NationalIDSpec(label: "National ID or Maisha Card", labelFr: "Carte d’identité ou Maisha Card", numberLabel: "ID number", numberLabelFr: "Numéro d’identité", hint: "The number on the front of your card.", hintFr: "Le numéro au recto de votre carte.", pattern: nil, caseInsensitive: false, registry: "IPRS"),
        "ZA": NationalIDSpec(label: "Smart ID card", labelFr: "Carte d’identité Smart ID", numberLabel: "ID number", numberLabelFr: "Numéro d’identité", hint: "13 digits, starting with your date of birth.", hintFr: "13 chiffres, commençant par votre date de naissance.", pattern: "^\\d{13}$", caseInsensitive: false, registry: "Home Affairs"),
        "RW": NationalIDSpec(label: "National ID", labelFr: "Carte d’identité nationale", numberLabel: "ID number", numberLabelFr: "Numéro d’identité", hint: "16 digits, on the front of your card.", hintFr: "16 chiffres, au recto de votre carte.", pattern: "^\\d{16}$", caseInsensitive: false, registry: "NIDA"),
        "EG": NationalIDSpec(label: "National ID card", labelFr: "Carte d’identité nationale", numberLabel: "National ID number", numberLabelFr: "Numéro national", hint: "14 digits, on the front of your card.", hintFr: "14 chiffres, au recto de votre carte.", pattern: "^\\d{14}$", caseInsensitive: false, registry: nil),
        "CI": NationalIDSpec(label: "Carte nationale d’identité", labelFr: "Carte nationale d’identité", numberLabel: "NNI", numberLabelFr: "NNI", hint: "Your national identification number, on the front of the card.", hintFr: "Votre numéro national d’identification, au recto de la carte.", pattern: nil, caseInsensitive: false, registry: "ONECI"),
    ]

    package static let all: [IDCountry] = [
        IDCountry(code: "DZ", name: "Algeria", nameFr: "Algérie", nationalID: generic),
        IDCountry(code: "AO", name: "Angola", nameFr: "Angola", nationalID: generic),
        IDCountry(code: "BJ", name: "Benin", nameFr: "Bénin", nationalID: generic),
        IDCountry(code: "BW", name: "Botswana", nameFr: "Botswana", nationalID: generic),
        IDCountry(code: "BF", name: "Burkina Faso", nameFr: "Burkina Faso", nationalID: generic),
        IDCountry(code: "BI", name: "Burundi", nameFr: "Burundi", nationalID: generic),
        IDCountry(code: "CV", name: "Cabo Verde", nameFr: "Cap-Vert", nationalID: generic),
        IDCountry(code: "CM", name: "Cameroon", nameFr: "Cameroun", nationalID: generic),
        IDCountry(code: "CF", name: "Central African Republic", nameFr: "République centrafricaine", nationalID: generic),
        IDCountry(code: "TD", name: "Chad", nameFr: "Tchad", nationalID: generic),
        IDCountry(code: "KM", name: "Comoros", nameFr: "Comores", nationalID: generic),
        IDCountry(code: "CG", name: "Congo", nameFr: "Congo", nationalID: generic),
        IDCountry(code: "CD", name: "Congo (DRC)", nameFr: "Congo (RDC)", nationalID: generic),
        IDCountry(code: "CI", name: "Côte d’Ivoire", nameFr: "Côte d’Ivoire", nationalID: specific["CI"]!),
        IDCountry(code: "DJ", name: "Djibouti", nameFr: "Djibouti", nationalID: generic),
        IDCountry(code: "EG", name: "Egypt", nameFr: "Égypte", nationalID: specific["EG"]!),
        IDCountry(code: "GQ", name: "Equatorial Guinea", nameFr: "Guinée équatoriale", nationalID: generic),
        IDCountry(code: "ER", name: "Eritrea", nameFr: "Érythrée", nationalID: generic),
        IDCountry(code: "SZ", name: "Eswatini", nameFr: "Eswatini", nationalID: generic),
        IDCountry(code: "ET", name: "Ethiopia", nameFr: "Éthiopie", nationalID: generic),
        IDCountry(code: "GA", name: "Gabon", nameFr: "Gabon", nationalID: generic),
        IDCountry(code: "GM", name: "Gambia", nameFr: "Gambie", nationalID: generic),
        IDCountry(code: "GH", name: "Ghana", nameFr: "Ghana", nationalID: specific["GH"]!),
        IDCountry(code: "GN", name: "Guinea", nameFr: "Guinée", nationalID: generic),
        IDCountry(code: "GW", name: "Guinea-Bissau", nameFr: "Guinée-Bissau", nationalID: generic),
        IDCountry(code: "KE", name: "Kenya", nameFr: "Kenya", nationalID: specific["KE"]!),
        IDCountry(code: "LS", name: "Lesotho", nameFr: "Lesotho", nationalID: generic),
        IDCountry(code: "LR", name: "Liberia", nameFr: "Liberia", nationalID: generic),
        IDCountry(code: "LY", name: "Libya", nameFr: "Libye", nationalID: generic),
        IDCountry(code: "MG", name: "Madagascar", nameFr: "Madagascar", nationalID: generic),
        IDCountry(code: "MW", name: "Malawi", nameFr: "Malawi", nationalID: generic),
        IDCountry(code: "ML", name: "Mali", nameFr: "Mali", nationalID: generic),
        IDCountry(code: "MR", name: "Mauritania", nameFr: "Mauritanie", nationalID: generic),
        IDCountry(code: "MU", name: "Mauritius", nameFr: "Maurice", nationalID: generic),
        IDCountry(code: "MA", name: "Morocco", nameFr: "Maroc", nationalID: generic),
        IDCountry(code: "MZ", name: "Mozambique", nameFr: "Mozambique", nationalID: generic),
        IDCountry(code: "NA", name: "Namibia", nameFr: "Namibie", nationalID: generic),
        IDCountry(code: "NE", name: "Niger", nameFr: "Niger", nationalID: generic),
        IDCountry(code: "NG", name: "Nigeria", nameFr: "Nigeria", nationalID: specific["NG"]!),
        IDCountry(code: "RW", name: "Rwanda", nameFr: "Rwanda", nationalID: specific["RW"]!),
        IDCountry(code: "ST", name: "São Tomé and Príncipe", nameFr: "Sao Tomé-et-Principe", nationalID: generic),
        IDCountry(code: "SN", name: "Senegal", nameFr: "Sénégal", nationalID: generic),
        IDCountry(code: "SC", name: "Seychelles", nameFr: "Seychelles", nationalID: generic),
        IDCountry(code: "SL", name: "Sierra Leone", nameFr: "Sierra Leone", nationalID: generic),
        IDCountry(code: "SO", name: "Somalia", nameFr: "Somalie", nationalID: generic),
        IDCountry(code: "ZA", name: "South Africa", nameFr: "Afrique du Sud", nationalID: specific["ZA"]!),
        IDCountry(code: "SS", name: "South Sudan", nameFr: "Soudan du Sud", nationalID: generic),
        IDCountry(code: "SD", name: "Sudan", nameFr: "Soudan", nationalID: generic),
        IDCountry(code: "TZ", name: "Tanzania", nameFr: "Tanzanie", nationalID: generic),
        IDCountry(code: "TG", name: "Togo", nameFr: "Togo", nationalID: generic),
        IDCountry(code: "TN", name: "Tunisia", nameFr: "Tunisie", nationalID: generic),
        IDCountry(code: "UG", name: "Uganda", nameFr: "Ouganda", nationalID: generic),
        IDCountry(code: "ZM", name: "Zambia", nameFr: "Zambie", nationalID: generic),
        IDCountry(code: "ZW", name: "Zimbabwe", nameFr: "Zimbabwe", nationalID: generic),
    ]

    /// The country for a saved or typed code; an unknown code is Ghana.
    package static func country(_ code: String?) -> IDCountry {
        let normalized = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return all.first { $0.code == normalized } ?? all.first { $0.code == defaultCode }!
    }

    /// Countries sorted by their name in the flow's language.
    package static func sorted(language: String) -> [IDCountry] {
        let locale = Locale(identifier: language)
        return all.sorted { $0.name(language: language).compare($1.name(language: language), locale: locale) == .orderedAscending }
    }

    /// Whether a national ID number fits the country's format, where one is known.
    package static func isValidNationalNumber(_ value: String, country: IDCountry) -> Bool {
        guard let pattern = country.nationalID.pattern else { return true }
        var options: String.CompareOptions = [.regularExpression]
        if country.nationalID.caseInsensitive { options.insert(.caseInsensitive) }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).range(of: pattern, options: options) != nil
    }
}
