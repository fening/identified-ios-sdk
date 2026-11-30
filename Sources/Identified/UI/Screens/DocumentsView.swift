#if os(iOS)
import IdentifiedCore
import SwiftUI
import UniformTypeIdentifiers

/// `Documents.tsx` for the ID phase. Proof of address has its own screen.
struct DocumentsView: View {
    @Environment(\.verificationCopy) private var copy
    let startAt: String?
    var openCamera = false
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @Environment(\.captureEnvironment) private var capture
    @State private var index = 0
    @State private var stage: Stage = .brief
    @State private var error: String?
    @State private var started = false
    @State private var operationTask: Task<Void, Never>?
    @State private var showsFilePicker = false
    @State private var pendingFileType: String?

    private enum Stage: Equatable {
        case brief, camera, importing
        case preview(CapturedPhoto)
        case uploading
    }

    var body: some View {
        let steps = FlowRules.documentSteps(flow.session?.requiredDocuments ?? [], phase: .documents)
        let firstIndex = startAt.flatMap { steps.firstIndex(of: $0) } ?? 0
        if steps.indices.contains(index) {
            let docType = steps[index]
            let allowIdPhoto = flow.canUploadIDPhoto(docType)
            VStack(spacing: 0) {
                if stage == .uploading || stage == .importing {
                    LoadingView(text: stage == .importing ? copy.string("documents.preparing") : copy.string("documents.uploading"),
                                detail: stage == .importing ? nil : copy.string("documents.uploading_detail"))
                } else {
                    FlowScaffold(title: isPreview ? captureTitle(docType) : DocLabel.text(docType, copy: copy), subtitle: subtitle, step: .documents,
                                 compactTitle: isPreview,
                                 showsFooter: stage == .brief,
                                 onBack: index > firstIndex ? { index -= 1; stage = .brief; error = nil } : nil) {
                        VStack(alignment: .leading, spacing: 16) {
                            if case let .preview(photo) = stage {
                                let continueToBack = flow.mode == .firstRun && photo.method != .fileUpload
                                    && (docType == DocType.licenseFront || docType == DocType.governmentId)
                                    && steps.indices.contains(index + 1) && steps[index + 1] == DocType.licenseBack
                                    && !flow.canUploadIDPhoto(DocType.licenseBack)
                                CapturePreview(image: photo.previewData ?? photo.data, label: DocLabel.text(docType, copy: copy), retrying: error != nil,
                                               useLabel: continueToBack ? copy.string("camera.use_and_take_back") : nil,
                                               retakeLabel: photo.method == .fileUpload ? copy.string("documents.choose_another") : nil,
                                               confirmBody: docType == DocType.licenseBack ? copy.string("confirm.body_back") : nil, retake: {
                                    error = nil
                                    if photo.method == .fileUpload {
                                        stage = .brief
                                        choosePhoto(for: docType)
                                    } else {
                                        stage = .camera
                                    }
                                }) {
                                    operationTask = Task { await upload(photo, docType: docType, isLast: index == steps.count - 1, continueToBack: continueToBack) }
                                }
                            } else {
                                brief(docType)
                            }
                            if let error { ErrorText(message: error) }
                            CapturedStripView()
                        }
                    } footer: {
                        PrimaryButton(title: copy.string("brief.take_id_photo")) { error = nil; stage = .camera }
                        if allowIdPhoto {
                            SecondaryButton(title: copy.string("documents.choose_photo")) { choosePhoto(for: docType) }
                        }
                    }
                }
            }
            .fullScreenCover(isPresented: Binding(get: { stage == .camera }, set: { if !$0 && stage == .camera { stage = .brief } })) {
                CardCameraView(label: DocLabel.text(docType, copy: copy), title: captureTitle(docType), environment: capture,
                               onCapture: { stage = .preview($0) }, close: { stage = .brief },
                               onNoCamera: allowIdPhoto ? {
                                   stage = .brief
                                   error = copy.string("documents.no_camera_upload")
                               } : nil,
                               onUpload: allowIdPhoto ? {
                                   stage = .brief
                                   // Let the camera cover finish closing before the file picker opens.
                                   Task {
                                       try? await Task.sleep(for: .milliseconds(450))
                                       choosePhoto(for: docType)
                                   }
                               } : nil)
                    .environmentObject(flow)
                    .environment(\.theme, theme)
                    .environment(\.verificationCopy, copy)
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
            .onDisappear { operationTask?.cancel() }
            .onAppear {
                guard !started else { return }
                started = true
                index = firstIndex
                if openCamera, startAt == steps[firstIndex], !flow.canUploadIDPhoto(steps[firstIndex]) {
                    stage = .camera
                }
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

    private var subtitle: String? { nil }

    private var isPreview: Bool {
        if case .preview = stage { return true }
        return false
    }

    /// "Capture the front of the ID" or "Now capture the back of the ID".
    private func captureTitle(_ docType: String) -> String {
        docType == DocType.licenseBack ? copy.string("capture.title.back") : copy.string("capture.title.front")
    }

    @ViewBuilder
    private func brief(_ docType: String) -> some View {
        let (lead, points) = briefCopy(for: docType)
        CaptureBriefView(lead: lead, points: points)
    }

    /// `captureBriefs.ts`.
    private func briefCopy(for docType: String) -> (String, [String]) {
        let card = [copy.string("brief.card.point1"), copy.string("brief.card.point2"), copy.string("brief.card.point3")]
        switch docType {
        case DocType.licenseBack:
            return (copy.string("brief.license_back.lead"),
                    [copy.string("brief.license_back.point1"), copy.string("brief.license_back.point2"), copy.string("brief.license_back.point3")])
        case DocType.governmentId:
            return (copy.string("brief.government_id.lead"), card)
        default:
            return (copy.string("brief.license_front.lead"), card)
        }
    }

    private func upload(_ photo: CapturedPhoto, docType: String, isLast: Bool, continueToBack: Bool) async {
        let sourcePath = flow.path
        stage = .uploading
        error = nil
        do {
            try await flow.upload(docType: docType, data: photo.data, mimeType: photo.mimeType, captureMethod: photo.method,
                                  uploadID: photo.uploadID, previewData: photo.previewData)
            guard !Task.isCancelled, flow.path == sourcePath else { return }
            if flow.mode == .resume || isLast {
                // NavigationStack retains this route for Back. Restore its
                // accepted preview before pushing the next screen.
                stage = .preview(photo)
                flow.completed(.documents)
            } else {
                index += 1
                stage = continueToBack ? .camera : .brief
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
