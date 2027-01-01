import Foundation
import HomerData
import HomerDomain
import UserNotifications

/// Keep framework objects on one executor. Only authorization, opaque keys
/// and the fixed text / calendar trigger cross into the system adapter.
@MainActor final class LocalChecklistCenter: PhoneReminderCenter {
    static func build() -> any PhoneReminderCenter {
        #if DEBUG || HOMER_REHEARSAL
        if rehearsing { return RehearsalAlerts() }
        #endif
        return LocalChecklistCenter()
    }

    static var rehearsing: Bool {
        #if HOMER_REHEARSAL
        true
        #elseif DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-fake-sync")
        #else
        false
        #endif
    }

    func permission() async -> PhoneAuthorization { await Self.status() }
    func askPermission() async throws {
        _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
    }
    func pendingIDs() async -> Set<String> { await Self.identifiers(pending: true) }
    func deliveredIDs() async -> Set<String> { await Self.identifiers(pending: false) }
    func cancel(_ pending: Set<String>) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Array(pending))
    }
    func dismiss(_ delivered: Set<String>) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: Array(delivered))
    }
    func schedule(_ notice: PhoneNotice) async throws { try await Self.add(notice) }

    @concurrent private static func status() async -> PhoneAuthorization {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized:
            if settings.alertSetting == .enabled { return .enabled }
            return settings.notificationCenterSetting == .enabled ? .quiet : .denied
        case .notDetermined: return .notDetermined
        case .provisional: return .quiet
        case .denied, .ephemeral: return .denied
        @unknown default: return .unavailable
        }
    }

    @concurrent private static func identifiers(pending: Bool) async -> Set<String> {
        let center = UNUserNotificationCenter.current()
        if pending { return Set(await center.pendingNotificationRequests().map(\.identifier)) }
        return Set(await center.deliveredNotifications().map(\.request.identifier))
    }

    @concurrent private static func add(_ notice: PhoneNotice) async throws {
        let message = UNMutableNotificationContent()
        message.title = PhoneNotice.title
        message.body = PhoneNotice.body
        let trigger = UNCalendarNotificationTrigger(dateMatching: notice.components, repeats: false)
        guard trigger.nextTriggerDate() != nil else { throw PhoneReminderError.changed }
        let request = UNNotificationRequest(identifier: notice.id, content: message, trigger: trigger)
        try await UNUserNotificationCenter.current().add(request)
    }
}

#if DEBUG || HOMER_REHEARSAL
/// No system prompts and no real notifications from seeded walkthroughs.
@MainActor private final class RehearsalAlerts: PhoneReminderCenter {
    var active = Set<String>()
    var status: PhoneAuthorization = .notDetermined
    func permission() async -> PhoneAuthorization { status }
    func askPermission() async throws { status = .enabled }
    func pendingIDs() async -> Set<String> { active }
    func deliveredIDs() async -> Set<String> { [] }
    func cancel(_ pending: Set<String>) { active.subtract(pending) }
    func dismiss(_ delivered: Set<String>) {}
    func schedule(_ notice: PhoneNotice) async throws { active.insert(notice.id) }
}
#endif
