import Foundation

// Build 31: bug-fix pass (owner 2026-12-30: "find what's wrong with the game"). Pure rules here so the tests can
// check them without a screen.

/// Armory › Emotes layout: the preview column has a fixed width and the tile grid takes the rest, with as many
/// columns as fit tiles of at least `minTile` points (builds 28-30 squeezed two columns into ~200 pt).
enum Emote31 {
    static let previewWidth: Double = 200
    static let minTile: Double = 172
    static func columns(width: Double) -> Int {
        guard width.isFinite, width > 0 else { return 1 }
        return max(1, min(4, Int((width + 8) / (minTile + 8))))
    }
}

/// Daily / weekly challenge kinds a player can actually finish. "Party matches" needs friends in the same room
/// (Online was removed in build 28), so it is never handed out any more.
enum Challenge31 {
    static var pickable: [DailyChallenge.Kind] { DailyChallenge.Kind.allCases.filter { $0 != .matches } }
}

/// The mode picker opens on a group it can show (Online is no longer a way to play).
enum ModeGroup31 {
    static func opening(_ wanted: ArenaGroup, current: ArenaGroup?) -> ArenaGroup {
        if ArenaGroup.playable.contains(wanted) { return wanted }
        if let c = current, ArenaGroup.playable.contains(c) { return c }
        return .solo
    }
}

/// What happens to a running match when its screen stops being visible.
/// - covered (the in-match HUD editor or another full-screen page on top): only pause the camera and the frame
///   loop; the run itself (kill-streak meter, gadgets on the floor, the saved resume point, loaded weapons) stays.
/// - left on purpose (Leave / Home / Play again): the full stop.
enum MatchLife31 {
    enum Reason { case covered, left }
    /// Build 28-30 ran the full stop for both, so opening "Edit HUD" from the pause menu reset the kill-streak meter,
    /// removed placed gadgets and forgot the resume point.
    static func fullStop(_ r: Reason) -> Bool { r == .left }
    /// Coming back from a cover: the camera restarts only when the pause card is not up (battery rule of build 25).
    static func cameraOnReturn(paused: Bool, backgrounded: Bool, online: Bool) -> Bool {
        !PauseCamera25.shouldStop(paused: paused, backgrounded: backgrounded, online: online) && !backgrounded
    }
}

/// The ability activation call sits under the crosshair, never on it (it covered the aim point for 1.4 s).
enum AbilityCall31 {
    static let offsetY: Double = 104
    static let symbolSize: Double = 40
}
