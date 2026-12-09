#if os(iOS)
import SwiftUI
import UIKit

struct GhanaPinCameraView: View {
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var model: GhanaPinScannerModel
    @State private var showsFlipGuide = true
    @State private var flipStartedAt: Date?
    @State private var guideShowsFront = false
    let close: () -> Void

    init(environment: CaptureEnvironment, close: @escaping () -> Void, onPIN: @escaping @MainActor (String) -> Void) {
        _model = StateObject(wrappedValue: GhanaPinScannerModel(environment: environment, onPIN: onPIN))
        self.close = close
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.previewState == .unavailable {
                BodyText(copy.string("id.pin_scan.unavailable"), secondary: true, size: 14)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .padding(.trailing, 52)
                    .overlay(alignment: .trailing) { closeButton }
            } else {
                preview
            }
            if model.previewState == .opening {
                BodyText(copy.string("id.pin_scan.opening"), secondary: true, size: 14)
            }
            if model.previewState == .live {
                if let notice = model.notice {
                    BodyText(noticeText(notice), secondary: true, size: 14)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                if model.showsManualRead { manualReadButton }
            }
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: theme.radius).strokeBorder(theme.palette.border))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(copy.string("id.pin_scan.camera"))
        .task { if scenePhase != .background { await model.start() } }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { phase in
            if phase == .background || (phase == .inactive && model.previewState == .live) { model.stop() }
            if phase == .active, model.previewState == .idle { Task { await model.start() } }
        }
        .task(id: model.previewState) { await animateGuide() }
    }

    private var preview: some View {
        Color.black
            .aspectRatio(GhanaPinReader.aspect, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let size = CameraStageDimensions.size(geometry.size)
                    CameraPreview(source: model.camera.source, upright: model.previewState == .live)
                        .frame(width: size.width, height: size.height)
                        .accessibilityHidden(true)
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(.white.opacity(0.9), lineWidth: 2)
                        .frame(width: size.width * GhanaPinReader.guideWidth, height: size.height * GhanaPinReader.guideHeight)
                        .position(x: size.width / 2, y: size.height / 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .bottom) {
                if showsFlipGuide { flipGuide.padding(8) }
            }
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 6) {
                    if model.supportsTorch {
                        iconButton(model.torchOn ? "bolt.fill" : "bolt",
                                   label: model.torchOn ? copy.string("id.pin_scan.torch_off") : copy.string("id.pin_scan.torch_on")) {
                            Task { await model.toggleTorch() }
                        }
                        .disabled(model.changingTorch)
                    }
                    closeButton
                }
                .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.radius))
            .frame(maxWidth: 384)
            .frame(maxWidth: .infinity)
    }

    private var closeButton: some View {
        iconButton("xmark", label: copy.string("id.pin_scan.close")) {
            model.stop()
            close()
        }
    }

    private func iconButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.67), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var manualReadButton: some View {
        Button { model.readManually() } label: {
            Text(model.readingManually ? copy.string("id.pin_scan.reading") : copy.string("id.pin_scan.read"))
                .font(theme.body(14, weight: .semibold))
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .foregroundStyle(theme.palette.textPrimary)
                .background(theme.palette.background, in: Capsule())
                .overlay(Capsule().strokeBorder(theme.palette.border))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.readingManually)
    }

    private var flipGuide: some View {
        HStack(spacing: 10) {
            guideCard
                .frame(width: 48, height: 32)
                .accessibilityHidden(true)
            Text(copy.string("id.pin_scan.flip"))
                .font(theme.body(14, weight: .medium))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 12))
        .allowsHitTesting(false)
    }

    @ViewBuilder private var guideCard: some View {
        if reduceMotion || guideShowsFront {
            GhanaPinGuideCard(angle: 180)
        } else if let flipStartedAt {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                let progress = min(1, max(0, context.date.timeIntervalSince(flipStartedAt) / 0.65))
                GhanaPinGuideCard(angle: 90 * (1 - cos(.pi * progress)))
            }
        } else {
            GhanaPinGuideCard(angle: 0)
        }
    }

    private func animateGuide() async {
        guard model.previewState != .unavailable else { return }
        showsFlipGuide = true
        flipStartedAt = nil
        guideShowsFront = false
        guard model.previewState == .live else { return }
        UIAccessibility.post(notification: .announcement, argument: copy.string("id.pin_scan.flip"))
        if !reduceMotion {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            flipStartedAt = Date()
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            guideShowsFront = true
        }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 3200 : 2200))
        guard !Task.isCancelled else { return }
        showsFlipGuide = false
    }

    private func noticeText(_ notice: GhanaPinScannerModel.Notice) -> String {
        switch notice {
        case .dark:
            model.supportsTorch && !model.torchOn ? copy.string("id.pin_scan.dark_torch") : copy.string("id.pin_scan.dark")
        case .notFound: copy.string("id.pin_scan.not_found")
        case .failed: copy.string("id.pin_scan.failed")
        case .torchFailed: copy.string("id.pin_scan.torch_failed")
        }
    }
}

private struct GhanaPinGuideCard: View {
    let angle: Double

    var body: some View {
        let front = angle >= 90
        RoundedRectangle(cornerRadius: 4)
            .fill(Color(white: front ? 0.19 : 0.28))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.72)))
            .overlay {
                if front {
                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(.white.opacity(0.35)).frame(width: 10, height: 12)
                        Text(verbatim: "GHA-")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(.black)
                            .padding(2)
                            .background(Color(red: 0.86, green: 0.97, blue: 0.63), in: RoundedRectangle(cornerRadius: 2))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Capsule().frame(width: 32, height: 2)
                        Capsule().frame(width: 26, height: 2)
                        Capsule().frame(width: 32, height: 2)
                    }
                    .foregroundStyle(.white.opacity(0.7))
                }
            }
            .rotation3DEffect(.degrees(front ? angle - 180 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
    }
}
#endif
