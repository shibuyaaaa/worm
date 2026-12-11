import Foundation

/// Developer-only toggles. These gate in-progress or behind-the-scenes surfaces
/// that aren't part of the shipping experience yet.
enum DevFlags {
    /// When `true`, the app replays onboarding on every launch without clearing
    /// node snapshots or credentials. For working on the FTUE without forcing
    /// reconnects. Flip to `false` for normal app routing.
    static let constantTesting = false

    /// When `true`, home renders the full forest "world" (backdrop + foreground).
    /// When `false`, that environment is stripped and home is just the worm, its
    /// shadow, the apples, and the flow on the plain paper background.
    static let sceneEnabled = false

    /// Gates the delivery-time picker's "scene": the living sky gradient and the
    /// rising sun/moon behind the wheel. When `false`, the picker (and the notify/
    /// done steps) sit on the plain paper background with plain ink text — no
    /// time-of-day visualizer at all.
    static let deliveryTimeSceneEnabled = false

    /// Gates the daily food journey that follows the time-of-day picker: the base
    /// apples and the drip. When `false`, the first run ends at the delivery-time
    /// step (nothing feeds in yet) and home is just the worm on every launch. The
    /// whole flow stays wired behind this flag — flip to `true` to bring it back.
    static let dailyFoodJourneyEnabled = false

    /// Debug-only Profile controls: live progression readout, timer shortcuts,
    /// notification tests, and cosmetic previews. The view gates this at compile time.
    static let showProgressionDevPanel = true

    /// Clears the onboarding/name flags so the first-time experience shows again.
    /// (Node snapshots/tokens are cleared via each node's `disconnect()`.)
    @MainActor
    static func resetOnboarding() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "worm.hasCompletedOnboarding")
        defaults.removeObject(forKey: "worm.userName")
        defaults.removeObject(forKey: "worm.name")
        // The delivery-time step is part of the first run — replay it too.
        defaults.removeObject(forKey: NodeProgression.hasChosenDeliveryTimeKey)
        defaults.removeObject(forKey: NodeProgression.deliveryHourKey)
        defaults.removeObject(forKey: NodeProgression.deliveryMinuteKey)
    }

    /// Worm's first impression from onboarding, kept so the server can explain
    /// picks against it (sent as the "glance" profile slice).
    static let glanceKey = "worm.glance"

    /// Dev only: empty the finds list so the next launch digs first finds again
    /// (and re-reads their explanations). Finds otherwise never expire.
    static func clearFinds() {
        for key in ["worm.finds", "worm.finds.gone", "worm.finds.firstDone", "worm.lastRevealedDate"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// Everything `resetOnboarding()` clears, plus the dig state home keeps, so the
    /// app opens exactly like a first launch: onboarding (with a real Spotify
    /// connect), the delivery-time step, then a fresh dig. Node snapshots and
    /// tokens stay; onboarding forces a real OAuth pass anyway.
    @MainActor
    static func restartFirstRun() {
        resetOnboarding()
        let defaults = UserDefaults.standard
        for key in ["worm.digRecs", "worm.digRevealDate", "worm.lastRevealedDate", "worm.digStartedAt",
                    NodeProgression.deliveryTestDeadlineKey] {
            defaults.removeObject(forKey: key)
        }
    }
}
