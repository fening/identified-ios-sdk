#if os(iOS)
import IdentifiedCore
import SwiftUI

/// The web's primary button: an accent pill, half opacity when disabled.
struct PrimaryButton: View {
    let title: String
    var busyTitle: String?
    var busy = false
    var enabled = true
    var minHeight: CGFloat = 50
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Text(busy ? busyTitle ?? title : title)
            .font(theme.body(16, weight: .semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .foregroundStyle(theme.palette.onAccent)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(theme.palette.accent, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PrimaryPressStyle())
        .disabled(!enabled || busy)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// An outlined pill for the second choice on a screen.
struct SecondaryButton: View {
    let title: String
    var enabled = true
    var minHeight: CGFloat = 50
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(theme.body(16, weight: .medium))
                .foregroundStyle(theme.palette.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: minHeight)
                .overlay(Capsule().strokeBorder(theme.palette.border, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// A text-only action, for links such as "Change" or "Learn more".
struct LinkButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(title, action: action)
            .font(theme.body(15, weight: .semibold))
            .foregroundStyle(theme.palette.accent)
            .buttonStyle(.plain)
    }
}

struct ErrorText: View {
    let message: String
    @Environment(\.theme) private var theme

    var body: some View {
        Text(message)
            .font(theme.body(15))
            .foregroundStyle(theme.palette.error)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

struct BodyText: View {
    let text: String
    var secondary = false
    var size: CGFloat = 16
    @Environment(\.theme) private var theme

    init(_ text: String, secondary: Bool = false, size: CGFloat = 16) {
        self.text = text
        self.secondary = secondary
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(theme.body(size))
            .foregroundStyle(secondary ? theme.palette.textSecondary : theme.palette.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A tonal surface with no border, as the web's cards are.
struct Card<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: theme.radius * 2, style: .continuous))
    }
}

/// A labelled field on the web's surface.
struct FieldBox<Field: View>: View {
    let label: String
    var isFilled = true
    @ViewBuilder let field: () -> Field
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool

    private var floating: Bool { isFilled || focused }

    var body: some View {
        field()
            .focused($focused)
            .font(theme.body(16))
            .foregroundStyle(theme.palette.textPrimary)
            .accessibilityLabel(label)
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .frame(minHeight: 54)
            .background(theme.palette.background, in: RoundedRectangle(cornerRadius: theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: theme.radius, style: .continuous)
                // Web: an outlined field whose border turns accent and doubles on focus.
                .strokeBorder(focused ? theme.palette.accent : theme.palette.border, lineWidth: focused ? 2 : 1))
            .overlay(alignment: floating ? .topLeading : .leading) {
                // The floating label sits on the outline, as Material's does.
                Text(label)
                    .font(theme.body(floating ? 12 : 16))
                    .foregroundStyle(focused ? theme.palette.accent : theme.palette.textSecondary)
                    .padding(.horizontal, floating ? 4 : 0)
                    .background(theme.palette.background)
                    .padding(.leading, floating ? 10 : 14)
                    .offset(y: floating ? -8 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

/// The soft morphing shape with a line of text, as `LoadingBlock` on the web.
/// Nothing in the flow spins.
struct LoadingView: View {
    let text: String
    var showsHeader = true
    var detail: String? = nil
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            if showsHeader { FlowHeader() }
            VStack(spacing: showsHeader ? 10 : 8) {
                // Inline loaders sit in short slots; the full screen gets the large shape.
                MorphingShape().frame(width: showsHeader ? 64 : 36, height: showsHeader ? 64 : 36)
                    .padding(.bottom, showsHeader ? 10 : 2)
                Text(text).font(theme.body(showsHeader ? 19 : 15)).foregroundStyle(theme.palette.textPrimary)
                    .multilineTextAlignment(.center).padding(.horizontal, 24)
                if let detail {
                    Text(detail).font(theme.body(13)).foregroundStyle(theme.faint)
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        }
        .background(theme.palette.background.ignoresSafeArea())
    }
}

/// The web's `ProcessingScan` messages: one every three seconds, holding on
/// the last, with a detail line underneath.
struct ProcessingView: View {
    let messages: [String]
    let detail: String
    @State private var index = 0
    @Environment(\.theme) private var theme

    var variant: ProcessingArt.Variant = .document
    var step: FlowScreen? = nil
    var centersContent = false

    var body: some View {
        FlowScaffold(step: step, centersContent: centersContent) {
            VStack(spacing: 0) {
                MorphingShape().frame(width: 64, height: 64).padding(.bottom, 20)
                Text(messages.isEmpty ? detail : messages[min(index, messages.count - 1)])
                    .font(theme.body(19)).foregroundStyle(theme.palette.textPrimary)
                    .multilineTextAlignment(.center)
                Text(detail).font(theme.body(13)).foregroundStyle(theme.faint)
                    .multilineTextAlignment(.center).padding(.top, 4)
            }
            .padding(.vertical, 56)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
        }
        .task {
            while index < messages.count - 1 {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { return }
                index += 1
            }
        }
    }
}

struct InlineAgreementStyle: ToggleStyle {
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button { configuration.isOn.toggle() } label: {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22))
                    .foregroundStyle(configuration.isOn ? theme.palette.accent : theme.palette.textSecondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(-12)
            .accessibilityLabel(copy.string("review.email.opt_in"))
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
            configuration.label
        }
        .padding(.top, 2)
    }
}

private struct PrimaryPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct CaptureBriefView: View {
    let lead: String
    let points: [String]
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BodyText(lead, secondary: true).lineSpacing(4).padding(.horizontal, 4).padding(.bottom, 20)
            VStack(spacing: 1) {
                ForEach(points, id: \.self) { point in
                    HStack(alignment: .top, spacing: 12) {
                        Circle().fill(theme.palette.accent).frame(width: 6, height: 6).padding(.top, 8)
                        BodyText(point, size: 15).lineSpacing(4)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.cardSurface)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.radius * 2, style: .continuous))
        }
    }
}
/// The hosted flow's disclosure chevron: "M6 9l6 6 6-6" in a 24 box with a 2 stroke,
/// turned over when open. Takes the surrounding foreground style.
struct DisclosureChevron: View {
    let open: Bool
    let size: CGFloat

    var body: some View {
        DisclosureChevronShape()
            .stroke(style: StrokeStyle(lineWidth: size / 12, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(open ? 180 : 0))
            .accessibilityHidden(true)
    }
}

struct DisclosureChevronShape: Shape {
    func path(in rect: CGRect) -> Path {
        let u = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 6 * u, y: rect.minY + 9 * u))
        path.addLine(to: CGPoint(x: rect.minX + 12 * u, y: rect.minY + 15 * u))
        path.addLine(to: CGPoint(x: rect.minX + 18 * u, y: rect.minY + 9 * u))
        return path
    }
}
#endif
