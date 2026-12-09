import Foundation
import SwiftUI

@MainActor
final class GhanaPinScannerModel: ObservableObject {
    enum PreviewState: Equatable { case idle, opening, live, unavailable }
    enum Notice: Equatable { case dark, notFound, failed, torchFailed }

    @Published private(set) var previewState = PreviewState.idle
    @Published private(set) var notice: Notice?
    @Published private(set) var showsManualRead = false
    @Published private(set) var readingManually = false
    @Published private(set) var supportsTorch = false
    @Published private(set) var torchOn = false
    @Published private(set) var changingTorch = false

    let camera: CameraSession
    private let read: @Sendable (CameraFrame) -> GhanaPinReadResult
    private let onPIN: @MainActor (String) -> Void
    private var worker: GhanaPinScanWorker?
    private var agreement = GhanaPinAgreement()
    private var manualControl = false
    private var deadline: Task<Void, Never>?
    private var openingTimeout: Task<Void, Never>?

    init(environment: CaptureEnvironment, onPIN: @escaping @MainActor (String) -> Void) {
        camera = CameraSession(environment: environment.ghanaPinScanner, position: .back)
        #if os(iOS)
        (camera.source as? CameraController)?.capturesPhotos = false
        #endif
        let reader = GhanaPinReader()
        read = reader.read
        self.onPIN = onPIN
    }

    func start() async {
        guard worker == nil, !Task.isCancelled else { return }
        let scanner = GhanaPinScanWorker(read: read)
        worker = scanner
        previewState = .opening
        notice = nil
        showsManualRead = false
        readingManually = false
        agreement = GhanaPinAgreement()
        manualControl = false

        await camera.start { [weak self] frame in
            guard let event = scanner.process(frame, at: ProcessInfo.processInfo.systemUptime) else { return }
            Task { @MainActor [weak self] in
                guard let self, self.worker === scanner else { return }
                self.apply(event, scanner: scanner)
            }
        }
        guard worker === scanner, !Task.isCancelled else { return }
        guard camera.state == .running else {
            unavailable()
            return
        }
        if previewState == .opening {
            // AVFoundation can report a running session that sends no pixels.
            openingTimeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self, self.previewState == .opening else { return }
                self.unavailable()
            }
        }
        #if os(iOS)
        if let source = camera.source as? CameraController {
            let supported = await source.isTorchSupported()
            guard worker === scanner else { return }
            supportsTorch = supported
        }
        #endif
    }

    func stop() {
        worker?.stop()
        worker = nil
        deadline?.cancel()
        deadline = nil
        openingTimeout?.cancel()
        openingTimeout = nil
        agreement = GhanaPinAgreement()
        supportsTorch = false
        torchOn = false
        changingTorch = false
        previewState = .idle
        camera.stop()
    }

    func readManually() {
        guard showsManualRead, !readingManually, let worker else { return }
        manualControl = true
        readingManually = true
        notice = nil
        deadline?.cancel()
        worker.requestManualRead()
    }

    #if os(iOS)
    func toggleTorch() async {
        guard supportsTorch, !changingTorch, let worker, let source = camera.source as? CameraController else { return }
        changingTorch = true
        let next = !torchOn
        let changed = await source.setTorch(next)
        guard self.worker === worker else { return }
        changingTorch = false
        if changed {
            torchOn = next
            if notice == .torchFailed || notice == .dark { notice = nil }
        } else {
            notice = .torchFailed
        }
    }
    #endif

    private func unavailable() {
        stop()
        previewState = .unavailable
    }

    private func offerManualRead(_ scanner: GhanaPinScanWorker) {
        guard !showsManualRead else { return }
        showsManualRead = true
        scanner.offerFallback()
    }

    private func apply(_ event: GhanaPinScanWorker.Event, scanner: GhanaPinScanWorker) {
        switch event {
        case .ready:
            previewState = .live
            openingTimeout?.cancel()
            deadline = Task { [weak self, weak scanner] in
                try? await Task.sleep(for: .seconds(7))
                guard !Task.isCancelled, let self, let scanner, self.worker === scanner else { return }
                self.offerManualRead(scanner)
            }
        case let .automatic(result):
            guard !manualControl else { return }
            if let pin = agreement.observe(result) {
                fill(pin)
                return
            }
            if result == .failed { offerManualRead(scanner) }
            if notice != .torchFailed {
                notice = result == .tooDark ? .dark : result == .failed ? .failed : nil
            }
        case let .manual(result):
            switch result {
            case let .pin(pin): fill(pin)
            case .tooDark: notice = .dark
            case .notFound: notice = .notFound
            case .failed: notice = .failed
            }
            readingManually = false
        }
    }

    private func fill(_ pin: String) {
        stop()
        onPIN(pin)
    }
}
