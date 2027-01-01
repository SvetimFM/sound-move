import HomerDomain
import Testing

@MainActor @Suite struct ScenePrivacyTests {
    private final class Scene {
        let id: Int
        init(_ id: Int) { self.id = id }
    }

    private final class Cover {
        let id: Int
        init(_ scene: Scene) { id = scene.id }
    }

    private typealias Privacy = ScenePrivacy<Scene, Cover>

    @Test func B2857ThroughB2864TwoWindowsInEveryFourEventOrder() throws {
        let windows = [Scene(0), Scene(1)]
        let transitions = Privacy.Event.allCases
        let base = 2 * transitions.count
        // 10,000 four-event sequences. Compare actual cover lifetimes
        // against each individual scene's last transition, independently.
        for sequence in 0..<(base * base * base * base) {
            var visible = [Int: Cover]()
            var expected = Set<Int>()
            var created = 0
            var putAway = 0
            var replacements = 0
            let covers = Privacy { scene in
                let cover = Cover(scene)
                if visible.updateValue(cover, forKey: scene.id) != nil { replacements += 1 }
                created += 1
                return cover
            } hide: { cover in
                if visible.removeValue(forKey: cover.id) !== cover { replacements += 1 }
                putAway += 1
            }
            var code = sequence
            for _ in 0..<4 {
                let move = code % base
                code /= base
                let window = windows[move / transitions.count]
                let event = transitions[move % transitions.count]
                let other = visible[1 - window.id]
                let old = visible[window.id]
                switch event {
                case .active, .disconnected: expected.remove(window.id)
                default: expected.insert(window.id)
                }
                covers.receive(event, for: window)
                if Set(visible.keys) != expected || visible[1 - window.id] !== other ||
                    (old != nil && expected.contains(window.id) && visible[window.id] !== old) {
                    Issue.record("Wrong scene or duplicate window in sequence \(sequence)")
                    return
                }
            }
            for window in windows { covers.receive(.disconnected, for: window) }
            if !visible.isEmpty || created != putAway || replacements != 0 {
                Issue.record("Unbalanced cover lifetime in sequence \(sequence)")
                return
            }
        }
    }

    @Test func B2864SceneDisconnectReleasesItsReferences() {
        weak var lastScene: Scene?
        weak var lastCover: Cover?
        let privacy = Privacy { scene in
            let cover = Cover(scene)
            lastCover = cover
            return cover
        } hide: { _ in }
        do {
            let scene = Scene(1)
            lastScene = scene
            privacy.receive(.deactivating, for: scene)
            privacy.receive(.background, for: scene)
            privacy.receive(.foreground, for: scene)
            #expect(lastCover != nil)
            privacy.receive(.disconnected, for: scene)
            #expect(lastCover == nil)
        }
        #expect(lastScene == nil)
        withExtendedLifetime(privacy) {}
    }

    @MainActor private final class Reference {
        weak var current: Privacy?
    }

    @Test func B2867RetiredWindowCannotReplaceANewerCoverWhileShowing() {
        let scene = Scene(0)
        for removal in [Privacy.Event.active, .disconnected] {
            let reference = Reference()
            var shown = [Cover]()
            var hidden = [Cover]()
            let privacy = Privacy { window in
                let cover = Cover(window)
                shown.append(cover)
                if shown.count == 1 {
                    reference.current?.receive(.background, for: window)
                    reference.current?.receive(removal, for: window)
                    reference.current?.receive(.deactivating, for: window)
                }
                return cover
            } hide: { hidden.append($0) }
            reference.current = privacy
            privacy.receive(.deactivating, for: scene)
            #expect(shown.count == 2 && hidden.count == 1)
            #expect(hidden.first === shown.first)
            privacy.receive(.active, for: scene)
            #expect(hidden.count == 2 && hidden.last === shown.last)
        }
    }

    @Test func B2867DeactivationWhileHidingCreatesANewCover() {
        let reference = Reference()
        let scene = Scene(0)
        var shown = [Cover]()
        var hidden = [Cover]()
        let privacy = Privacy { window in
            let cover = Cover(window)
            shown.append(cover)
            return cover
        } hide: { cover in
            hidden.append(cover)
            if hidden.count == 1 { reference.current?.receive(.deactivating, for: scene) }
        }
        reference.current = privacy
        privacy.receive(.background, for: scene)
        privacy.receive(.active, for: scene)
        #expect(shown.count == 2 && hidden.count == 1)
        privacy.receive(.disconnected, for: scene)
        #expect(hidden.count == 2 && hidden.last === shown.last)
    }
}
