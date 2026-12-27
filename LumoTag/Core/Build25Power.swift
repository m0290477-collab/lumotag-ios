import Foundation
import UIKit

/// Build 25 (owner, build 24: 8 % battery in 16 min on screen ≈ 30 %/hour): Battery saver.
/// - ON by default: matches run at 30 fps with lighter effects (half the particles, effects level ≤ 1, no HDR,
///   no reflections / room mesh / people occlusion / cinematic edges). Turning it off = "High performance"
///   (Auto 60 fps on newer phones while cool).
/// - Even with it off, saver turns on by itself while Low Power Mode is on, the battery is under 20 % (not charging)
///   or the phone is hot (thermal serious / critical).
/// - Menus render static (2D weapon pictures, no 3D turntable) while saver applies; the match pause card stops
///   the camera / AR session; the shot audio engine pauses in the background.
enum PowerSaver25 {
    /// Pure rule (unit tested).
    static func active(setting: Bool, lowPowerMode: Bool, battery: Float, charging: Bool,
                       thermal: ProcessInfo.ThermalState) -> Bool {
        if setting || lowPowerMode { return true }
        if thermal == .serious || thermal == .critical { return true }
        if battery >= 0, battery < 0.2, !charging { return true }   // -1 = unknown (Simulator)
        return false
    }

    /// Why saver turned itself on (nil = the player's setting or nothing).
    static func autoReason(lowPowerMode: Bool, battery: Float, charging: Bool, thermal: ProcessInfo.ThermalState) -> String? {
        if lowPowerMode { return "lowPower" }
        if thermal == .serious || thermal == .critical { return "hot" }
        if battery >= 0, battery < 0.2, !charging { return "battery" }
        return nil
    }

    /// Cached device readings (written on the main thread by `start()` and the notifications).
    private(set) static var batteryLevel: Float = -1
    private(set) static var charging = false
    private static var started = false

    /// Battery saver applies right now (setting or an automatic reason).
    static var now: Bool {
        active(setting: GameConfig.settings.batterySaver, lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
               battery: batteryLevel, charging: charging, thermal: ProcessInfo.processInfo.thermalState)
    }

    /// Call once on the main thread at launch.
    static func start() {
        guard !started else { return }
        started = true
        UIDevice.current.isBatteryMonitoringEnabled = true
        read()
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { _ in PowerSaver25.read() }
        nc.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { _ in PowerSaver25.read() }
    }

    private static func read() {
        let d = UIDevice.current
        batteryLevel = d.batteryLevel
        charging = d.batteryState == .charging || d.batteryState == .full
    }
}

/// Build 25 (battery): the match pause card stops the camera / AR session. Not in the online race (shared clock,
/// the session must keep tracking) and not when the app is already in the background (that path pauses it itself).
enum PauseCamera25 {
    static func shouldStop(paused: Bool, backgrounded: Bool, online: Bool) -> Bool {
        paused && !backgrounded && !online
    }
}
