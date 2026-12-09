@preconcurrency import CoreImage
import Foundation
import IdentifiedCore
@preconcurrency import Vision

enum GhanaPinReadResult: Equatable, Sendable {
    case pin(String), tooDark, notFound, failed
}

/// Vision reads only the pixels inside the guide. The reader runs on the
/// camera's frame queue and never retains or encodes a frame.
final class GhanaPinReader: Sendable {
    static let aspect = 4.0 / 3.0
    static let guideWidth = 0.92
    static let guideHeight = 0.55

    private let renderer = FrameRenderer()

    static func guide(in source: PixelSize) -> PixelRect? {
        guard let visible = CaptureGeometry.visibleRect(source: source, view: PixelSize(width: aspect, height: 1)) else { return nil }
        let width = visible.width * guideWidth
        let height = visible.height * guideHeight
        return PixelRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height)
    }

    func read(_ frame: CameraFrame) -> GhanaPinReadResult {
        guard let guide = Self.guide(in: frame.size),
              let sample = renderer.analysisFrame(from: frame, visible: guide, width: 48, height: 32) else { return .notFound }
        let luminance = sample.luminance()
        let minimumVisiblePixels = Int((Double(luminance.count) * 0.02).rounded(.up))
        guard luminance.lazy.filter({ $0 >= 40 }).prefix(minimumVisiblePixels).count >= minimumVisiblePixels else { return .tooDark }

        let crop = CaptureGeometry.flippedForCoreImage(guide, imageHeight: frame.size.height)
        let rect = CGRect(x: crop.x, y: crop.y, width: crop.width, height: crop.height).integral
        let scale = min(1, 1440 / rect.width)
        let image = frame.image.cropped(to: rect)
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let raster = renderer.rasterize(image) else { return .notFound }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        do {
            try VNImageRequestHandler(cgImage: raster, orientation: .up).perform([request])
            let lines = request.results?.sorted { $0.boundingBox.midY > $1.boundingBox.midY } ?? []
            let text = lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            return GhanaCardPIN.extract(from: text).map(GhanaPinReadResult.pin) ?? .notFound
        } catch {
            return .failed
        }
    }
}
