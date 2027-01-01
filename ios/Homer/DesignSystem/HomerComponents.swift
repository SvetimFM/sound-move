import SwiftUI

struct HomerSectionHeading: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Text(title)
                .font(HomerTheme.heading)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(HomerTheme.secondaryInk)
            }
        }
    }
}

struct HomerEyebrow: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.6)
            .foregroundStyle(HomerTheme.secondaryInk)
    }
}

struct HomerPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, HomerTheme.Space.inset)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(isEnabled ? HomerTheme.surface : HomerTheme.secondaryInk)
            .background(
                isEnabled ? HomerTheme.ink : HomerTheme.separator,
                in: RoundedRectangle(cornerRadius: 16)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct HomerEmptyState<Action: View>: View {
    let icon: String
    let title: String
    let detail: String
    @ViewBuilder var action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
            Image(systemName: icon)
                .font(.system(.largeTitle, weight: .light))
                .foregroundStyle(HomerTheme.accent)
                .accessibilityHidden(true)
            HomerSectionHeading(title: title, detail: detail)
            action
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Foundations · light") {
    HomerComponentGallery()
        .preferredColorScheme(.light)
}

#Preview("Foundations · dark") {
    HomerComponentGallery()
        .preferredColorScheme(.dark)
}

#Preview("Foundations · large text") {
    HomerComponentGallery()
        .environment(\.dynamicTypeSize, .accessibility3)
}

private struct HomerComponentGallery: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                HomerEyebrow(title: "Homer / Your move, together")
                Text("A little more settled.").font(HomerTheme.display)
                HomerSectionHeading(title: "One room at a time", detail: "Photograph your belongings. Review what we find.")
                InfoCard(icon: "calendar", title: "June 18", subtitle: "Around this date")
                HomerEmptyState(icon: "doc.text", title: "Know what you're signing", detail: "Add a quote to review its terms and compare it with your belongings.") {
                    Button("Add a quote") {}.buttonStyle(HomerPrimaryButtonStyle())
                }
                .homerSurface()
                Button("Start my move") {}.buttonStyle(HomerPrimaryButtonStyle()).disabled(true)
            }
            .homerContent()
        }
        .homerScreen()
    }
}
