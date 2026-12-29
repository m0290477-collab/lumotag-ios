import Foundation
import SwiftUI

// Build 8: advanced settings types and the runtime snapshot the game reads every frame (no UserDefaults reads in
// the hot loop). `GameConfig.settings` is updated on the main thread whenever the player changes a setting.

/// Graphics preset. Each preset caps the PerfGuard level (the thermal guard can still lower it further, never raise).
enum QualityPreset: String, Codable, CaseIterable, Identifiable {
    case auto, low, medium, high, ultra
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .auto: return ar ? "تلقائي" : L.tr("Auto")
        case .low: return ar ? "منخفض" : L.tr("Low")
        case .medium: return ar ? "متوسط" : L.tr("Medium")
        case .high: return ar ? "عالي" : L.tr("High")
        case .ultra: return ar ? "فائق" : L.tr("Ultra")
        }
    }

    struct Caps: Equatable {
        /// Highest PerfGuard level this preset allows (0 light ... 2 full).
        var maxLevel: Int
        /// 2048 weapon maps allowed (still only on iPhone 15 Pro and newer while the phone is cool).
        var hiRes: Bool
        /// Particle multiplier on top of PerfGuard's own.
        var effects: Float
        /// Room damage: big "break" cut-outs textured from the camera frame.
        var cutouts: Bool
        /// LiDAR scene reconstruction (room mesh). Off = plane raycasts only.
        var sceneMesh: Bool
        /// Live bullet-hole / crack decals.
        var maxDecals: Int
        /// Metal reflections from the room (environment texturing).
        var reflections: Bool
    }

    var caps: Caps {
        switch self {
        // build 11: no camera cut-outs anywhere, small decal counts (light scorch marks only), no reflections on Auto
        case .low: return Caps(maxLevel: 0, hiRes: false, effects: 0.5, cutouts: false, sceneMesh: false, maxDecals: 10, reflections: false)
        case .medium: return Caps(maxLevel: 1, hiRes: false, effects: 0.75, cutouts: false, sceneMesh: true, maxDecals: 16, reflections: false)
        case .high: return Caps(maxLevel: 2, hiRes: true, effects: 1, cutouts: false, sceneMesh: true, maxDecals: 24, reflections: false)
        case .ultra: return Caps(maxLevel: 2, hiRes: true, effects: 1, cutouts: false, sceneMesh: true, maxDecals: 24, reflections: true)
        case .auto: return Caps(maxLevel: 2, hiRes: true, effects: 1, cutouts: false, sceneMesh: true, maxDecals: 24, reflections: false)
        }
    }
}

enum CrosshairStyle: String, Codable, CaseIterable, Identifiable {
    case cross, dot, circle, chevron
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .cross: return ar ? "صليب" : L.tr("Cross")
        case .dot: return ar ? "نقطة" : L.tr("Dot")
        case .circle: return ar ? "دائرة" : L.tr("Circle")
        case .chevron: return ar ? "سهم" : L.tr("Chevron")
        }
    }
}

enum HitMarkerStyle: String, Codable, CaseIterable, Identifiable {
    case cross, ring, off
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .cross: return ar ? "علامة X" : L.tr("X marker")
        case .ring: return ar ? "حلقة" : L.tr("Ring")
        case .off: return ar ? "بدون" : L.tr("Off")
        }
    }
}

/// Colour-blind palettes: replace the red/green signals (target lock, damage, health) with colours that stay
/// distinct for each type.
enum ColorBlindMode: String, Codable, CaseIterable, Identifiable {
    case off, protanopia, deuteranopia, tritanopia
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .off: return ar ? "عادي" : L.tr("Off")
        case .protanopia: return ar ? "عمى الأحمر" : L.tr("Protanopia")
        case .deuteranopia: return ar ? "عمى الأخضر" : L.tr("Deuteranopia")
        case .tritanopia: return ar ? "عمى الأزرق" : L.tr("Tritanopia")
        }
    }
    /// Crosshair colour when it is on a target.
    var lock: UInt32 {
        switch self {
        case .off, .tritanopia: return 0xFF3B3B
        case .protanopia, .deuteranopia: return 0xFFB000
        }
    }
    /// Damage flash / danger colour.
    var danger: UInt32 {
        switch self {
        case .off: return 0xFF4A4A
        case .protanopia, .deuteranopia: return 0x3D7BFF
        case .tritanopia: return 0xFF3B7A
        }
    }
    /// "Good" signal (healthy shield).
    var good: UInt32 {
        switch self {
        case .off: return 0xB6FF3B
        case .protanopia, .deuteranopia: return 0x3DF5FF
        case .tritanopia: return 0x4DFFB0
        }
    }
}

/// Runtime snapshot of the player's settings (main thread).
enum GameConfig {
    static var settings = Settings() { didSet { apply() } }

    static var caps: QualityPreset.Caps {
        var c = settings.quality.caps
        if !settings.hiResTextures { c.hiRes = false }
        c.effects *= Float(settings.effectsDensity)
        // build 16: Battery saver turns the heavy parts off (room mesh, reflections, 2048 maps), halves the particles
        // and caps effects at the reduced level
        if PowerSaver25.now {
            c.maxLevel = min(c.maxLevel, 1)
            c.effects *= 0.5
            c.sceneMesh = false
            c.reflections = false
            c.hiRes = false
        }
        return c
    }
    /// Room damage on (the Settings toggle).
    static var roomDamage: Bool { settings.roomDamage }
    /// Build 11: the LiDAR room mesh only runs when an optional room feature needs it (drones using real cover, or
    /// the treasure hunt). Set by the match before the AR session starts. Off = cheap plane ray casts only.
    static var wantsRoomMesh = false
    /// Build 25: Auto = 60 fps on A15+ while cool (30 when warm or Battery saver), else the manual choice.
    static var frameRate: Int {
        Camera25.frameRate(setting: settings.frameRate, auto: settings.autoFrameRate, capable: DeviceClass25.capable60,
                           thermalNominal: ProcessInfo.processInfo.thermalState == .nominal, saver: PowerSaver25.now)
    }

    /// Pushes the audio / haptics levels into their engines.
    static func apply() {
        let s = settings
        SFX.shared.sfxLevel = Float(s.masterVolume * s.sfxVolume)
        SFX.shared.voiceLevel = Float(s.masterVolume * s.voiceVolume)
        Music.shared.level = Float(s.masterVolume * s.musicVolume)
        // build 25: turning match music off mid-match stops it at once (on turns back on at the next track change)
        let wasOn = Music.matchMusic
        Music.matchMusic = s.matchMusic
        if wasOn && !s.matchMusic && Music.shared.isMatchTrack { Music.shared.stop() }
        Haptics.shared.strength = Float(s.hapticStrength)
        ArenaCore.occlusionWanted = s.occlusion
        ArenaCore.cameraView = s.cameraView
        Captions.enabled = s.captions
    }
}
