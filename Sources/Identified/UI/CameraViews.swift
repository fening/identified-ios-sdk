#if os(iOS)
@preconcurrency import AVFoundation
import CoreImage
import IdentifiedCore
import SwiftUI
import UIKit

/// Capture-specific web hues for defaults; explicit host semantic colours win.
/// A custom accent remains the fallback for success/turn feedback, preserving
/// the SDK's camera-overlay accent contract without recolouring warnings.
struct CameraStageColors {
    let success: Color
    let turn: Color
    let positive: Color
    let doneGuide: Color
    let warning: Color

    init(palette: Appearance.Palette, defaults: Appearance.Palette) {
        let hostSuccess: Color? = palette.success != defaults.success ? palette.success
            : palette.accent != defaults.accent ? palette.accent : nil
        success = hostSuccess ?? Color(hex: 0x40A99A)
        turn = hostSuccess ?? Color(hex: 0x5FD4C2)
        positive = hostSuccess ?? Color(hex: 0x237F74)
        doneGuide = hostSuccess ?? Color(hex: 0xE8F6F0)
        warning = palette.warning != defaults.warning ? palette.warning : Color(hex: 0xF59E0B)
    }

    init(theme: Theme, scheme: ColorScheme) {
        let dark: Bool
        switch theme.appearance.colorScheme {
        case .system: dark = scheme == .dark
        case .light: dark = false
        case .dark: dark = true
        }
        self.init(palette: theme.palette, defaults: dark ? .dark : .light)
    }
}

/// GeometryReader may briefly propose a tiny or invalid size while a camera
/// enters the hierarchy. Never hand negative/nonfinite lengths to SwiftUI.
enum CameraStageDimensions {
    static func length(_ value: CGFloat) -> CGFloat { value.isFinite ? max(0, value) : 0 }
    static func size(_ size: CGSize) -> CGSize {
        CGSize(width: length(size.width), height: length(size.height))
    }
    static func availableWidth(_ width: CGFloat, inset: CGFloat) -> CGFloat {
        length(length(width) - length(inset))
    }
}

/// The live preview. Front previews mirror; their frames do not.
struct CameraPreview: UIViewRepresentable {
    let source: FrameSource?
    var aspectFit = false
    var backgroundColor: UIColor = .black
    var upright = false

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = backgroundColor
        if let camera = source as? CameraController {
            view.previewLayer.session = camera.session
            view.previewLayer.videoGravity = aspectFit ? .resizeAspect : .resizeAspectFill
            setOrientation(view)
        }
        #if DEBUG
        if let fixture = source as? FixtureFrameSource {
            view.showStill(fixture.stillImage, aspectFit: aspectFit)
        }
        #endif
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        setOrientation(uiView)
    }

    private func setOrientation(_ view: PreviewView) {
        if upright, let connection = view.previewLayer.connection {
            CameraController.makeUpright(connection)
        }
    }

    final class PreviewView: UIView {
        private let still = CALayer()

        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        func showStill(_ image: CIImage, aspectFit: Bool = false) {
            still.contents = CIContext().createCGImage(image, from: image.extent)
            still.contentsGravity = aspectFit ? .resizeAspect : .resizeAspectFill
            still.masksToBounds = true
            layer.addSublayer(still)
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            still.frame = bounds
        }
    }
}

/// What a camera screen shows when its camera is not running.
struct CameraProblemView: View {
    @Environment(\.verificationCopy) private var copy
    let state: CameraSession.State
    let retry: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 30)).foregroundStyle(.white.opacity(0.7))
                    Text(state == .denied ? copy.string("camera.denied.title") : copy.string("camera.failed.title"))
                        .font(.headline).foregroundStyle(.white)
                    Text(state == .denied ? copy.string("camera.denied.body") : copy.string("camera.failed.body"))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                    if state == .denied {
                        Button(copy.string("camera.denied.settings")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button(copy.string("camera.retry"), action: retry).buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 28).padding(.vertical, 64)
                .frame(maxWidth: .infinity, minHeight: CameraStageDimensions.length(geometry.size.height))
            }
            .background(.black.opacity(0.95))
        }
    }
}

/// The full-screen camera's back button.
struct CameraBackButton: View {
    @Environment(\.verificationCopy) private var copy
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.55), in: Circle())
        }
        .accessibilityLabel(copy.string("camera.back"))
    }
}

/// The shutter: a ring with an accent disc inside, as on the web.
struct ShutterButton: View {
    let label: String
    var enabled = true
    /// The ring. The disc is the accent.
    var tint: Color = .white
    var diameter: CGFloat = 68
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(tint.opacity(enabled ? 0.9 : 0.32), lineWidth: 3)
                Circle().fill(theme.palette.accent.opacity(enabled ? 1 : 0.4)).padding(7)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Pinned controls use equal side columns to keep the shutter centered.
struct CameraShutterRow: View {
    let label: String
    var enabled = true
    var showsShutter = true
    var status: String?
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt")
                .font(.system(size: 20))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            if showsShutter {
                ShutterButton(label: label, enabled: enabled, tint: theme.palette.border, diameter: 58, action: action)
            } else {
                Color.clear.frame(width: 58, height: 58).accessibilityHidden(true)
            }
            Text(status ?? "").font(theme.body(11, weight: .medium)).multilineTextAlignment(.center)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(status == nil ? .clear : theme.cardSurface, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHidden(status == nil)
        }
        .foregroundStyle(theme.palette.textSecondary)
    }
}

