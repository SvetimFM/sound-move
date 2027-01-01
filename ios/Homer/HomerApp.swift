import HomerData
import SwiftUI

@main
struct HomerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var opening = Result { try AppEnvironment() }

    init() {
        PrivacyCoverWindowController.install(name: "Sound Move")
    }

    var body: some Scene {
        WindowGroup {
            switch opening {
            case .success(let environment):
                RootView()
                    .environment(environment)
                    .task { appDelegate.environment = environment }
            case .failure(let error):
                // Never start cloud transport or accept an entry in volatile
                // storage when opening the real files failed.
                NavigationStack {
                    StartupUnavailable(storage: true,
                                       finishingSwitch: error as? HouseholdStorage.Failure == .finishingSwitch) {
                        opening = Result { try AppEnvironment() }
                        if case .success = opening { return true }
                        return false
                    }
                }
                .tint(HomerTheme.accent)
            }
        }
    }
}
