#if os(iOS)
import SwiftUI

struct InstallationPrivacyControl: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @State private var busy = false
    @State private var removed = false
    @State private var failed = false

    var body: some View {
        if flow.session?.appInstallationSignalScope != nil {
            if removed {
                BodyText(copy.string("installation.removed"), secondary: true)
            } else {
                SecondaryButton(title: copy.string("installation.remove"), enabled: !busy) {
                    Task {
                        busy = true
                        failed = false
                        defer { busy = false }
                        do {
                            try await flow.removeInstallationRecognition()
                            removed = true
                        } catch { failed = true }
                    }
                }
                .accessibilityIdentifier("identified-installation-remove")
                if failed { ErrorText(message: copy.string("installation.remove_failed")) }
            }
        }
    }
}
#endif