/// A quiet text action on a camera stage, such as "Upload instead".
struct CameraTextButton: View {
    let title: String
    let systemImage: String
    var tint: Color
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(theme.body(14, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Confirm before continuing": the photo outlined in blue, a short check to
/// make, then Continue or Try again.
struct CapturePreview: View {
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme
    let image: Data
    let label: String
    var retrying = false
    var useLabel: String? = nil
    var retakeLabel: String? = nil
    /// The line under "Confirm before continuing".
    var confirmBody: String? = nil
    let retake: () -> Void
    let use: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            if let uiImage = UIImage(data: image) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.info, lineWidth: 2))
                    .accessibilityLabel(copy.format("camera.preview", label))
            }
            VStack(spacing: 4) {
                Text(copy.string("confirm.title")).font(theme.body(19)).foregroundStyle(theme.palette.textPrimary)
                Text(confirmBody ?? copy.string("confirm.body")).font(theme.body(13)).foregroundStyle(theme.faint)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
            .accessibilityElement(children: .combine)
            PrimaryButton(title: retrying ? copy.string("camera.retry") : (useLabel ?? copy.string("camera.use")), action: use)
            SecondaryButton(title: retakeLabel ?? (retrying ? copy.string("camera.retake_photo") : copy.string("camera.retake")), action: retake)
        }
    }
}
/// Keep a landscape photo preview clear of the side controls. The capture engines
/// receive this exact size, so aspect-fill analysis and upload crop agree.
func cameraPhotoPreviewSize(in proposedSize: CGSize) -> CGSize {
    let size = CameraStageDimensions.size(proposedSize)
    return size.width > size.height ? CGSize(width: min(size.width, size.height * 1.25), height: size.height) : size
}

func cardCaptureFrameHeight(safeHeight: CGFloat, copyHeight: CGFloat, allowsUpload: Bool) -> CGFloat {
    // The normal copy reserve is 125pt, for the same 256pt total as the hosted frame.
    let headerAndFooter: CGFloat = allowsUpload ? 185 : 131
    return max(192, CameraStageDimensions.length(safeHeight) - headerAndFooter - copyHeight)
}

func cardGuideSize(stage proposed: CGSize, sourceAspect: Double) -> CGSize {
    let stage = CameraStageDimensions.size(proposed)
    guard sourceAspect.isFinite, sourceAspect > 0 else { return .zero }
    let width = min(stage.width, stage.height * sourceAspect)
    let height = min(stage.height, stage.width / sourceAspect)
    let guideWidth = min(width * CardDetector.guideWidthFraction, height * CardDetector.aspectRatio)
    return CGSize(width: guideWidth, height: guideWidth / CardDetector.aspectRatio)
}

/// The blank, live and still frames all keep the full source and the same guide.
struct CardCaptureFrame<Media: View>: View {
    var sourceAspect: Double = 4.0 / 3.0
    let heightLimit: CGFloat
    var ready = false
    @ViewBuilder var media: () -> Media
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Color(hex: 0x22231F)
            .aspectRatio(sourceAspect, contentMode: .fit)
            .frame(maxWidth: heightLimit * sourceAspect)
            .overlay {
                GeometryReader { geometry in
                    let guide = cardGuideSize(stage: geometry.size, sourceAspect: sourceAspect)
                    ZStack {
                        media().frame(width: geometry.size.width, height: geometry.size.height)
                        CornerBrackets()
                            .stroke(ready ? CameraStageColors(theme: theme, scheme: scheme).success : .white.opacity(0.9),
                                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .frame(width: guide.width, height: guide.height)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
            // The web frame's rounded-xl (12px) against its 8px fields.
            .clipShape(RoundedRectangle(cornerRadius: theme.radius * 1.5))
            .frame(maxWidth: .infinity)
    }
}

struct CameraPhotoStage<Preview: View>: View {
    var hint: String?
    /// Space kept clear above the bottom edge for the shutter and its actions.
    var bottomReserve: CGFloat = 144
    @ViewBuilder var preview: () -> Preview
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { geometry in
            let size = CameraStageDimensions.size(geometry.size)
            let frame = cameraPhotoPreviewSize(in: size)
            let compact = size.width > size.height
            let railWidth = (size.width - frame.width) / 2
            ZStack {
                Color.black
                preview().frame(width: frame.width, height: frame.height).clipped()
                if let hint {
                    Text(hint).font(theme.body(15, weight: .semibold))
                        .foregroundStyle(.white).multilineTextAlignment(.center)
                        .padding(8).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 16))
                        .frame(width: CameraStageDimensions.availableWidth(compact ? railWidth : size.width, inset: compact ? 16 : 40))
                        .position(x: compact ? size.width - railWidth / 2 : size.width / 2,
                                  y: compact ? size.height / 2 : size.height - geometry.safeAreaInsets.bottom - bottomReserve)
                }
            }
        }
    }
}
/// The four corners of the card guide, as the web's frame draws them.
struct CornerBrackets: Shape {
    var length: CGFloat = 24
    var radius: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let l = min(length, rect.width / 3, rect.height / 3)
        let r = min(radius, l)
        // Top left
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))
        // Top right
        p.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))
        // Bottom right
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))
        // Bottom left
        p.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))
        return p
    }
}

#endif
