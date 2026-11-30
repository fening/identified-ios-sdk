import IdentifiedCore

/// A screen on the flow's navigation stack. Entry is the stack's root and so
/// has no route.
enum FlowRoute: Hashable {
    case consent
    case checklist
    case yourName
    case idDetails
    /// `startAt` nil means the first document step.
    case documents(startAt: String?, openCamera: Bool = false)
    case selfie
    case proofOfAddress
    case contactEmail
    case contactPhone
    case review
    case status

    init(_ destination: Destination) {
        switch destination {
        case .yourName: self = .yourName
        case .idDetails: self = .idDetails
        case let .documents(startAt, openCamera): self = .documents(startAt: startAt, openCamera: openCamera)
        case .selfie: self = .selfie
        case .proofOfAddress: self = .proofOfAddress
        case .contactEmail: self = .contactEmail
        case .contactPhone: self = .contactPhone
        case .review: self = .review
        case .checklist: self = .checklist
        case .status: self = .status
        }
    }
}

#if os(iOS)
extension FlowRoute {
    /// Consent can return to the welcome screen. The first intake screen
    /// after consent is a root, including when the checklist is skipped.
    func showsBack(pathDepth: Int) -> Bool {
        switch self {
        case .checklist, .status: false
        case .yourName, .idDetails: pathDepth > 1
        default: true
        }
    }
}
#endif
