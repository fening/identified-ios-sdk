import Foundation

package enum ContactChannel: String, CaseIterable, Sendable {
    case email
    case phone

    package var check: String { self == .email ? CheckType.contactEmail : CheckType.contactPhone }
    package var screen: FlowScreen { self == .email ? .contactEmail : .contactPhone }
    package var destination: Destination { self == .email ? .contactEmail : .contactPhone }

    package static func required(in checks: [String]) -> [Self] {
        allCases.filter { checks.contains($0.check) }
    }

    package func normalizedDestination(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if self == .email {
            return ContactRules.validEmail(trimmed) ? trimmed : nil
        }
        let number = trimmed.filter { !$0.isWhitespace && !["(", ")", "-"].contains($0) }
        guard number.range(of: #"^\+[1-9][0-9]{6,14}$"#, options: .regularExpression) != nil else { return nil }
        return number
    }
}

package struct ContactStatus: Decodable, Equatable, Sendable {
    package let verified: Bool
    package let destination: String
}

package struct ContactChallenge: Decodable, Equatable, Sendable {
    package let challengeId: String
    package let expiresAt: String
}

package enum ContactRules {
    package static let resendDelay: TimeInterval = 30

    package static func validEmail(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 254, !trimmed.contains(where: \.isWhitespace) else { return false }
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".") && !parts[1].hasSuffix(".")
    }

    package static func validCode(_ value: String) -> Bool {
        value.count == 6 && value.utf8.allSatisfy { (48...57).contains($0) }
    }

    package static func normalizedCode(_ value: String) -> String {
        String(value.compactMap { character -> Character? in
            guard let digit = character.wholeNumberValue, (0...9).contains(digit) else { return nil }
            return Character(String(digit))
        }.prefix(6))
    }

    package static func expiry(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }
}
