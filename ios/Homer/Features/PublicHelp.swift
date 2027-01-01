import SwiftUI

struct StartupUnavailable: View {
    var storage = false
    var restoring = false
    var finishingSwitch = false
    let retry: () async -> Bool
    @State private var working = false
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                HomerEyebrow(title: "Sound Move")
                if finishingSwitch {
                    HomerSectionHeading(title: "Finish switching households",
                        detail: "Your choice was saved. The previous household has been removed from the list. Unlock this device and check storage so Homer can finish removing its files and key before opening another household.")
                } else {
                    HomerSectionHeading(title: restoring ? "Couldn’t restore your household yet" : "Can’t open your household",
                        detail: restoring
                            ? "Check your connection. In Settings, sign in to the same Apple Account you used to choose this household, then try again. Homer keeps your selection."
                            : "Unlock your device and check available storage. Keep the app and any original files on your phone. You can retry here.")
                }
                Label("Entries are unavailable until your records open. Keep notes and receipts separately for now.",
                      systemImage: "exclamationmark.triangle").font(.subheadline)
                if failed {
                    Text(storage ? "Storage is still unavailable. No temporary move was created." : "Still unavailable. Try again later.")
                        .foregroundStyle(HomerTheme.warning).accessibilityAddTraits(.isStaticText)
                }
                Button {
                    guard !working else { return }
                    working = true
                    Task {
                        failed = !(await retry())
                        working = false
                    }
                } label: {
                    if working { ProgressView("Checking…") }
                    else { Text("Try again") }
                }.buttonStyle(HomerPrimaryButtonStyle()).disabled(working)
                .accessibilityIdentifier("startup.retry")
                PublicHelpButton()
                QuickMoverButtons()
                MovingHelpButton()
                PaperGuide()
            }.homerContent()
        }.homerScreen()
    }
}
