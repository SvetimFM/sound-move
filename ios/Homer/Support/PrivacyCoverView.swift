import SwiftUI

/// The only text here is the fixed app name. The host window supplies
/// a solid background even before SwiftUI paints its first frame.
struct PrivacyCoverView: View {
    let name: String

    var body: some View {
        ZStack {
            HomerTheme.canvas.ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "house.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(HomerTheme.accent)
                Text(name)
                    .font(HomerTheme.display)
                    .foregroundStyle(HomerTheme.ink)
            }
        }
    }
}

#Preview {
    PrivacyCoverView(name: "Sound Move")
}
