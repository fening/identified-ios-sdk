#if os(iOS)
import IdentifiedCore
import SwiftUI
import UIKit

/// `Selfie.tsx`.
struct SelfieView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @Environment(\.captureEnvironment) private var capture
    @State private var stage: Stage = .brief
    @State private var error: String?
    @State private var uploadTask: Task<Void, Never>?
    #if DEBUG
    @State private var debugID = String(UUID().uuidString.prefix(4))
    #endif

    private enum Stage: Equatable {
        case brief, camera
        case preview([String: CapturedPhoto])
        case processing

        var isPreview: Bool { if case .preview = self { true } else { false } }

        var debugName: String {
            switch self {
            case .brief: "brief"
            case .camera: "camera"
            case let .preview(frames): "preview(\(frames.keys.sorted().joined(separator: ",")))"
            case .processing: "processing"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if stage == .camera {
                // In the page, as the hosted flow shows it on a phone.
                SelfieCameraView(environment: capture, onComplete: finished, close: {
                    #if DEBUG
                    DebugLog.event("selfie.camera close")
                    #endif
                    stage = .brief
                })
            } else if stage == .processing {
                ProcessingView(
                    messages: [copy.string("selfie.processing.scanning"), copy.string("selfie.processing.matching")],
                    detail: copy.string("selfie.processing.detail"), variant: .faceMatch, step: .selfie
                )
                .navigationBarBackButtonHidden(true)
            } else {
                FlowScaffold(title: stage.isPreview ? copy.string("selfie.review.title") : copy.string("selfie.title"), subtitle: isBrief ? copy.string("selfie.lede") : nil,
                             step: .selfie, compactTitle: !isBrief) {
                    VStack(alignment: .leading, spacing: 16) {
                        if case let .preview(frames) = stage {
                            preview(frames)
                        } else {
                            brief
                        }
                        if let error { ErrorText(message: error) }
                        CapturedStripView()
                    }
                } footer: {
                    if case let .preview(frames) = stage {
                        PrimaryButton(title: error == nil ? copy.string("camera.use") : copy.string("capture.retry_upload")) {
                            uploadTask = Task { await upload(frames) }
                        }
                        SecondaryButton(title: copy.string("camera.retake")) { error = nil; stage = .camera }
                    } else if isBrief {
                        PrimaryButton(title: copy.string("brief.start_selfie")) { error = nil; stage = .camera }
                    }
                }
            }
        }
        .onDisappear { uploadTask?.cancel() }
        #if DEBUG
        .onAppear { DebugLog.event("selfie.view \(debugID) appear stage=\(stage.debugName)") }
        .onDisappear { DebugLog.event("selfie.view \(debugID) disappear stage=\(stage.debugName)") }
        .onChange(of: stage) { DebugLog.event("selfie.view \(debugID) stage=\($0.debugName)") }
        #endif
    }

    private var isBrief: Bool { stage == .brief }

    /// "Let's make sure it's you": the pose sequence and two tips.
    private var brief: some View {
        VStack(spacing: 20) {
            SelfiePoseGuide()
            VStack(spacing: 2) {
                tip(copy.string("selfie.tip.light"), systemImage: "sun.max")
                tip(copy.string("selfie.tip.glasses"), systemImage: "eyeglasses")
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.radius * 2, style: .continuous))
        }
    }

    private func tip(_ text: String, systemImage: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage).font(.system(size: 17))
                .foregroundStyle(theme.palette.textPrimary)
                .frame(width: 40, height: 40).background(theme.palette.background, in: Circle())
                .accessibilityHidden(true)
            Text(text).font(theme.body(15, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(theme.cardSurface)
    }

    private func preview(_ frames: [String: CapturedPhoto]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let data = frames[SelfieRole.center]?.data, let image = UIImage(data: data) {
                SelfieReviewImage(image: image)
                    .accessibilityLabel(copy.string("selfie.review.alt"))
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            BodyText(copy.string("selfie.review.text"), secondary: true, size: 15)
                .padding(.horizontal, 4)
        }
    }

    private func finished(_ frames: [String: CapturedPhoto]) {
        #if DEBUG
        DebugLog.event("selfie.finished frames=\(frames.keys.sorted().joined(separator: ","))")
        #endif
        guard frames.count == SelfieRole.all.count else {
            error = copy.string("selfie.too_few")
            stage = .brief
            return
        }
        stage = .preview(frames)
    }

    private func upload(_ frames: [String: CapturedPhoto]) async {
        stage = .processing
        error = nil
        #if DEBUG
        DebugLog.event("selfie.upload start")
        #endif
        do {
            try await flow.uploadSelfie(frames) {
                #if DEBUG
                DebugLog.event("selfie.upload accepted")
                #endif
                // The next route can navigate Back to this accepted preview.
                stage = .preview(frames)
            }
        } catch is CancellationError {
            return
        } catch {
            #if DEBUG
            DebugLog.event("selfie.upload failed \(error)")
            #endif
            guard !Task.isCancelled else { return }
            self.error = flow.message(for: error) ?? copy.string("selfie.error")
            stage = .preview(frames)
        }
    }
}
/// Preserve the captured image's natural aspect ratio, as the hosted img does.
/// Bound portrait height so review actions remain reachable.
struct SelfieReviewImage: View {
    let image: UIImage
    @Environment(\.theme) private var theme

