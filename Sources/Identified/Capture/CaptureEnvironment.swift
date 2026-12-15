import Foundation
import IdentifiedCore
import SwiftUI

enum CameraPosition: Sendable {
    case back, front
}

/// How camera screens get a frame source. Live builds use the device camera;
/// debug builds launched with `-IdentifiedFixtureCamera YES` replay generated
/// scenes, so the flow runs end to end on a simulator with no camera.
struct CaptureEnvironment: Sendable {
    /// Nil when the device has no camera at that position.
    let makeSource: @Sendable (CameraPosition) -> FrameSource?
    /// False for fixtures, which need no camera permission.
    let needsPermission: Bool
    var makeGhanaPinSource: (@Sendable (CameraPosition) -> FrameSource?)?

    var ghanaPinScanner: CaptureEnvironment {
        CaptureEnvironment(makeSource: makeGhanaPinSource ?? makeSource, needsPermission: needsPermission)
    }
    /// The selfie's face detector. Fixtures replay faceless scenes, so they use
    /// one that reports itself unavailable and the flow reaches the timed
    /// sequence the way a device without a working detector would.
    var makeFaceDetector: @Sendable () -> FaceDetecting = { FaceLandmarkDetector() }

    static var current: CaptureEnvironment {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "IdentifiedFixtureCamera") { return .fixture }
        #endif
        return .live
    }

    static var live: CaptureEnvironment {
        #if os(iOS)
        CaptureEnvironment(makeSource: { position in
            CameraController.isAvailable(position) ? CameraController(position: position == .back ? .back : .front) : nil
        }, needsPermission: true)
        #else
        CaptureEnvironment(makeSource: { _ in nil }, needsPermission: true)
        #endif
    }

    #if DEBUG
    static var fixture: CaptureEnvironment {
        CaptureEnvironment(makeSource: { position in
            // -IdentifiedFixtureNoCard YES points the back camera at a scene
            // with no card in it, to exercise the card-not-detected retake.
            let noCard = UserDefaults.standard.bool(forKey: "IdentifiedFixtureNoCard")
            return FixtureFrameSource(images: [position == .back && !noCard ? FixtureScenes.card() : FixtureScenes.noFace()])
        }, needsPermission: false, makeGhanaPinSource: { _ in
            let printed = UserDefaults.standard.bool(forKey: "IdentifiedFixtureGhanaPin")
            return FixtureFrameSource(images: [printed ? FixtureScenes.ghanaPinCard() : FixtureScenes.card()])
        }, makeFaceDetector: { UnavailableFaceDetector() })
    }
    #endif
}

#if DEBUG
/// A detector that cannot run, for fixture scenes.
struct UnavailableFaceDetector: FaceDetecting {
    struct Unavailable: Error {}
    func detect(in frame: CameraFrame) throws -> IdentifiedCore.FaceObservation? { throw Unavailable() }
}
#endif

private struct CaptureEnvironmentKey: EnvironmentKey {
    static let defaultValue = CaptureEnvironment.live
}

extension EnvironmentValues {
    var captureEnvironment: CaptureEnvironment {
        get { self[CaptureEnvironmentKey.self] }
        set { self[CaptureEnvironmentKey.self] = newValue }
    }
}
