import Foundation

struct GhanaPinAgreement {
    private var previous: String?

    mutating func observe(_ result: GhanaPinReadResult) -> String? {
        guard case let .pin(pin) = result else {
            previous = nil
            return nil
        }
        defer { previous = pin }
        return previous == pin ? pin : nil
    }
}

/// Schedules synchronous OCR on the source queue without keeping camera frames.
/// Manual mode discards in-flight automatic reads and waits for a fresh frame.
final class GhanaPinScanWorker: @unchecked Sendable {
    enum Event: Equatable, Sendable {
        case ready
        case automatic(GhanaPinReadResult)
        case manual(GhanaPinReadResult)
    }

    private enum Attempt { case ready, automatic, manual }
    private enum Mode { case automatic, manualPending, manualIdle, stopped }

    private let read: @Sendable (CameraFrame) -> GhanaPinReadResult
    private let lock = NSLock()
    private var mode = Mode.automatic
    private var interval: TimeInterval = 0.45
    private var lastRead: TimeInterval?

    init(read: @escaping @Sendable (CameraFrame) -> GhanaPinReadResult) {
        self.read = read
    }

    func offerFallback() { lock.withLock { interval = 0.9 } }

    func requestManualRead() {
        lock.withLock {
            guard mode != .stopped else { return }
            mode = .manualPending
        }
    }

    func stop() { lock.withLock { mode = .stopped } }

    func process(_ frame: CameraFrame, at time: TimeInterval) -> Event? {
        let attempt = lock.withLock { () -> Attempt? in
            switch mode {
            case .automatic:
                guard let lastRead else {
                    self.lastRead = time
                    return .ready
                }
                guard time - lastRead >= interval else { return nil }
                self.lastRead = time
                return .automatic
            case .manualPending:
                mode = .manualIdle
                return .manual
            case .manualIdle, .stopped:
                return nil
            }
        }
        guard let attempt else { return nil }
        if attempt == .ready { return .ready }
        let startedAt = ProcessInfo.processInfo.systemUptime
        let result = read(frame)
        let finishedAt = time + (ProcessInfo.processInfo.systemUptime - startedAt)
        return lock.withLock {
            switch (attempt, mode) {
            case (.automatic, .automatic):
                lastRead = finishedAt
                return .automatic(result)
            case (.manual, .manualIdle): return .manual(result)
            default: return nil
            }
        }
    }
}
