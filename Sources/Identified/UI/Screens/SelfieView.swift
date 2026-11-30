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
            if stage == .processing {
                ProcessingView(
                    messages: [copy.string("selfie.processing.scanning"), copy.string("selfie.processing.matching")],
                    detail: copy.string("selfie.processing.detail"), variant: .faceMatch, step: .selfie
                )
                .navigationBarBackButtonHidden(true)
            } else {
                FlowScaffold(title: copy.string("selfie.title"), subtitle: isBrief ? copy.string("selfie.lede") : nil,
                             step: .selfie, compactTitle: !isBrief, showsFooter: stage == .brief) {
                    VStack(alignment: .leading, spacing: 16) {
                        if case let .preview(frames) = stage {
                            preview(frames)
                            HStack(spacing: 12) {
                                SelfieReviewButton(title: copy.string("camera.retake")) { error = nil; stage = .camera }
                                SelfieReviewButton(title: error == nil ? copy.string("camera.use") : copy.string("camera.retry"), primary: true) { uploadTask = Task { await upload(frames) } }
                            }
                        } else {
                            brief
                        }
                        if let error { ErrorText(message: error) }
                        CapturedStripView()
                    }
                } footer: {
                    PrimaryButton(title: copy.string("brief.start_selfie")) { error = nil; stage = .camera }
                }
            }
        }
        .onDisappear { uploadTask?.cancel() }
        #if DEBUG
        .onAppear { DebugLog.event("selfie.view \(debugID) appear stage=\(stage.debugName)") }
        .onDisappear { DebugLog.event("selfie.view \(debugID) disappear stage=\(stage.debugName)") }
        .onChange(of: stage) { DebugLog.event("selfie.view \(debugID) stage=\($0.debugName)") }
        #endif
        .fullScreenCover(isPresented: Binding(get: { stage == .camera }, set: { if !$0 && stage == .camera { stage = .brief } })) {
            SelfieCameraView(environment: capture, onComplete: finished, close: {
                #if DEBUG
                DebugLog.event("selfie.camera close")
                #endif
                stage = .brief
            })
                .environmentObject(flow)
                .environment(\.theme, theme)
                .environment(\.verificationCopy, copy)
        }
    }

    private var isBrief: Bool { stage == .brief }

    /// "Let's make sure it's you": a face outline and two tips.
    private var brief: some View {
        VStack(spacing: 20) {
            FaceOutlineArt().frame(maxWidth: 220).frame(height: 170).frame(maxWidth: .infinity)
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

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius)
        return SelfieReviewLayout(aspect: image.size.width / max(1, image.size.height)) {
            Image(uiImage: image).resizable()
                .clipShape(shape)
                .overlay(shape.strokeBorder(theme.palette.border, lineWidth: 1))
        }
    }
}

private struct SelfieReviewLayout: Layout {
    let aspect: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxHeight = min(320, proposal.height ?? 320)
        let width = min(proposal.width ?? maxHeight * aspect, maxHeight * aspect)
        return CGSize(width: width, height: width / aspect)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private struct SelfieReviewButton: View {
    let title: String
    var primary = false
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title).font(theme.body(15, weight: primary ? .semibold : .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(primary ? theme.palette.onAccent : theme.palette.textPrimary)
                .padding(.horizontal, 8).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(primary ? theme.palette.accent : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(primary ? .clear : theme.palette.border, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
#endif
