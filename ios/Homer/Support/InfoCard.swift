import SwiftUI

/// A small labeled row used on the "Move home" screen for the date window and capture choice.
struct InfoCard: View {
    let icon: String
    let title: String
    let subtitle: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 32)
                .foregroundStyle(HomerTheme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            Spacer()
        }
        .homerSurface()
        .accessibilityElement(children: .combine)
    }
}
