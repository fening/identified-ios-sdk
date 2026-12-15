import Foundation

/// Records the native consent wording and language shown to the applicant.
package enum ConsentVersion {
    package static let current = "2026-11-23-native"

    package static func localized(language: String, requiresPhone: Bool = false) -> String {
        current + (language == "fr" ? "-fr" : "") + (requiresPhone ? "-phone" : "")
    }
}

/// `model.DocType*` on the backend.
package enum DocType {
    package static let governmentId = "government_id"
    package static let licenseFront = "license_front"
    package static let licenseBack = "license_back"
    package static let selfie = "selfie"
    package static let proofOfAddress = "proof_of_address"

    package static func isGovernmentIDPhoto(_ type: String) -> Bool {
        type == governmentId || type == licenseFront || type == licenseBack
    }
}

package enum DocumentCaptureSource: String, Sendable {
    case automatic = "camera_auto"
    case manual = "camera_manual"
    case fileUpload = "file_upload"
}

package struct CapturedPhoto: Equatable, Sendable {
    package let uploadID = UUID()
    package let data: Data
    package let method: DocumentCaptureSource
    package let mimeType: String
    package let previewData: Data?
    package let originalDisplayAspect: Double?
    /// The card camera's check of this still: true when it found a card, false
    /// when it found none, nil when it was not checked (file uploads, or a still
    /// that could not be analysed).
    package let cardFound: Bool?
    /// The outcome of the card check at this step, set by the documents screen.
    package var cardCheck: CardPhotoCheck = .accepted

    package init(data: Data, method: DocumentCaptureSource, mimeType: String = "image/jpeg",
                 previewData: Data? = nil, originalDisplayAspect: Double? = nil, cardFound: Bool? = nil) {
        self.cardFound = cardFound
        self.data = data
        self.method = method
        self.mimeType = mimeType
        self.previewData = previewData
        self.originalDisplayAspect = originalDisplayAspect
    }
}

/// `model.CheckType*` on the backend.
package enum CheckType {
    package static let idDocument = "id_document"
    package static let biometricLiveness = "biometric_liveness"
    package static let biometricFaceMatch = "biometric_face_match"
    package static let backgroundScreening = "background_screening"
    package static let contactEmail = "contact_email"
    package static let contactPhone = "contact_phone"
}

/// `model.CaseStatus*` on the backend.
package enum CaseStatus {
    package static let draft = "draft"
    package static let intakeInProgress = "intake_in_progress"
    package static let documentsPending = "documents_pending"
    package static let biometricPending = "biometric_pending"
    package static let submitted = "submitted"
    package static let inReview = "in_review"
    package static let automatedReview = "automated_review"
    package static let backgroundPending = "background_pending"
    package static let manualReview = "manual_review"
    package static let changesRequested = "changes_requested"
    package static let approved = "approved"
    package static let rejected = "rejected"
    package static let closed = "closed"
    package static let expired = "expired"
    package static let revoked = "revoked"
}

/// The three frames of the selfie turn challenge.
package enum SelfieRole {
    package static let center = "center"
    package static let left = "left"
    package static let right = "right"
    package static let all: Set<String> = [center, left, right]
}
