import Foundation
import Testing
@testable import IdentifiedCore

@Test func installationRecognitionReusesOnlyCurrentTokensForTheSameScope() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = InstallationRecognitionStore(directory: directory)
    let firstScope = String(repeating: "ab", count: 32)
    let secondScope = String(repeating: "cd", count: 32)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let first = try await store.token(scope: firstScope, now: now)
    #expect(first.count == 64)
    #expect(try await store.token(scope: firstScope, now: now.addingTimeInterval(60)) == first)
    #expect(try await store.token(scope: secondScope, now: now) != first)
    let renewed = try await store.token(scope: firstScope, now: now.addingTimeInterval(30 * 24 * 60 * 60))
    #expect(renewed != first)
    try await store.forget(scope: firstScope)
    try await store.forget(scope: firstScope)
    #expect(try await store.token(scope: firstScope, now: now) != renewed)
}
