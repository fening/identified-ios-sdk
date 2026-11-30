#if os(iOS)
import SwiftUI

struct MonitoringPrivacyControl: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel

    var body: some View {
        if flow.monitoringPreference == .withdrawn {
            BodyText(copy.string("monitoring.withdrawn"), secondary: true)
        } else if flow.canWithdrawMonitoring {
            if flow.monitoringPreference == .unconfirmed {
                BodyText(copy.string("monitoring.unconfirmed"), secondary: true)
            }
            SecondaryButton(title: copy.string("monitoring.withdraw"), enabled: flow.monitoringPreference != .withdrawing) {
                Task { await flow.withdrawMonitoring() }
            }
            .accessibilityIdentifier("identified-monitoring-withdraw")
            if flow.monitoringPreference == .withdrawalFailed {
                ErrorText(message: copy.string("monitoring.withdraw_failed"))
            }
        }
    }
}
#endif
