import Foundation

/// `frontend/src/pages/Review.tsx`.
package enum ReviewInput {
    package static func displayDOB(_ value: String, language: String) -> String? {
        guard let date = try? Date(value, strategy: .iso8601.year().month().day()) else { return nil }
        let locale = Locale(identifier: language == "fr" ? "fr-FR" : "en-GB")
        return date.formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).day().month(.abbreviated).year())
    }

    package static func isValidEmail(_ value: String) -> Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines).range(of: #"^\S+@\S+\.\S+$"#, options: .regularExpression) != nil
    }
}
