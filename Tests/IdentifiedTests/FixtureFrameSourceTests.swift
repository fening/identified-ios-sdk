import CoreImage
import Foundation
import Testing
import Vision
@testable import Identified

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() { lock.withLock { value += 1 } }
    var count: Int { lock.withLock { value } }
}

private let grey = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 48))

@Test func fixtureSourceStreamsFramesUntilStopped() async throws {
    let source = FixtureFrameSource(images: [grey], framesPerSecond: 50)
    let counter = Counter()
    try await source.start { _ in counter.increment() }
    try await Task.sleep(for: .milliseconds(200))
    source.stop()
    let afterStop = counter.count
    #expect(afterStop >= 3)
    try await Task.sleep(for: .milliseconds(100))
    #expect(counter.count <= afterStop + 1)
}

@Test func fixtureSourceTakesAStillOfTheCurrentImage() async throws {
    let source = FixtureFrameSource(images: [grey], framesPerSecond: 50)
    let still = try await source.capturePhoto()
    #expect(still.size.width == 64 && still.size.height == 48)
}

@Test func findsNoFaceInABlankFrame() throws {
    #if targetEnvironment(simulator)
    // Some simulators can't load Vision's face model and fail every request with
    // "Could not create inference context" (VNErrorCode 9). The detector reports that,
    // and SelfieCaptureEngine falls back to timed capture. Only that error is tolerated,
    // and only on a simulator; a device must find no face.
    try withKnownIssue("Vision's face model can't run on this simulator", isIntermittent: true) {
        let face = try FaceLandmarkDetector().detect(in: CameraFrame(image: grey))
        #expect(face == nil)
    } matching: { issue in
        guard let error = issue.error as NSError? else { return false }
        return error.domain == VNErrorDomain && error.code == 9
    }
    #else
    #expect(try FaceLandmarkDetector().detect(in: CameraFrame(image: grey)) == nil)
    #endif
}
