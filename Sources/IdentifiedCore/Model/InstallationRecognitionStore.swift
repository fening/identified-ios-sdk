import Foundation

/// The random value lives in the host application's cache. A fresh installation
/// or a system cache purge starts recognition afresh.
package actor InstallationRecognitionStore {
    package static let shared = InstallationRecognitionStore(directory: FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask).first?
        .appendingPathComponent("cc.identified.recognition", isDirectory: true))
    private static let lifetime: TimeInterval = 30 * 24 * 60 * 60
    private let directory: URL?

    private struct Lease: Codable {
        let token: String
        let expiresAt: Date
    }

    package init(directory: URL?) {
        self.directory = directory
    }

    package func token(scope: String, now: Date = Date()) throws -> String {
        let file = try location(scope)
        if let bytes = try? Data(contentsOf: file),
           let lease = try? JSONDecoder().decode(Lease.self, from: bytes),
           isHexCode(lease.token), lease.expiresAt > now, lease.expiresAt <= now.addingTimeInterval(Self.lifetime) {
            return lease.token
        }
        let token = (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        let lease = Lease(token: token, expiresAt: now.addingTimeInterval(Self.lifetime))
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(lease).write(to: file, options: .atomic)
        return token
    }

    package func forget(scope: String) throws {
        let file = try location(scope)
        do {
            try FileManager.default.removeItem(at: file)
        } catch CocoaError.fileNoSuchFile {
            // A missing cache record already means there is nothing to reuse.
        }
    }

    private func location(_ scope: String) throws -> URL {
        guard let directory, isHexCode(scope) else { throw CocoaError(.fileWriteInvalidFileName) }
        return directory.appendingPathComponent(scope)
    }

    private func isHexCode(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
