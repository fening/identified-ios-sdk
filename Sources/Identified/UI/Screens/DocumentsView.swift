#if os(iOS)
import IdentifiedCore
import SwiftUI
import UniformTypeIdentifiers
import UIKit

/// `Documents.tsx` for the ID phase. Proof of address has its own screen.
struct DocumentsView: View {
    @Environment(\.verificationCopy) private var copy
    let startAt: String?
    var openCamera = false
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @Environment(\.captureEnvironment) private var capture
    @ScaledMetric(relativeTo: .body) private var captureCopyHeight: CGFloat = 125
    @State private var index = 0
    @State private var stage: Stage = .brief
    @State private var error: String?
    @State private var started = false
    @State private var camera: CardCameraModel?
    @State private var sourceAspect: Double = 4.0 / 3.0
    @State private var operationTask: Task<Void, Never>?
    @State private var showsFilePicker = false
    @State private var showsTips = false
    @State private var pendingFileType: String?
    /// Card-less ID photos per document type, so the retake count survives the
    /// camera closing and reopening (see CardRetakePolicy).
    @State private var cardMisses: [String: Int] = [:]

    private enum Stage: Equatable {
        case brief, camera, importing
        case preview(CapturedPhoto)
        case uploading(CapturedPhoto)
    }

    var body: some View {
        let steps = FlowRules.documentSteps(flow.session?.requiredDocuments ?? [], phase: .documents)
        let firstIndex = startAt.flatMap { steps.firstIndex(of: $0) } ?? 0
        if steps.indices.contains(index) {
            let docType = steps[index]
            GeometryReader { geometry in
                // Keep the entire picture above guidance and the pinned controls.
                // A tall source can narrow the frame without cropping the sensor.
                let wrapsTitle = docType == DocType.licenseBack || copy.language == "fr"
                let frameHeight = cardCaptureFrameHeight(
                    safeHeight: geometry.size.height,
                    copyHeight: captureCopyHeight * (wrapsTitle ? 1.24 : 1),
                    allowsUpload: flow.canUploadIDPhoto(docType)
                )
                if stage == .importing {
                    LoadingView(text: copy.string("documents.preparing"))
                } else {
                    FlowScaffold(title: title(for: docType), subtitle: captureSubtitle,
                                 step: .documents, compactTitle: isFilePhoto || isRetry, showsFooter: !hasPhoto,
                                 onBack: backAction(for: steps, firstIndex: firstIndex), allowsBack: !isUploading) {
                        VStack(spacing: 12) {
                            switch stage {
                            case .brief:
                                Button { openCapture() } label: {
                                    CardCaptureFrame(sourceAspect: sourceAspect, heightLimit: frameHeight) { Color.clear }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(copy.string("capture.open"))
                            case .camera:
                                if let camera {
                                    CardCameraView(model: camera, aspect: $sourceAspect, heightLimit: frameHeight) {
                                        cameraUnavailable(for: docType)
                                    }
                                }
                            case let .preview(photo), let .uploading(photo):
                                if let image = UIImage(data: photo.previewData ?? photo.data), image.size.height > 0 {
                                    let aspect = photo.originalDisplayAspect ?? Double(image.size.width / image.size.height)
                                    CardCaptureFrame(sourceAspect: aspect, heightLimit: frameHeight) {
                                        Image(uiImage: image).resizable().scaledToFit()
                                            .accessibilityLabel(copy.format("camera.preview", DocLabel.text(docType, copy: copy)))
                                    }
                                }
                                if isUploading {
                                    ProgressView(copy.string("documents.uploading"))
                                        .tint(theme.palette.accent)
                                    BodyText(copy.string("documents.uploading_detail"), secondary: true, size: 13)
                                } else {
                                    // The hosted review: 15px text with relaxed leading,
                                    // then 52px pills 16px below it and 8px apart.
                                    VStack(spacing: 8) {
                                        Text(photo.cardCheck == .retakeRequired ? copy.string("card_check.retake")
                                             : photo.cardCheck == .keepForReview ? copy.string("card_check.keep") : copy.string("confirm.body"))
                                            .font(theme.body(15))
                                            .lineSpacing(6)
                                            .foregroundStyle(photo.cardCheck == .accepted ? theme.palette.textSecondary : theme.palette.textPrimary)
                                            .accessibilityIdentifier(photo.cardCheck == .accepted ? "confirm.body" : "card_check.message")
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .padding(.horizontal, 4)
                                            // CSS centres each 24px line, so the box carries
                                            // about 3px of half-leading above and below.
                                            .padding(.top, 3)
                                            .padding(.bottom, 11)
                                        if photo.cardCheck == .retakeRequired {
                                            PrimaryButton(title: copy.string("card_check.retake_button"), minHeight: 52) { openCapture() }
                                        } else {
                                        PrimaryButton(title: error == nil ? copy.string("camera.use") : copy.string("capture.retry_upload"), minHeight: 52) {
                                            operationTask = Task { await upload(photo, docType: docType, steps: steps) }
                                        }
                                        SecondaryButton(title: photo.method == .fileUpload ? copy.string("documents.choose_another") : copy.string("camera.retake"), minHeight: 52) {
                                            if photo.method == .fileUpload {
                                                stage = .brief
                                                choosePhoto(for: docType)
                                            } else {
                                                openCapture()
                                            }
                                        }
                                        }
                                    }
                                }
                            case .importing:
                                EmptyView()
                            }
                            if stage == .brief || stage == .camera || (hasPhoto && !isFilePhoto && !isUploading && !isRetry) {
                                tips(docType)
                            }
                            if let error { ErrorText(message: error) }
                            CapturedStripView()
                        }
                    } footer: {
                        switch stage {
                        case .brief, .camera:
                            if flow.canUploadIDPhoto(docType) {
                                CameraTextButton(title: copy.string("capture.upload_instead"), systemImage: "square.and.arrow.up",
                                                 tint: theme.palette.textSecondary) {
                                    stopCamera()
                                    stage = .brief
                                    choosePhoto(for: docType)
                                }
                                .accessibilityLabel(copy.string("documents.choose_photo"))
                            }
                            if let camera, stage == .camera {
                                CardCameraControls(model: camera, label: DocLabel.text(docType, copy: copy))
                            } else {
                                CameraShutterRow(label: copy.string("brief.take_id_photo")) { openCapture() }
                            }
                        case .preview, .uploading, .importing:
                            EmptyView()
                        }
                    }
                }
            }
            .fileImporter(isPresented: $showsFilePicker, allowedContentTypes: [.jpeg, .png]) { result in
                let requested = pendingFileType
                pendingFileType = nil
                guard requested == docType, stage == .brief, flow.canUploadIDPhoto(docType) else { return }
                if case let .success(url) = result {
                    operationTask = Task { await importPhoto(url, for: docType) }
                } else if case let .failure(failure) = result, (failure as? CocoaError)?.code != .userCancelled {
                    error = copy.string("documents.invalid_photo")
                }
            }
            .onChange(of: index) { _ in showsTips = false }
            .onDisappear {
                operationTask?.cancel()
                if stage == .camera {
                    stopCamera()
                    stage = .brief
                }
            }
            .onAppear {
                guard !started else { return }
                started = true
                index = firstIndex
                let firstType = steps[firstIndex]
                let explicit = openCamera && startAt == firstType && !flow.canUploadIDPhoto(firstType)
                openCameraIfAllowed(for: firstType, explicit: explicit)
            }
        }
    }

    private func choosePhoto(for type: String) {
        guard flow.canUploadIDPhoto(type) else { return }
        pendingFileType = type
        showsFilePicker = true
    }

    private func importPhoto(_ url: URL, for type: String) async {
        let sourcePath = flow.path
        stage = .importing
        error = nil
        do {
            let photo = try await Task.detached(priority: .userInitiated) { try FilePreparation.readIDPhoto(url) }.value
            guard !Task.isCancelled, flow.path == sourcePath else { return }
            stage = flow.canUploadIDPhoto(type) ? .preview(photo) : .brief
        } catch {
            guard !Task.isCancelled, flow.path == sourcePath else { return }
            stage = .brief
            self.error = copy.string("documents.invalid_photo")
        }
    }

    private var isUploading: Bool {
        if case .uploading = stage { return true }
        return false
    }

    private func openCameraIfAllowed(for type: String, explicit: Bool = false) {
        guard DocType.isGovernmentIDPhoto(type),
              explicit || !capture.needsPermission || CameraPermission.status == .authorized else { return }
        openCapture()
    }

    private func openCapture() {
        guard stage != .camera else { return }
        error = nil
        let steps = FlowRules.documentSteps(flow.session?.requiredDocuments ?? [], phase: .documents)
        let docType = steps.indices.contains(index) ? steps[index] : ""
        camera = CardCameraModel(environment: capture) { photo in
            guard stage == .camera else { return }
            sourceAspect = camera?.sourceAspect ?? sourceAspect
            stopCamera()
            var checked = photo
            let details = flow.session?.idDetails
            let misses = cardMisses[docType, default: 0]
            checked.cardCheck = CardRetakePolicy.check(cardFound: photo.cardFound, previousMisses: misses,
                                                       exempt: CardRetakePolicy.isExempt(idType: details?.idType, idCountry: details?.idCountry))
            if checked.cardCheck != .accepted { cardMisses[docType] = misses + 1 }
            stage = .preview(checked)
        }
        stage = .camera
    }

    private func stopCamera() {
        camera?.stop()
        camera = nil
    }

    private func cameraUnavailable(for type: String) {
        if flow.canUploadIDPhoto(type) {
            stopCamera()
            stage = .brief
            error = copy.string("documents.no_camera_upload")
        } else {
            flow.failWithoutCamera()
        }
    }

    private func backAction(for steps: [String], firstIndex: Int) -> (() -> Void)? {
        switch stage {
        case .camera, .preview:
            return {
                stopCamera()
                stage = .brief
                error = nil
            }
        default: break
        }
        if index > firstIndex {
            return {
                stopCamera()
                index -= 1
                stage = .brief
                error = nil
                openCameraIfAllowed(for: steps[index])
            }
        }
        // At the first side the ordinary Back button leaves the page.
        return nil
    }

    private func title(for type: String) -> String {
        if isFilePhoto || isRetry { return copy.string("confirm.title") }
        return type == DocType.licenseBack ? copy.string("capture.title.back") : copy.string("capture.title.front")
    }

    private var hasPhoto: Bool {
        switch stage {
        case .preview, .uploading: true
        default: false
        }
    }

    private var isFilePhoto: Bool {
        switch stage {
        case let .preview(photo), let .uploading(photo): photo.method == .fileUpload
        default: false
        }
    }

    private var isRetry: Bool {
        if case .preview = stage { return error != nil }
        return false
    }

    private var captureSubtitle: String? {
        isFilePhoto || isRetry ? nil : copy.string("capture.clarity")
    }

    private func tips(_ docType: String) -> some View {
        let (lead, points) = briefCopy(for: docType)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                showsTips.toggle()
            } label: {
                Text(copy.string("capture.tips")).font(theme.body(13, weight: .semibold))
                    .foregroundStyle(theme.palette.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsTips ? copy.string("capture.tips.expanded") : copy.string("capture.tips.collapsed"))
            if showsTips {
                CaptureBriefView(lead: lead, points: points)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// `captureBriefs.ts`.
    private func briefCopy(for docType: String) -> (String, [String]) {
        let card = [copy.string("brief.card.point1"), copy.string("brief.card.point2"), copy.string("brief.card.point3")]
        switch docType {
        case DocType.licenseBack:
            let idType = flow.session?.idDetails?.idType
            let lastTip = idType == "drivers_license" || idType == "state_id"
                ? copy.string("capture.tips.barcode") : copy.string("brief.license_back.point3")
            return (copy.string("brief.license_back.lead"),
                    [copy.string("brief.license_back.point1"), copy.string("brief.license_back.point2"), lastTip])
        case DocType.governmentId:
            return (copy.string("brief.government_id.lead"), card)
        default:
            return (copy.string("brief.license_front.lead"), card)
        }
    }

    private func upload(_ photo: CapturedPhoto, docType: String, steps: [String]) async {
        let sourcePath = flow.path
        stage = .uploading(photo)
        error = nil
        do {
            guard photo.cardCheck != .retakeRequired else { return }
            try await flow.upload(docType: docType, data: photo.data, mimeType: photo.mimeType, captureMethod: photo.method,
                                  uploadID: photo.uploadID, previewData: photo.previewData,
                                  cardNotDetected: photo.cardCheck.cardNotDetected)
            guard !Task.isCancelled, flow.path == sourcePath else { return }
            if flow.mode == .resume || index == steps.count - 1 {
                // NavigationStack retains this route for Back. Restore its
                // accepted preview before pushing the next screen.
                stage = .preview(photo)
                flow.completed(.documents)
            } else {
                index += 1
                stage = .brief
                openCameraIfAllowed(for: steps[index])
            }
        } catch FlowError.idPhotoUploadUnavailable {
            guard !Task.isCancelled, flow.path == sourcePath else { return }
            stage = .brief
            error = copy.string("documents.file_unavailable")
        } catch {
            guard !Task.isCancelled, flow.path == sourcePath else { return }
            if let apiError = error as? APIError {
                switch apiError {
                case .invalidIDPhoto, .http(413, _):
                    stage = .brief
                    self.error = copy.string("documents.invalid_photo")
                    return
                default:
                    break
                }
            }
            self.error = flow.message(for: error) ?? copy.string("documents.error")
            stage = .preview(photo)
        }
    }
}
#endif
