import HomerDomain
import UIKit
import UserNotifications

/// Forwards CloudKit's silent push to a running sync pass
/// (docs/briefs/phase-1a-household-log-and-sync.md "Fix round 1" item 1). `environment` is set
/// once, right after `HomerApp` creates its `AppEnvironment`, by `HomerApp.body`'s `.task`; a
/// push that arrives before that assignment lands is simply missed - the next trigger (a commit,
/// or the scene becoming active) catches up.
///
/// Registering for remote notifications is harmless without the real entitlement: an unsigned
/// build or a simulator with no iCloud account just never gets a token, so no push ever arrives
/// to forward, and `AppEnvironment.makeSyncer` already keeps `CloudKitSyncTransport` - the only
/// thing that would actually receive one - behind `HOMER_CLOUDKIT_ENTITLED`.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private var pendingChecklist = false
    var environment: AppEnvironment? {
        didSet {
            if pendingChecklist, let environment {
                environment.showReminderOverview = true
                pendingChecklist = false
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              response.notification.request.identifier.hasPrefix(PhoneNotice.prefix) else { return }
        await openChecklist()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notification.request.identifier.hasPrefix(PhoneNotice.prefix) ? [.banner, .list] : []
    }

    private func openChecklist() {
        if let environment { environment.showReminderOverview = true }
        else { pendingChecklist = true }
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?,
    ) -> Bool {
        #if !HOMER_REHEARSAL
        if !LocalChecklistCenter.rehearsing {
            UNUserNotificationCenter.current().delegate = self
        }
        application.registerForRemoteNotifications()
        #endif
        return true
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    ) async -> UIBackgroundFetchResult {
        guard let environment else { return .noData }
        let didSync = await environment.runSyncPass()
        return didSync ? .newData : .noData
    }
}
