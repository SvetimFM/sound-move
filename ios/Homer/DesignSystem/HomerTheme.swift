import SwiftUI
import UIKit

enum HomerTheme {
    static let canvas = adaptive(light: 0xF6F4EE, dark: 0x191E1B)
    static let surface = adaptive(light: 0xFFFDF8, dark: 0x242C27)
    static let ink = adaptive(light: 0x253D32, dark: 0xEBEFE7)
    static let secondaryInk = adaptive(light: 0x5E695F, dark: 0xB8C3B8)
    static let accent = Color.accentColor
    static let accentSurface = adaptive(light: 0xE7EDE2, dark: 0x2B3D31)
    static let separator = adaptive(light: 0xD7DDD1, dark: 0x49574C)
    static let warning = adaptive(light: 0x865009, dark: 0xF3C379)
    static let danger = adaptive(light: 0xA7352C, dark: 0xFFADA3)

    /// Somebody else's paper, quoted. It stays paper-coloured in the dark,
    /// so its ink and the stamp's keep their own contrast on it.
    static let paper = adaptive(light: 0xFFFBEF, dark: 0xEDE6D3)
    static let paperInk = adaptive(light: 0x2E2A22, dark: 0x2E2A22)
    static let stampStop = adaptive(light: 0xA7352C, dark: 0x9A2B23)
    static let stampWait = adaptive(light: 0x7A4906, dark: 0x6E4205)

    enum Space {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let inset: CGFloat = 20
        static let section: CGFloat = 28
        static let generous: CGFloat = 40
    }

    static let cornerRadius: CGFloat = 20
    static let contentWidth: CGFloat = 680
    static let display = Font.system(.largeTitle, design: .serif, weight: .medium)
    static let heading = Font.system(.title2, design: .serif, weight: .semibold)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

extension View {
    func homerSurface() -> some View {
        padding(HomerTheme.Space.inset)
            .background(HomerTheme.surface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: HomerTheme.cornerRadius)
                    .strokeBorder(HomerTheme.separator, lineWidth: 0.5)
            }
    }

    func homerScreen() -> some View {
        background(HomerTheme.canvas.ignoresSafeArea())
            .foregroundStyle(HomerTheme.ink)
            .tint(HomerTheme.accent)
            .datePickerStyle(HomerDateStyle())
    }

    /// For a button on a title bar, in place of `disabled`. A page's text colour also reaches the sheets
    /// opened from it, and a button drawn in that colour looks the same whether it's on or off.
    func barButton(off: Bool) -> some View {
        foregroundStyle(off ? AnyShapeStyle(HomerTheme.ink.opacity(0.35)) : AnyShapeStyle(.tint)).disabled(off)
    }

    func homerContent() -> some View {
        frame(maxWidth: HomerTheme.contentWidth, alignment: .leading)
            .padding(HomerTheme.Space.inset)
            .frame(maxWidth: .infinity)
    }
}

/// The usual compact picker. At the largest text sizes the date takes the whole line and squeezes its name
/// into a column of letters, so there the name goes above it.
private struct HomerDateStyle: DatePickerStyle {
    func makeBody(configuration: Configuration) -> some View { Row(date: configuration) }

    private struct Row: View {
        @Environment(\.dynamicTypeSize) private var size
        let date: Configuration

        var body: some View {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    date.label.fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
                    picker.labelsHidden()
                }
            } else {
                picker
            }
        }

        private var picker: some View {
            let first = date.minimumDate ?? .distantPast
            let last = date.maximumDate ?? .distantFuture
            return DatePicker(selection: date.$selection, in: first...last, displayedComponents: date.displayedComponents) {
                date.label
            }
            .datePickerStyle(.compact)
        }
    }
}
