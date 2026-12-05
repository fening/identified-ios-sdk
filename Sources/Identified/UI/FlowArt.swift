#if os(iOS)
import SwiftUI

/// The welcome illustration: an ID card in a soft wash, as on the web.
struct IdentityHero: View {
    @Environment(\.theme) private var theme
    var body: some View {
        let line = Color(hex: 0xC4C8BB)
        ZStack(alignment: .topLeading) {
            Circle().fill(theme.heroWash).frame(width: 100, height: 100).offset(x: 16, y: 8)
            RoundedRectangle(cornerRadius: 6).fill(theme.palette.background)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(line, lineWidth: 1))
                .frame(width: 70, height: 46).offset(x: 22, y: 40)
            RoundedRectangle(cornerRadius: 3).fill(theme.accentSoft).frame(width: 18, height: 24).offset(x: 30, y: 50)
            ForEach(Array([(52.0, 30.0), (61.0, 22.0), (70.0, 26.0)].enumerated()), id: \.offset) { _, row in
                Capsule().fill(line).frame(width: row.1, height: 4).offset(x: 54, y: row.0)
            }
            // `WelcomeArt`: a blue shield with a tick beside the card.
            WelcomeShield().fill(theme.info).frame(width: 36, height: 42).offset(x: 78, y: 30)
            WelcomeTick().stroke(.white, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                .frame(width: 36, height: 42).offset(x: 78, y: 30)
            Circle().fill(Color(hex: 0xF2B705)).frame(width: 6, height: 6).offset(x: 19, y: 25)
            Circle().fill(theme.blob).frame(width: 6, height: 6).offset(x: 111, y: 83)
        }
        .frame(width: 132, height: 112, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// `WelcomeArt`'s shield, in a 36x42 box from (78, 30).
private struct WelcomeShield: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 18, y: 0))
        p.addLine(to: CGPoint(x: 36, y: 7)); p.addLine(to: CGPoint(x: 36, y: 20))
        p.addCurve(to: CGPoint(x: 18, y: 42), control1: CGPoint(x: 36, y: 31), control2: CGPoint(x: 28, y: 39))
        p.addCurve(to: CGPoint(x: 0, y: 20), control1: CGPoint(x: 8, y: 39), control2: CGPoint(x: 0, y: 31))
        p.addLine(to: CGPoint(x: 0, y: 7)); p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 36, y: rect.height / 42))
    }
}

private struct WelcomeTick: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 10, y: 20)); p.addLine(to: CGPoint(x: 16, y: 26)); p.addLine(to: CGPoint(x: 27, y: 14))
        return p.applying(CGAffineTransform(scaleX: rect.width / 36, y: rect.height / 42))
    }
}

/// The same card/page/face comparison subjects as ProcessingScan.tsx.
struct ProcessingArt: View {
    enum Variant { case document, page, faceMatch }
    var variant: Variant
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scanning = false

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 220, geometry.size.height / 150)
            ZStack {
                ScanOutline(variant: variant).stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                if !reduceMotion {
                    Rectangle()
                        .fill(LinearGradient(colors: [theme.palette.accent.opacity(0), theme.palette.accent.opacity(0.28)], startPoint: .top, endPoint: .bottom))
                        .frame(height: 30)
                        .overlay(alignment: .bottom) { Rectangle().frame(height: 2) }
                        .offset(y: scanning ? 58 : -58)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .frame(width: 220, height: 150)
            .scaleEffect(scale)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityHidden(true)
        .onAppear {
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: false)) { scanning = true }
            }
        }
    }
}

