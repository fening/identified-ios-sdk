import IdentifiedCore

/// `DOC_LABELS` in `frontend/src/lib/flow.ts`. An unknown type shows its key,
/// as on the web.
enum DocLabel {
    static func text(_ docType: String, copy: L10n = .application) -> String {
        switch docType {
        case DocType.governmentId: copy.string("doc.government_id")
        case DocType.licenseFront: copy.string("doc.license_front")
        case DocType.licenseBack: copy.string("doc.license_back")
        case DocType.selfie: copy.string("doc.selfie")
        case DocType.proofOfAddress: copy.string("doc.proof_of_address")
        default: docType
        }
    }
}
