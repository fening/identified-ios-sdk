#if DEBUG
import CoreImage
import CoreText

/// Generated camera scenes for running the flow without a camera. Portrait
/// and upright, as `CameraController` delivers frames.
enum FixtureScenes {
    /// A pale ID card with dark text lines on a dark desk, 1080x1920, sized to
    /// sit in the guide of a typical full-screen phone preview (aspect about
    /// 0.46) so auto-capture can fire. On other aspects use the shutter.
    static func card() -> CIImage {
        let size = CGSize(width: 1080, height: 1920)
        let cardWidth = 724.0
        let card = CGRect(x: (size.width - cardWidth) / 2, y: (size.height - cardWidth / 1.586) / 2, width: cardWidth, height: cardWidth / 1.586)
        var image = CIImage(color: CIColor(red: 0.11, green: 0.11, blue: 0.11)).cropped(to: CGRect(origin: .zero, size: size))
        image = CIImage(color: CIColor(red: 0.69, green: 0.69, blue: 0.69)).cropped(to: card).composited(over: image)
        var y = card.minY + 70
        while y < card.maxY - 60 {
            let line = CGRect(x: card.minX + 80, y: y, width: card.width - 160, height: 8)
            image = CIImage(color: CIColor(red: 0.25, green: 0.25, blue: 0.25)).cropped(to: line).composited(over: image)
            y += 30
        }
        return image
    }

    /// A synthetic printed front PIN for local Vision tests and simulator UI.
    static func ghanaPinCard() -> CIImage {
        let width = 1080
        let height = 1920
        let colors = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: 0, space: colors, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let center = CGPoint(x: width / 2, y: height / 2)
        context.setFillColor(gray: 0.13, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0.96, alpha: 1)
        context.fill(CGRect(x: center.x - 325, y: center.y - 185, width: 650, height: 370))

        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: "GHA-234567890-1",
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo-Bold" as CFString, 59, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.06, alpha: 1),
            ]
        ))
        context.textPosition = CGPoint(x: center.x - CTLineGetTypographicBounds(line, nil, nil, nil) / 2, y: center.y - 22)
        CTLineDraw(line, context)
        return CIImage(cgImage: context.makeImage()!)
    }

    /// A flat frame with no face in it, 720x1280. The selfie screen finds no
    /// landmarks and falls back to the timed sequence, as on a device whose
    /// detector cannot start.
    static func noFace() -> CIImage {
        CIImage(color: CIColor(red: 0.55, green: 0.5, blue: 0.47)).cropped(to: CGRect(x: 0, y: 0, width: 720, height: 1280))
    }
}
#endif