private struct ScanOutline: Shape {
    let variant: ProcessingArt.Variant
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func line(_ x: CGFloat, _ y: CGFloat, _ end: CGFloat) {
            p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: end, y: y))
        }
        func portrait(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
            p.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            p.move(to: CGPoint(x: x - radius * 1.35, y: y + radius * 2.2))
            p.addCurve(to: CGPoint(x: x + radius * 1.35, y: y + radius * 2.2),
                       control1: CGPoint(x: x - radius * 1.35, y: y + radius * 0.8),
                       control2: CGPoint(x: x + radius * 1.35, y: y + radius * 0.8))
        }
        switch variant {
        case .document:
            p.addRoundedRect(in: CGRect(x: 14, y: 16, width: 192, height: 118), cornerSize: CGSize(width: 12, height: 12))
            portrait(66, 66, 18)
            line(112, 56, 186); line(112, 74, 170); line(112, 98, 132); line(140, 98, 156); line(164, 98, 186)
        case .page:
            p.addRoundedRect(in: CGRect(x: 52, y: 10, width: 116, height: 130), cornerSize: CGSize(width: 8, height: 8))
            for (y, end) in [(40, 148), (60, 148), (80, 130), (100, 136), (120, 112)] {
                line(72, CGFloat(y), CGFloat(end))
            }
        case .faceMatch:
            p.addEllipse(in: CGRect(x: 28, y: 41, width: 68, height: 68))
            portrait(62, 64, 12); line(104, 75, 116); line(124, 75, 136)
            p.addRoundedRect(in: CGRect(x: 144, y: 44, width: 62, height: 62), cornerSize: CGSize(width: 10, height: 10))
            portrait(164, 66, 8); line(184, 62, 198); line(184, 74, 194)
        }
        return p.applying(CGAffineTransform(scaleX: rect.width / 220, y: rect.height / 150))
    }
}
/// The one loader in the flow: a soft olive shape that slowly morphs and
/// turns, as `.blob` on the web. Nothing spins. Reduce Motion holds a circle.
struct MorphingShape: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Circle().fill(theme.blob)
            } else {
                TimelineView(.animation) { context in
                    let frame = MorphKeyframes.frame(at: context.date.timeIntervalSinceReferenceDate)
                    MorphBlob(radii: frame.radii)
                        .fill(theme.blob)
                        .rotationEffect(.degrees(frame.rotation))
                        .scaleEffect(frame.scale)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// `@keyframes morph` from the web: four CSS border-radius sets over 3.2 s.
enum MorphKeyframes {
    static let duration = 3.2
    /// Horizontal then vertical radii, clockwise from the top left, as fractions.
    private static let radii: [[Double]] = [
        [0.50, 0.50, 0.50, 0.50, 0.50, 0.50, 0.50, 0.50],
        [0.38, 0.62, 0.58, 0.42, 0.46, 0.38, 0.62, 0.54],
        [0.30, 0.30, 0.46, 0.46, 0.34, 0.34, 0.60, 0.60],
        [0.58, 0.42, 0.36, 0.64, 0.52, 0.60, 0.40, 0.48],
        [0.50, 0.50, 0.50, 0.50, 0.50, 0.50, 0.50, 0.50],
    ]
    private static let rotations: [Double] = [0, 45, 108, 200, 360]
    private static let scales: [Double] = [1, 0.95, 1.04, 0.97, 1]

    static func frame(at time: TimeInterval) -> (radii: [Double], rotation: Double, scale: Double) {
        let phase = (time / duration).truncatingRemainder(dividingBy: 1) * 4
        let index = min(3, max(0, Int(phase)))
        let local = phase - Double(index)
        // CSS `ease-in-out` per segment.
        let t = local * local * (3 - 2 * local)
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        return (zip(radii[index], radii[index + 1]).map { mix($0, $1) },
                mix(rotations[index], rotations[index + 1]),
                mix(scales[index], scales[index + 1]))
    }
}

/// A rectangle with CSS-style elliptical corners.
struct MorphBlob: Shape {
    var radii: [Double]

    func path(in rect: CGRect) -> Path {
        guard radii.count == 8 else { return Path(ellipseIn: rect) }
        let w = rect.width, h = rect.height
        let k = 0.5523
        let tl = CGSize(width: radii[0] * w, height: radii[4] * h)
        let tr = CGSize(width: radii[1] * w, height: radii[5] * h)
        let br = CGSize(width: radii[2] * w, height: radii[6] * h)
        let bl = CGSize(width: radii[3] * w, height: radii[7] * h)
        var p = Path()
        p.move(to: CGPoint(x: tl.width, y: 0))
        p.addLine(to: CGPoint(x: w - tr.width, y: 0))
        p.addCurve(to: CGPoint(x: w, y: tr.height),
                   control1: CGPoint(x: w - tr.width * (1 - k), y: 0), control2: CGPoint(x: w, y: tr.height * (1 - k)))
        p.addLine(to: CGPoint(x: w, y: h - br.height))
        p.addCurve(to: CGPoint(x: w - br.width, y: h),
                   control1: CGPoint(x: w, y: h - br.height * (1 - k)), control2: CGPoint(x: w - br.width * (1 - k), y: h))
        p.addLine(to: CGPoint(x: bl.width, y: h))
        p.addCurve(to: CGPoint(x: 0, y: h - bl.height),
                   control1: CGPoint(x: bl.width * (1 - k), y: h), control2: CGPoint(x: 0, y: h - bl.height * (1 - k)))
        p.addLine(to: CGPoint(x: 0, y: tl.height))
        p.addCurve(to: CGPoint(x: tl.width, y: 0),
                   control1: CGPoint(x: 0, y: tl.height * (1 - k)), control2: CGPoint(x: tl.width * (1 - k), y: 0))
        p.closeSubpath()
        return p.offsetBy(dx: rect.minX, dy: rect.minY)
    }
}
#endif
