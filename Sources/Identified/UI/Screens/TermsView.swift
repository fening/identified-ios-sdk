#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `Terms.tsx`, in a sheet over Consent.
struct TermsView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let brand = flow.session?.branding?.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? copy.string("terms.brand_fallback")
        let clauses: [(String, [String])] = [
            (copy.string("terms.1.title"), [copy.string("terms.1.p1"), copy.format("terms.1.p2", brand), copy.string("terms.1.p3")]),
            (copy.string("terms.2.title"), [copy.string("terms.2.p1"), copy.string("terms.2.p2"), copy.string("terms.2.p3")]),
            (copy.string("terms.3.title"), [copy.string("terms.3.p1"), copy.string("terms.3.p2"), copy.string("terms.3.p3")]),
            (copy.string("terms.4.title"), [copy.string("terms.4.p1"), copy.string("terms.4.p2"), copy.string("terms.4.p3")]),
            (copy.string("terms.5.title"), [copy.string("terms.5.p1"), copy.string("terms.5.p2"), copy.string("terms.5.p3"), copy.string("terms.5.p4")]),
            (copy.string("terms.6.title"), [copy.string("terms.6.p1"), copy.string("terms.6.p2")]),
            (copy.string("terms.7.title"), [
                copy.string("terms.7.p1"), copy.string("terms.7.p2"),
                copy.format("terms.7.p3", flow.consentVersion), copy.string("terms.7.p4"),
            ]),
        ]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(copy.string("terms.title")).font(theme.heading()).foregroundStyle(theme.palette.textPrimary)
                    ForEach(clauses, id: \.0) { clause in
                        Text(clause.0).font(theme.heading(18, weight: .medium)).foregroundStyle(theme.palette.textPrimary).padding(.top, 8)
                        ForEach(clause.1, id: \.self) { BodyText($0, secondary: true, size: 15).textSelection(.enabled) }
                    }
                }
                .padding(20)
            }
            .background(theme.palette.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(copy.string("flow.done")) { dismiss() }.foregroundStyle(theme.palette.accent)
                }
            }
        }
    }
}
#endif
