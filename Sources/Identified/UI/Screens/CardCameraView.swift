#if os(iOS)
import IdentifiedCore
import Combine
import SwiftUI
import UIKit

@MainActor
final class CardCameraModel: ObservableObject {
    @Published private(set) var hint: CardHint = .fitEdges
    @Published private(set) var ready = false
    @Published private(set) var sourceAspect = 4.0 / 3.0
    @Published private(set) var capturing = false
    let camera: CameraSession
    private var cameraChanges: AnyCancellable?
    private let engine = CardCaptureEngine()
    private var generation: UUID?
    private let onCapture: @MainActor (CapturedPhoto) -> Void

    init(environment: CaptureEnvironment, onCapture: @escaping @MainActor (CapturedPhoto) -> Void) {
        camera = CameraSession(environment: environment, position: .back)
        (camera.source as? CameraController)?.prefersFullFrameCard = true
        self.onCapture = onCapture
        cameraChanges = camera.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }

    func start() async {
        let attempt = UUID()
        generation = attempt
        capturing = false
        engine.reset()
        await camera.start { [engine, weak self] frame in
            guard let output = engine.process(frame, at: ProcessInfo.processInfo.systemUptime) else { return }
            Task { @MainActor in
                guard let self, self.generation == attempt else { return }
                self.apply(output, generation: attempt)
            }
        }
    }

    /// Invalidate before navigation: physical photo delivery can outlive stop().
    func stop() {
        generation = nil
        capturing = false
        camera.stop()
    }

    func setViewSize(_ size: CGSize) {
        engine.setViewSize(PixelSize(width: size.width, height: size.height))
    }

    /// The shutter, or auto-capture firing.
    func capture(method: DocumentCaptureSource) async {
        guard let attempt = generation, !Task.isCancelled, !capturing, camera.state == .running, let source = camera.source else { return }
        capturing = true
        do {
            let still = try await source.capturePhoto()
            guard generation == attempt, !Task.isCancelled else { return }
            if let jpeg = engine.encodeStill(still) {
                // Checked on the still, manual or automatic: a manual shutter can
                // photograph anything, and the card may have moved since the last frame.
                let cardFound = engine.stillShowsCard(still)
                stop()
                onCapture(CapturedPhoto(data: jpeg, method: method, cardFound: cardFound))
                return
            }
        } catch {}
        guard generation == attempt, !Task.isCancelled else { return }
        capturing = false
        engine.reset()
    }

    private func apply(_ output: CardCaptureEngine.Output, generation attempt: UUID) {
        sourceAspect = output.sourceAspect
        hint = output.hint
        ready = output.ready
        if output.fire {
            Task {
                guard generation == attempt else { return }
                await capture(method: .automatic)
            }
        }
    }
}

/// Inline live camera. The stage and the pinned footer observe the same model.
struct CardCameraView: View {
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var model: CardCameraModel
    @Binding var aspect: Double
    let heightLimit: CGFloat
    let unavailable: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            CardCaptureFrame(sourceAspect: aspect, heightLimit: heightLimit, ready: model.ready) {
                GeometryReader { geometry in
                    // The frame is landscape: a portrait camera fills it, trimmed top and bottom.
                    CameraPreview(source: model.camera.source, aspectFit: false, backgroundColor: .clear)
                        .onAppear { model.setViewSize(geometry.size) }
                        .onChange(of: geometry.size) { model.setViewSize($0) }
                }
            }
            switch model.camera.state {
            case .denied:
                Text(copy.string("camera.denied.body")).font(theme.body(14))
                Button(copy.string("camera.denied.settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }.tint(theme.palette.accent)
            case .failed:
                Text(copy.string("camera.failed.body")).font(theme.body(14))
                Button(copy.string("camera.retry")) { Task { await model.start() } }.tint(theme.palette.accent)
            case .running:
                if let hintText {
                    Text(hintText).font(theme.body(13)).foregroundStyle(theme.palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            default:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
        .task { await model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.sourceAspect) { aspect = $0 }
        .onChange(of: model.camera.state) { if $0 == .unavailable { unavailable() } }
        .onChange(of: scenePhase) { phase in
            if phase == .active, model.camera.state == .denied, CameraPermission.status == .authorized {
                Task { await model.start() }
            }
        }
    }

    private var hintText: String? {
        switch model.hint {
        case .fitEdges: nil
        case .moveToLight: copy.string("card.hint.light")
        case .removeGlare: copy.string("card.hint.glare")
        case .holdStillCloser: copy.string("card.hint.closer")
        case .capturing: copy.string("card.hint.capturing")
        }
    }
}

struct CardCameraControls: View {
    @Environment(\.verificationCopy) private var copy
    @ObservedObject var model: CardCameraModel
    let label: String

    var body: some View {
        let running = model.camera.state == .running
        CameraShutterRow(label: running ? copy.format("camera.capture", label) : copy.string("camera.starting"),
                         enabled: running && !model.capturing,
                         status: running ? copy.string("capture.auto_on") : nil) {
            Task { await model.capture(method: .manual) }
        }
    }
}
#endif
