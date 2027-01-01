import HomerDomain
import SwiftUI
import UIKit

/// One process-lifetime observer. The notification identifies the scene,
/// including when a presented camera has obscured the underlying SwiftUI
/// hierarchy or another iPad window is still active.
@MainActor final class PrivacyCoverWindowController: NSObject {
    private final class PrivacyWindow: UIWindow {
        override var canBecomeKey: Bool { false }
    }

    private typealias Covers = ScenePrivacy<UIWindowScene, UIWindow>
    private static var installed: PrivacyCoverWindowController?
    private let covers: Covers

    static func install(name: String) {
        guard installed == nil else { return }
        installed = PrivacyCoverWindowController(name: name)
    }

    private init(name: String) {
        covers = Covers { scene in
            let cover = PrivacyWindow(windowScene: scene)
            let display = UIHostingController(rootView: PrivacyCoverView(name: name))
            cover.windowLevel = .alert + 1
            cover.isOpaque = true
            cover.backgroundColor = .systemBackground
            cover.accessibilityViewIsModal = true
            display.view.backgroundColor = .systemBackground
            cover.rootViewController = display
            UIView.performWithoutAnimation {
                cover.isHidden = false
                cover.layoutIfNeeded()
            }
            return cover
        } hide: { cover in
            cover.isHidden = true
            cover.rootViewController = nil
        }
        super.init()
        let center = NotificationCenter.default
        for event in [UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification,
                      UIScene.willEnterForegroundNotification, UIScene.didActivateNotification,
                      UIScene.didDisconnectNotification] {
            center.addObserver(self, selector: #selector(receive(_:)), name: event, object: nil)
        }
    }

    // UIKit posts lifecycle notifications synchronously on the main
    // thread. Do not queue an update behind the switcher's snapshot.
    @objc private func receive(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        let event: Covers.Event
        switch notification.name {
        case UIScene.willDeactivateNotification: event = .deactivating
        case UIScene.didEnterBackgroundNotification: event = .background
        case UIScene.willEnterForegroundNotification: event = .foreground
        case UIScene.didActivateNotification: event = .active
        case UIScene.didDisconnectNotification: event = .disconnected
        default: return
        }
        covers.receive(event, for: scene)
    }
}
