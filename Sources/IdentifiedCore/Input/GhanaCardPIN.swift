import Foundation

/// Extracts a personal Ghana Card PIN from OCR text using the hosted scanner's
/// rules. The document number and country code in a TD1 MRZ are never a PIN.
package enum GhanaCardPIN {
    private static let printed = try! NSRegularExpression(
        pattern: #"(?:^|[^A-Z0-9])GHA[ \t-]*([0-9](?:[ \t]*[0-9]){8})[ \t-]*([A-Z0-9])(?![A-Z0-9])"#
    )
    private static let compact = #"^GHA[0-9]{9}[A-Z0-9]$"#
    private static let issuerLine = #"^[IAC][A-Z<]GHA"#
    private static let td1Line = #"^[A-Z0-9<]{30}$"#
    private static let secondLine = #"^[0-9]{7}[MFX<][0-9]{7}"#
    private static let fillerNoise = #"^[0-9]{7}[MFX<][0-9]{7}[A-Z<]{3}[<IKL]{9,13}[0-9]$"#
    private static let weights = [7, 3, 1]

    package static func extract(from text: String) -> String? {
        let lines = text.precomposedStringWithCompatibilityMapping.uppercased()
            .replacingOccurrences(of: #"\p{Dash}"#, with: "-", options: .regularExpression)
            .components(separatedBy: .newlines)
        var pins = Set<String>()
        let mrz = lines.map(withoutHorizontalSpace).filter { !$0.isEmpty }
        for line in lines {
            // OCR can drop the fillers next to the nationality on TD1 line 2.
            let compactLine = withoutHorizontalSpace(line)
            guard !line.contains("<"), !matches(secondLine, in: compactLine),
                  !(matches(td1Line, in: compactLine) && matches(issuerLine, in: compactLine)) else { continue }
            for match in printed.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                guard let digits = Range(match.range(at: 1), in: line),
                      let suffix = Range(match.range(at: 2), in: line) else { continue }
                pins.insert("GHA-\(withoutHorizontalSpace(String(line[digits])))-\(line[suffix])")
            }
        }
        for (first, second) in zip(mrz, mrz.dropFirst()) {
            guard matches(td1Line, in: first), matches(issuerLine, in: first),
                  validChecksum(first: first, second: second) else { continue }
            // The first 15 characters consist of the ID type, issuer, and
            // document number. Only a full GHA PIN in the optional data counts.
            for part in first.dropFirst(15).split(separator: "<") where matches(compact, in: String(part)) {
                pins.insert(IDDetailsInput.formatGhanaCardPIN(String(part)))
            }
        }
        return pins.count == 1 ? pins.first : nil
    }

    private static func validChecksum(first: String, second: String) -> Bool {
        var candidates = [second]
        if matches(fillerNoise, in: second) {
            // Vision may read the filler chevrons as I/K/L or miss a few.
            candidates.append(String(second.prefix(18)) + String(repeating: "<", count: 11) + second.suffix(1))
        }
        return candidates.contains { line in
            guard matches(td1Line, in: line), let check = line.last?.wholeNumberValue else { return false }
            let data = String(first.dropFirst(5)) + line.prefix(7)
                + line.dropFirst(8).prefix(7) + line.dropFirst(18).prefix(11)
            let sum = data.utf8.enumerated().reduce(0) { sum, entry in
                let (index, character) = entry
                let value = character == 60 ? 0 : Int(character) - (character < 65 ? 48 : 55)
                return sum + value * weights[index % weights.count]
            }
            return sum % 10 == check
        }
    }

    private static func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func withoutHorizontalSpace(_ text: String) -> String {
        text.filter { $0 != " " && $0 != "\t" }
    }
}
