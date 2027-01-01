/// One independently retained screen cover per system scene. UIKit can
/// send multiple notifications for a single transition. Hold each cover
/// through foreground entry until that exact scene becomes interactive.
@MainActor public final class ScenePrivacy<Scene: AnyObject, Cover: AnyObject> {
    public enum Event: CaseIterable, Sendable {
        case deactivating, background, foreground, active, disconnected
    }

    private final class Slot {
        let scene: Scene
        var cover: Cover?
        init(_ scene: Scene) { self.scene = scene }
    }
    private var slots = [ObjectIdentifier: Slot]()
    private let show: @MainActor (Scene) -> Cover
    private let hide: @MainActor (Cover) -> Void

    public init(show: @escaping @MainActor (Scene) -> Cover, hide: @escaping @MainActor (Cover) -> Void) {
        self.show = show
        self.hide = hide
    }

    public func receive(_ event: Event, for scene: Scene) {
        let identity = ObjectIdentifier(scene)
        switch event {
        case .deactivating, .background, .foreground:
            guard slots[identity] == nil else { return }
            // Reserve before touching the UI. A synchronous reentry can
            // detach this exact slot or replace it during window creation.
            let slot = Slot(scene)
            slots[identity] = slot
            let cover = show(scene)
            if slots[identity] === slot { slot.cover = cover }
            else { hide(cover) }
        case .active, .disconnected:
            // Remove before teardown, so a new interruption can cover
            // this scene even while its retired window is being hidden.
            if let cover = slots.removeValue(forKey: identity)?.cover { hide(cover) }
        }
    }
}
