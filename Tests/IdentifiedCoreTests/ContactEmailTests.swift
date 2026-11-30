import Foundation
import Testing
@testable import IdentifiedCore
import IdentifiedTestSupport

@Test func contactEmailRequestsUseTheHostedBearerToken() async throws {
    let transport = StubTransport(.json(202, ["data": ["challenge_id": "challenge-1", "expires_at": "2026-11-23T20:34:00Z"]]))
    let challenge = try await client(transport).requestContactCode(.email, destination: "ama@example.test")
    let request = try #require(transport.lastRequest)
    #expect(challenge.challengeId == "challenge-1")
    #expect(request.url?.path == "/api/contact/email/request")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok_123")
    #expect(request.value(forHTTPHeaderField: "X-API-Key") == nil)
    #expect(request.bodyString == #"{"email":"ama@example.test"}"#)
}

@Test func contactEmailVerificationUsesChallengeIDAndSixDigitCode() async throws {
    let transport = StubTransport(.json(200, ["data": ["verified": true, "destination": "ama@example.test"]]))
    let status = try await client(transport).verifyContactCode(.email, challengeId: "challenge-1", code: "012345")
    let request = try #require(transport.lastRequest)
    #expect(status.verified && status.destination == "ama@example.test")
    #expect(request.url?.path == "/api/contact/email/verify")
    #expect(request.bodyString == #"{"challenge_id":"challenge-1","code":"012345"}"#)
}

@Test func contactEmailStatusAndRateLimitAreDistinct() async throws {
    let statusTransport = StubTransport(.json(200, ["data": ["verified": false, "destination": ""]]))
    #expect(try await client(statusTransport).contactStatus(.email).verified == false)
    #expect(statusTransport.lastRequest?.url?.path == "/api/contact/email/status")
    let limited = StubTransport(.error(429, "too many contact codes; try later"))
    await #expect(throws: APIError.http(status: 429, message: "too many contact codes; try later")) {
        try await client(limited).requestContactCode(.email, destination: "ama@example.test")
    }
}

@Test func contactEmailRulesValidateCodeAndExpiry() {
    #expect(ContactRules.validEmail(" ama@example.test "))
    #expect(!ContactRules.validEmail("bad address@example.test"))
    #expect(ContactRules.validCode("012345"))
    #expect(!ContactRules.validCode("12345A"))
    #expect(ContactRules.normalizedCode("٠١٢٣٤٥") == "012345")
    #expect(ContactRules.normalizedCode("1 2 3 4 5 6 7") == "123456")
    #expect(ContactRules.expiry("2026-11-23T20:34:00.123456789Z") != nil)
}

@Test func phoneChallengeUsesPhonePayloadAndSessionAuthorization() async throws {
    let destination = try #require(ContactChannel.phone.normalizedDestination("+233 (20) 000-0000"))
    #expect(destination == "+233200000000")
    #expect(ContactChannel.phone.normalizedDestination("0200000000") == nil)
    let transport = StubTransport(.json(202, ["data": ["challenge_id": "sms-1", "expires_at": "2030-01-01T00:00:00Z"]]))
    let result = try await client(transport).requestContactCode(.phone, destination: destination)
    let request = try #require(transport.lastRequest)
    #expect(result.challengeId == "sms-1")
    #expect(request.url?.path == "/api/contact/phone/request")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok_123")
    #expect(request.bodyString == #"{"phone":"+233200000000"}"#)
}
