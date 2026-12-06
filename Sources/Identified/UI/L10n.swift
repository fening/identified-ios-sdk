import Foundation
import IdentifiedCore

func flowLanguageLabel(_ tag: String) -> String {
    switch tag {
    case "en": "English"
    case "fr": "Français"
    default: Locale(identifier: tag).localizedString(forIdentifier: tag) ?? tag
    }
}

/// A bundled translation for one verification presentation.
struct L10n: Sendable {
    static let application = L10n(preferredLanguages: Locale.preferredLanguages)
    let language: String
    let locale: Locale
    private let bundle: Bundle

    init(preferredLanguages: [String]) {
        let resources = Self.localizedResources(preferredLanguages: preferredLanguages)
        language = resources.language
        locale = resources.locale
        bundle = resources.bundle
    }

    static func localizedResources(preferredLanguages: [String]) -> (bundle: Bundle, language: String, locale: Locale) {
        for identifier in preferredLanguages + ["en"] {
            let language = identifier.split(whereSeparator: { $0 == "-" || $0 == "_" }).first?.lowercased() ?? ""
            if let url = Bundle.module.url(forResource: language, withExtension: "lproj"),
               let bundle = Bundle(url: url) {
                return (bundle, language, Locale(identifier: identifier))
            }
        }
        return (Bundle.module, "en", Locale(identifier: "en"))
    }

    func string(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: string(key), locale: locale, arguments: arguments)
    }

    struct ContactCopy {
        let title: String
        let confirmed: String
        let field: String
        let verify: String
        let change: String
        let required: String
    }

    func contact(_ channel: ContactChannel) -> ContactCopy {
        switch channel {
        case .email: ContactCopy(
            title: string("contact.email.title"), confirmed: string("contact.email.confirmed"),
            field: string("contact.email.field"), verify: string("contact.email.verify"),
            change: string("contact.email.change"), required: string("contact.email.required")
        )
        case .phone: ContactCopy(
            title: string("contact.phone.title"), confirmed: string("contact.phone.confirmed"),
            field: string("contact.phone.field"), verify: string("contact.phone.verify"),
            change: string("contact.phone.change"), required: string("contact.phone.required")
        )
        }
    }

    /// The line under the title: who asked, or where the code went.
    func contactSubtitle(_ channel: ContactChannel, brand: String) -> String {
        switch channel {
        case .email: format("contact.email.subtitle", brand)
        case .phone: string("contact.phone.subtitle")
        }
    }

    func contactSent(_ channel: ContactChannel, destination: String) -> String {
        switch channel {
        case .email: format("contact.email.sent", destination)
        case .phone: format("contact.phone.sent", destination)
        }
    }

    func contactVerified(_ channel: ContactChannel, destination: String) -> String {
        switch channel {
        case .email: format("contact.email.verified", destination)
        case .phone: format("contact.phone.verified", destination)
        }
    }

    /// The line under an ID type on "Provide an ID".
    func idTypeDetail(_ key: String) -> String {
        switch key {
        case "national_id": string("id.option.national_id.detail")
        case "passport": string("id.option.passport.detail")
        case "drivers_license": string("id.option.drivers_license.detail")
        case "state_id": string("id.option.state_id.detail")
        case "permanent_resident_card": string("id.option.permanent_resident_card.detail")
        case "work_permit": string("id.option.work_permit.detail")
        default: ""
        }
    }

    func idType(_ key: String) -> String {
        switch key {
        case "national_id": string("id.option.national_id")
        case "passport": string("id.option.passport")
        case "drivers_license": string("id.option.drivers_license")
        case "state_id": string("id.option.state_id")
        case "permanent_resident_card": string("id.option.permanent_resident_card")
        case "work_permit": string("id.option.work_permit")
        default: IDDetailsInput.label(for: key)
        }
    }

    func proofType(_ type: ProofOfAddressPolicy.AcceptedType) -> (label: String, hint: String?) {
        guard language == "fr" else { return (type.label, type.hint) }
        switch type.key {
        case "utility_bill": return (string("poa.type.utility_bill"), string("poa.type.utility_bill.hint"))
        case "bank_statement": return (string("poa.type.bank_statement"), string("poa.type.bank_statement.hint"))
        case "tenancy_agreement": return (string("poa.type.tenancy_agreement"), string("poa.type.tenancy_agreement.hint"))
        case "tax_document": return (string("poa.type.tax_document"), string("poa.type.tax_document.hint"))
        case "government_letter": return (string("poa.type.government_letter"), string("poa.type.government_letter.hint"))
        default: return (type.label, type.hint)
        }
    }
}

#if os(iOS)
import SwiftUI

private struct VerificationCopyKey: EnvironmentKey {
    static let defaultValue = L10n.application
}

extension EnvironmentValues {
    var verificationCopy: L10n {
        get { self[VerificationCopyKey.self] }
        set { self[VerificationCopyKey.self] = newValue }
    }
}
#endif
