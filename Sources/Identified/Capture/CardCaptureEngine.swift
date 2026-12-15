import CoreGraphics
import CoreImage
import Foundation
import IdentifiedCore

/// The card camera's per-frame work: downscale what the landscape ID frame
/// shows (the whole source, or a portrait camera's centred 4:3 band), assess
/// it, and decide when to capture. Called on the camera's queue; the
/// lock covers the gate and the view size, which the main thread sets.
final class CardCaptureEngine: @unchecked Sendable {
    struct Output: Equatable, Sendable {
        var hint: CardHint
        var ready: Bool
        var sourceAspect: Double
        /// Take the picture now. True at most once until `reset()`.
        var fire: Bool
    }

    private let renderer = FrameRenderer()
    private let lock = NSLock()
    private var gate = AutoCaptureGate()
    private var lastAnalysis = -Double.infinity
    private var viewSize: PixelSize?

    /// The preview's size on screen, in any unit: only its aspect matters.
    func setViewSize(_ size: PixelSize) {
        lock.withLock { viewSize = size }
    }

    /// After a retake or a failed capture.
    func reset() {
        lock.withLock {
            gate.reset()
            lastAnalysis = -.infinity
        }
    }

    /// Nil when this frame is skipped: too soon after the last, or no view yet.
    func process(_ frame: CameraFrame, at now: TimeInterval) -> Output? {
        lock.withLock {
            guard let viewSize, now - lastAnalysis >= CardDetector.analysisInterval,
                  CaptureGeometry.aspectFitStageRect(source: frame.size, stage: viewSize) != nil else { return nil }
            guard let visible = CaptureGeometry.cardSourceRect(source: frame.size) else { return nil }
            lastAnalysis = now
            let size = CaptureGeometry.analysisSize(aspect: visible.width / visible.height)
            guard let pixels = renderer.analysisFrame(from: frame, visible: visible, width: size.width, height: size.height) else { return nil }
            let assessment = CardDetector.assess(pixels)
            let fire = gate.observe(assessment, frameWidth: pixels.width, frameHeight: pixels.height, at: now)
            return Output(hint: assessment.hint, ready: assessment.ready, sourceAspect: CaptureGeometry.cardFrameAspect(frame.size.width / frame.size.height), fire: fire)
        }
    }

    /// Whether a still shows a card inside the guide, with the same detector as
    /// auto-capture on the same landscape band. Nil when it cannot be analysed.
    func stillShowsCard(_ still: CameraFrame) -> Bool? {
        guard let visible = CaptureGeometry.cardSourceRect(source: still.size) else { return nil }
        let size = CaptureGeometry.analysisSize(aspect: visible.width / visible.height)
        guard let pixels = renderer.analysisFrame(from: still, visible: visible, width: size.width, height: size.height) else { return nil }
        return CardDetector.assess(pixels).detected
    }

    /// Keep everything the landscape frame showed of the upright still. Limit
    /// unusually large sensor outputs by scaling so they fit the upload limits.
    func encodeStill(_ still: CameraFrame) -> Data? {
        guard let band = CaptureGeometry.cardSourceRect(source: still.size) else { return nil }
        let extent = still.image.extent
        // The band is centred, so its bottom-left-origin rect is the same distance in.
        let cropped = still.image
            .cropped(to: CGRect(x: extent.minX + band.x, y: extent.minY + band.y, width: band.width, height: band.height))
            .transformed(by: CGAffineTransform(translationX: -(extent.minX + band.x), y: -(extent.minY + band.y)))
        let longestSide = max(band.width, band.height)
        let scale = min(1, 4096 / longestSide)
        let image = scale == 1 ? cropped
            : cropped.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return renderer.jpeg(from: image, quality: 0.95)
    }
}
