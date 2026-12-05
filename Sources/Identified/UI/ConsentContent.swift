import IdentifiedCore

struct ConsentSection: Equatable, Identifiable {
    let title: String
    let body: String
    let more: [String]
    var id: String { title }
}

/// The sections of `Consent.tsx`, built from what this session collects.
enum ConsentContent {
    static func brand(_ session: HostedSession, copy: L10n = .application) -> String {
        session.branding?.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? copy.string("consent.brand_fallback")
    }

    static func summary(_ session: HostedSession, copy: L10n) -> [(label: String, value: String)] {
        let flags = Flags(session)
        var collected = [copy.string("consent.summary.photos")]
        if flags.biometric { collected.append(copy.string("consent.summary.selfie")) }
        if flags.proofOfAddress { collected.append(copy.string("consent.summary.address")) }
        if session.requiredChecks.contains(CheckType.contactEmail) { collected.append(copy.string("consent.summary.email")) }
        if session.requiredChecks.contains(CheckType.contactPhone) { collected.append(copy.string("consent.summary.phone")) }
        let description = collected.count > 1
            ? copy.format("consent.summary.and", collected.dropLast().joined(separator: ", "), collected[collected.count - 1])
            : collected[0]
        let country = IDCountries.country(session.idDetails?.idCountry)
        let checked = country.nationalID.registry.map {
            copy.format("consent.summary.registry", country.name(language: copy.language), $0)
        } ?? copy.string("consent.summary.official")
        var rows = [
            (copy.string("consent.summary.collect"), description),
            (copy.string("consent.summary.checked"), checked),
        ]
        if flags.background { rows.append((copy.string("consent.summary.searched"), copy.string("consent.summary.sources"))) }
        rows.append((copy.string("consent.summary.shared"), copy.format("consent.summary.only", brand(session, copy: copy))))
        rows.append((copy.string("consent.summary.kept"), copy.string("consent.summary.years")))
        return rows
    }

    static func sections(_ session: HostedSession, copy: L10n = .application) -> [ConsentSection] {
        let brand = brand(session, copy: copy)
        // Opens a sentence, so "this business" becomes "This business" (the web leaves it lowercase).
        let sentenceBrand = brand.prefix(1).uppercased() + brand.dropFirst()
        let flags = Flags(session)
        var sections: [ConsentSection] = []

        let labels = session.requiredDocuments.map { DocLabel.text($0, copy: copy) }.joined(separator: ", ")
        let collected = labels.isEmpty
            ? copy.string("consent.collect.none")
            : labels + (flags.biometric ? copy.string("consent.collect.liveness") : "") + copy.string("consent.collect.tail")
        sections.append(ConsentSection(
            title: copy.string("consent.collect.title"),
            body: collected,
            more: [copy.string("consent.collect.more1"), copy.string("consent.collect.more2")]
                + (flags.proofOfAddress ? [copy.string("consent.collect.more3")] : [])
        ))

        if session.requiredChecks.contains(CheckType.contactEmail) {
            sections.append(ConsentSection(
                title: copy.string("consent.contact.title"), body: copy.string("consent.contact.body"),
                more: [copy.string("consent.contact.more")]
            ))
        }

        if session.requiredChecks.contains(CheckType.contactPhone) {
            sections.append(ConsentSection(
                title: copy.string("consent.phone.title"), body: copy.string("consent.phone.body"),
                more: [copy.string("consent.phone.more")]
            ))
        }

        if flags.biometric {
            sections.append(ConsentSection(
                title: copy.string("consent.biometric.title"),
                body: copy.string("consent.biometric.body"),
                more: [copy.string("consent.biometric.more1"), copy.string("consent.biometric.more2"), copy.string("consent.biometric.more3")]
            ))
        }

        if flags.background {
            sections.append(ConsentSection(
                title: copy.string("consent.background.title"),
                body: copy.string("consent.background.body"),
                more: [
                    copy.string("consent.background.more1"), copy.string("consent.background.more2"),
                    copy.string("consent.background.more3"), copy.string("consent.background.more4"),
                    copy.string("consent.background.more5"),
                ]
            ))
        }

        sections.append(ConsentSection(
            title: copy.string("consent.review.title"),
            body: copy.string("consent.review.body"),
            more: [copy.string("consent.review.more1"), copy.string("consent.review.more2")]
                + (flags.background ? [copy.string("consent.review.more3")] : [])
                + [copy.format("consent.review.more4", brand)]
        ))

        let andBackground = flags.background ? copy.string("consent.use.and_background") : ""
        sections.append(ConsentSection(
            title: copy.string("consent.use.title"),
            body: copy.format("consent.use.body", andBackground, brand, brand),
            more: [copy.format("consent.use.more1", brand), copy.format("consent.use.more4", brand),
                   copy.string("consent.use.more2"), copy.string("consent.use.more3")]
        ))

        sections.append(ConsentSection(
            title: copy.string("consent.protection.title"),
            body: copy.string("consent.protection.body"),
            more: [
                copy.string("consent.protection.more1"), copy.string("consent.protection.more2"),
                copy.string("consent.protection.more3"), copy.string("consent.protection.more4"),
            ]
        ))

        sections.append(ConsentSection(
            title: copy.string("consent.retention.title"),
            body: copy.string("consent.retention.body"),
            more: [
                copy.string("consent.retention.more1"),
                copy.format("consent.retention.more2", sentenceBrand, sentenceBrand, brand),
                copy.string("consent.retention.more3"),
            ]
        ))

        sections.append(ConsentSection(
            title: copy.string("consent.rights.title"),
            body: copy.string("consent.rights.body"),
            more: [
                copy.format("consent.rights.more1", brand), copy.format("consent.rights.more2", brand, brand),
                copy.string("consent.rights.more3"), copy.format("consent.rights.more4", brand),
            ]
        ))
        return sections
    }

    /// "identity and biometric data", for the agreement line.
    static func agreedData(_ session: HostedSession, copy: L10n = .application) -> String {
        let flags = Flags(session)
        let items = [copy.string("consent.data.identity")]
            + (flags.biometric ? [copy.string("consent.data.biometric")] : [])
            + (flags.background ? [copy.string("consent.data.background")] : [])
        guard let last = items.last, items.count > 1 else { return copy.format("consent.data.one", items[0]) }
        return copy.format("consent.data.many", items.dropLast().joined(separator: ", "), last)
    }

    private struct Flags {
        let biometric: Bool
        let background: Bool
        let proofOfAddress: Bool

        init(_ session: HostedSession) {
            let scopes = FlowRouting.consentScopes(session)
            biometric = scopes.contains("biometric")
            background = scopes.contains("background")
            proofOfAddress = session.requiredDocuments.contains(DocType.proofOfAddress)
        }
    }
}
