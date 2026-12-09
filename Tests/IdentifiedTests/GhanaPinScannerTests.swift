@preconcurrency import CoreImage
import Foundation
import IdentifiedCore
import Testing
@testable import Identified

private let darkFrame = CameraFrame(image: CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 1080, height: 1920)))

@Test func ghanaPinGuideMatchesTheCenteredCoverPreview() {
    let crop = GhanaPinReader.guide(in: darkFrame.size)
    #expect(crop?.midX == 540)
    #expect(crop?.midY == 960)
    #expect(abs((crop?.width ?? 0) - 993.6) < 0.001)
    #expect(abs((crop?.height ?? 0) - 445.5) < 0.001)
}

@Test func ghanaPinReaderRejectsDarkFrameAndReadsSyntheticFront() {
    let reader = GhanaPinReader()
    #expect(reader.read(darkFrame) == .tooDark)
    #if DEBUG
    let frame = CameraFrame(image: FixtureScenes.ghanaPinCard())
    #expect(reader.read(frame) == .pin("GHA-234567890-1"))
    #endif
}

@Test func ghanaPinWorkerSlowsAfterFallbackAndManualTakesOver() {
    let worker = GhanaPinScanWorker(read: { _ in .notFound })
    #expect(worker.process(darkFrame, at: 0) == .ready)
    #expect(worker.process(darkFrame, at: 0.2) == nil)
    #expect(worker.process(darkFrame, at: 0.5) == .automatic(.notFound))
    worker.offerFallback()
    #expect(worker.process(darkFrame, at: 1.0) == nil)
    #expect(worker.process(darkFrame, at: 1.5) == .automatic(.notFound))
    worker.requestManualRead()
    #expect(worker.process(darkFrame, at: 1.6) == .manual(.notFound))
    #expect(worker.process(darkFrame, at: 5) == nil)
    worker.requestManualRead()
    #expect(worker.process(darkFrame, at: 6) == .manual(.notFound))
    worker.stop()
    #expect(worker.process(darkFrame, at: 7) == nil)
}

@Test func ghanaPinAgreementNeedsTwoConsecutiveMatchingReads() {
    var agreement = GhanaPinAgreement()
    #expect(agreement.observe(.pin("GHA-123456789-0")) == nil)
    #expect(agreement.observe(.tooDark) == nil)
    #expect(agreement.observe(.pin("GHA-123456789-0")) == nil)
    #expect(agreement.observe(.pin("GHA-123456789-1")) == nil)
    #expect(agreement.observe(.pin("GHA-123456789-1")) == "GHA-123456789-1")
}

@Test func ghanaPinWorkerDiscardsAnInFlightReadWhenClosed() async {
    let entered = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)
    let worker = GhanaPinScanWorker { _ in
        entered.signal()
        _ = resume.wait(timeout: .now() + 5)
        return .pin("GHA-123456789-0")
    }
    #expect(worker.process(darkFrame, at: 0) == .ready)

    async let result = Task.detached { worker.process(darkFrame, at: 1) }.value
    let didEnter = await withCheckedContinuation { continuation in
        DispatchQueue.global().async {
            continuation.resume(returning: entered.wait(timeout: .now() + 5) == .success)
        }
    }
    #expect(didEnter)
    worker.stop()
    resume.signal()
    let discarded = await result
    #expect(discarded == nil)
}
