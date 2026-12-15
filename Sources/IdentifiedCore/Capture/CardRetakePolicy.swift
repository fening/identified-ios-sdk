import Foundation

/// What to do with an ID photo after checking it for a card. Mirrors the hosted
/// web flow (CameraCapture's cardCheck): a photo with no card is retaken, and
/// after `retakesBeforeReview` failed retakes the applicant may keep it. The
/// upload then sends `card_not_detected=true` and the case goes to manual
/// review, so a detector that misses a real card never strands anyone.
package enum CardPhotoCheck: Equatable, Sendable {
    /// A card was found, the photo could not be analysed, or no check applies.
    case accepted
    /// No card: this photo cannot be kept; take another.
    case retakeRequired
    /// Still no card after the retakes offered: keep it, flagged for review.
    case keepForReview

    package var cardNotDetected: Bool { self == .keepForReview }
}

package enum CardRetakePolicy {
    package static let retakesBeforeReview = 2

    /// `cardFound` is nil when the still could not be analysed, which never
    /// blocks a capture. `previousMisses` counts card-less photos already taken
    /// at this step.
    package static func check(cardFound: Bool?, previousMisses: Int, exempt: Bool) -> CardPhotoCheck {
        guard !exempt, cardFound == false else { return .accepted }
        return previousMisses < retakesBeforeReview ? .retakeRequired : .keepForReview
    }

    /// A Ghana Card is checked against the NIA registry, not photographed, so
    /// its card photos are not checked. Same rule as the hosted flow.
    package static func isExempt(idType: String?, idCountry: String?) -> Bool {
        guard idType == "national_id" else { return false }
        guard let country = idCountry?.trimmingCharacters(in: .whitespaces), !country.isEmpty else { return true }
        return country.uppercased() == "GH"
    }
}