    /// The web's `max-h-[52dvh] w-full object-contain rounded-2xl` with a hairline border:
    /// as wide as the page, capped at 52% of the screen, the whole photo inside.
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius * 2, style: .continuous)
        return SelfieReviewLayout(aspect: image.size.width / max(1, image.size.height),
                                  maxHeight: UIScreen.main.bounds.height * 0.52) {
            Image(uiImage: image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(shape)
                .overlay(shape.strokeBorder(theme.palette.border, lineWidth: 1))
        }
    }
}

private struct SelfieReviewLayout: Layout {
    let aspect: CGFloat
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? maxHeight * aspect
        return CGSize(width: width, height: min(width / max(aspect, 0.01), maxHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private struct SelfiePoseGuide: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme
    @State private var pose = Pose.center
    @State private var playback = 0

    private enum Pose: String, CaseIterable {
        case center, left, right
    }

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if reduceMotion {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(Pose.allCases, id: \.self) { pose in
                            tile(pose, diameter: 64)
                        }
                    }
                } else {
                    tile(pose, diameter: 124)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(copy.string("selfie.guide.a11y"))
            .accessibilityAddTraits(.isImage)
            if !reduceMotion {
                Button {
                    playback += 1
                } label: {
                    Text(copy.string("selfie.guide.replay"))
                        .font(theme.body(13, weight: .medium))
                        .foregroundStyle(theme.palette.accent)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: reduceMotion ? nil : playback) {
            guard !reduceMotion else { return }
            pose = .center
            for next in [Pose.left, .center, .right, .center] {
                do {
                    try await Task.sleep(for: .milliseconds(1050))
                } catch { return }
                withAnimation(.easeInOut(duration: 0.25)) { pose = next }
            }
        }
    }

    private func tile(_ pose: Pose, diameter: CGFloat) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(theme.heroWash)
                if let image = CameraFaceGuideAssets.image(direction: pose.rawValue) {
                    Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()
                        .foregroundStyle(theme.palette.textPrimary)
                        .padding(diameter / 10)
                        .id(pose)
                        .transition(.opacity)
                }
            }
            .frame(width: diameter, height: diameter)
            Text(label(pose))
                .font(theme.body(12, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.palette.textPrimary)
                .frame(maxWidth: reduceMotion ? .infinity : 180)
        }
    }

    private func label(_ pose: Pose) -> String {
        switch pose {
        case .center: copy.string("selfie.guide.center")
        case .left: copy.string("selfie.guide.left")
        case .right: copy.string("selfie.guide.right")
        }
    }
}
#endif
