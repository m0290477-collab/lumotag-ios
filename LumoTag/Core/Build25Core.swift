import CoreGraphics
import Foundation
import simd

// Build 25 (owner feedback on build 24, real iPhone recording of Team vs bots):
// "robots too close, the screen is confusing / cluttered, and my camera looks zoomed-in everywhere",
// music during matches is annoying, and the mode screens "have no soul, no pictures".
// Pure rules only (no ARKit / RealityKit / SwiftUI), all unit-tested in Build25Tests.

// MARK: - Camera: no digital zoom, widest picture

enum CameraZoom25 {
    /// The zoom factor the AR camera device must run at: its minimum (1.0 = the true 1x wide lens, no digital
    /// crop). ARKit normally leaves it at 1, but nothing in the app may ever leave it above that.
    static func target(minAvailable: Double, maxAvailable: Double) -> Double {
        let lo = max(1.0, minAvailable.isFinite ? minAvailable : 1.0)
        return min(lo, max(lo, maxAvailable.isFinite ? maxAvailable : lo))
    }

    /// True when the device is digitally zoomed (anything over the target by more than a rounding error).
    static func isZoomed(current: Double, minAvailable: Double) -> Bool {
        current > target(minAvailable: minAvailable, maxAvailable: current) + 0.001
    }

    /// Build 25 settings migration: the old "Fill screen" camera view cuts ~40% of the 4:3 picture off on a
    /// 19.5:9 iPhone (it looks like a 1.6x zoom). Saves older than build 25 that are on Fill move to Wide once.
    static func migrate(_ view: CameraView, fromVersion ver: Int) -> CameraView {
        ver < 25 && view == .fill ? .wide : view
    }
}

// MARK: - Spawn and approach distances (robots, drones, waves)

enum Spawn25 {
    /// New enemies appear at least this far away (horizontal metres) …
    static let spawnMin: Float = 5.0
    /// … preferably 5-8 m, never further than 10 m (build 27: closer so they read clearly).
    static let preferredMin: Float = 5.0
    static let preferredMax: Float = 8.0
    static let spawnMax: Float = 10.0
    /// They never walk / fly inside this distance of where you stand now: they hold position and strafe.
    static let holdMin: Float = 4.0
    /// Bosses keep further back.
    static let bossHold: Float = 5.0
    static let bossMin: Float = 5.5
    /// Engagement band enemies pace in after spawning.
    static let bandMin: Float = 4.0
    static let bandMax: Float = 7.0
    /// Half-width (radians) of the arc in front of you where new enemies are spread (≈ the camera's view).
    static let frontArc: Float = 0.55
    /// Minimum angle between two enemies when they appear (spread across the view, not stacked).
    static let minGap: Float = 0.22
    static let wallMargin: Float = 0.4

    /// Most enemies on screen at once: Easy 2, Normal 3, Hard and up 4. Waves (no difficulty) count as Normal.
    static func maxAlive(_ d: BotDifficulty?) -> Int {
        guard let d else { return 3 }
        switch d {
        case .easy: return 2
        case .normal: return 3
        default: return 4
        }
    }

    /// Spawn radius for a direction. `unit` 0...1 picks inside the preferred band. `roomFree` is the free distance
    /// measured in that direction (nil = not measured / open). When the room is large enough the enemy stays in
    /// front of the real wall; in a smaller room it still appears at 5 m (through the wall, like the rift targets),
    /// never closer.
    static func radius(unit: Float, roomFree: Float?) -> Float {
        let u = max(0, min(1, unit))
        let wanted = preferredMin + (preferredMax - preferredMin) * u
        guard let f = roomFree, f.isFinite, f < RoomArena.range - 0.01 else { return min(spawnMax, wanted) }
        let room = f - wallMargin
        return max(spawnMin, min(wanted, room))
    }

    /// Pacing radius (after spawning): inside 4-7 m, never under the hold distance.
    static func band(unit: Float) -> Float {
        let u = max(0, min(1, unit))
        return bandMin + (bandMax - bandMin) * u
    }

    /// Hold distance from the player right now.
    static func hold(boss: Bool) -> Float { boss ? bossHold : holdMin }

    /// World yaw for a new enemy: inside the arc in front of you, away from the enemies already there.
    /// `existing` are their world yaws. `pick` 0...1 is the random draw (tests pass fixed values).
    static func angle(facing: Float, existing: [Float], pick: Float) -> Float {
        let slots = 7
        var best: (Float, Float)? = nil   // (angle, score)
        for i in 0..<slots {
            let off = -frontArc + 2 * frontArc * Float(i) / Float(slots - 1)
            let a = facing + off
            let gap = existing.map { abs(angleGap($0, a)) }.min() ?? .pi
            // prefer free slots; among free ones the random draw decides, a little bias to the middle
            let free = gap >= minGap ? 1 as Float : 0
            let jitter = fract(Float(i) * 0.618 + pick)
            let score = free * 10 + min(gap, 1) * 2 + jitter - abs(off) * 0.4
            if best == nil || score > best!.1 { best = (a, score) }
        }
        return best?.0 ?? facing
    }

    private static func fract(_ x: Float) -> Float { x - floor(x) }

    /// Can the queue release another enemy now?
    static func mayRelease(alive: Int, difficulty: BotDifficulty?, bossAlive: Bool) -> Bool {
        _ = bossAlive   // a boss counts as one of the enemies on screen
        return alive < maxAlive(difficulty)
    }
}

// MARK: - Enemy tags (name + thin HP bar above each robot, red edge arrows for the ones off screen)

struct EnemyTag25: Equatable, Identifiable {
    enum Kind: Equatable { case enemy, boss, pickup }
    var id: String
    var kind: Kind
    var name: String
    /// 0...1 (pickups: 1)
    var hp: Double
    /// Screen position (points, full-screen coordinates). For an off-screen enemy: the edge arrow position.
    var x: CGFloat
    var y: CGFloat
    var onScreen: Bool
    /// Off-screen arrow direction (radians, 0 = right, clockwise in screen space).
    var angle: Double = 0
    /// Distance in metres (rounded), for the label.
    var metres: Int = 0
}

enum EnemyTagRule {
    /// Margin from the screen edge for the off-screen arrows (points).
    static let edge: CGFloat = 26
    /// Where the tag goes. `point` = the projected head position (nil when it does not project), `inFront` =
    /// the enemy is in front of the camera. Returns (x, y, onScreen, angle).
    static func place(point: CGPoint?, inFront: Bool, screen: CGSize, insets: (top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat) = (0, 0, 0, 0))
        -> (x: CGFloat, y: CGFloat, onScreen: Bool, angle: Double) {
        let w = max(1, screen.width), h = max(1, screen.height)
        let minX = insets.left + edge, maxX = w - insets.right - edge
        let minY = insets.top + edge, maxY = h - insets.bottom - edge
        let c = CGPoint(x: w / 2, y: h / 2)
        if let p = point, inFront, p.x >= minX, p.x <= maxX, p.y >= minY, p.y <= maxY {
            return (p.x, p.y, true, 0)
        }
        // direction from the centre; behind the camera the projection flips, so mirror it
        var dx = (point?.x ?? c.x) - c.x
        var dy = (point?.y ?? (c.y + 1)) - c.y
        if !inFront { dx = -dx; dy = -dy }
        if abs(dx) < 0.001 && abs(dy) < 0.001 { dy = 1 }
        let ang = atan2(Double(dy), Double(dx))
        // intersect the ray with the inset rectangle
        let hx = (maxX - minX) / 2, hy = (maxY - minY) / 2
        let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
        let sx = abs(dx) > 0.0001 ? hx / abs(dx) : .greatestFiniteMagnitude
        let sy = abs(dy) > 0.0001 ? hy / abs(dy) : .greatestFiniteMagnitude
        let s = min(sx, sy)
        return (cx + dx * s, cy + dy * s, false, ang)
    }
}

// MARK: - Minimal HUD layout

/// Build 25 minimal HUD (default ON; the build-24 HUD stays as "Detailed"): tiny pause top-left, thin vertical
/// health bar on the left, thin segmented ammo bar on the right, two thin ring buttons AIM (left) and FIRE (right)
/// at the screen edges, zoom chip above AIM, small reload ring near the ammo, one small score chip top-centre.
struct MinimalHUDLayout: Equatable {
    var pause: CGRect
    var health: CGRect
    var ammo: CGRect
    var aim: CGRect
    var fire: CGRect
    var fireLeft: CGRect?
    var reload: CGRect
    var zoom: CGRect
    var score: CGRect
    var lowAmmo: CGPoint
    var pickup: CGRect
    var scan: CGRect?
    /// Build 25: the gadget ring, inward from FIRE at the same height (robot / drone modes).
    var gadget: CGRect? = nil

    static let ring: CGFloat = 64          // ring button diameter (touch target ≥ 64 pt)
    static let barW: CGFloat = 6
    static let small: CGFloat = 34

    /// `screen` full screen size in points, `insets` safe area. `bars` = width of the dark camera side bars (0 when
    /// the picture fills the screen): controls sit centred in them when they are wide enough.
    static func make(screen: CGSize, insets: (top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat),
                     lefty: Bool = false, leftFire: Bool = false, treasure: Bool = false, bars: CGFloat = 0,
                     scale: CGFloat = 1, gadget: Bool = false) -> MinimalHUDLayout {
        let w = screen.width, h = screen.height
        let k = max(0.8, min(1.25, scale)) * (min(w, h) >= 700 ? 1.15 : 1)   // a little bigger on iPad
        let ring = (Self.ring * k).rounded()
        let pad: CGFloat = 10
        let l = max(insets.left, 0) + pad, r = max(insets.right, 0) + pad
        let t = max(insets.top, 0) + 6, b = max(insets.bottom, 0) + 8
        // ring centres: lower third, near the edges (inside the side bars when they fit)
        let useBars = bars >= ring + 8
        let leftX = useBars ? bars / 2 : l + ring / 2 + 18
        let rightX = useBars ? w - bars / 2 : w - r - ring / 2 - 18
        let ringY = min(h - b - ring / 2 - 4, h * 0.70)
        var aim = CGRect(x: leftX - ring / 2, y: ringY - ring / 2, width: ring, height: ring)
        var fire = CGRect(x: rightX - ring / 2, y: ringY - ring / 2, width: ring, height: ring)
        if lefty { swap(&aim, &fire) }
        var fireLeft: CGRect? = nil
        if leftFire {
            // the optional second FIRE sits above AIM on the other side
            let ax = aim.midX
            fireLeft = CGRect(x: ax - ring * 0.42, y: aim.minY - ring * 0.84 - 10, width: ring * 0.84, height: ring * 0.84)
        }
        let zoom = CGRect(x: aim.midX - 22, y: (fireLeft?.minY ?? aim.minY) - 30, width: 44, height: 24)
        // bars: health on the left edge, ammo on the right edge, vertically centred in the upper-middle
        let barH = min(150 * k, h * 0.34)
        let barTop = max(t + 54, h * 0.20)
        let hx = useBars ? bars * 0.28 : l + 2
        let ax = useBars ? w - bars * 0.28 - Self.barW : w - r - 2 - Self.barW
        // health stays on the left and ammo on the right for left-handed players too (information, not controls)
        let health = CGRect(x: hx, y: barTop, width: Self.barW, height: barH)
        let ammo = CGRect(x: ax, y: barTop, width: Self.barW, height: barH)
        let s = Self.small * min(1.1, k)
        let reload = CGRect(x: (lefty ? aim.midX : fire.midX) - s / 2, y: fire.minY - s - 12, width: s, height: s)
        let pause = CGRect(x: (useBars ? bars / 2 - 15 : l), y: t, width: 30, height: 30)
        let score = CGRect(x: w / 2 - 90, y: t, width: 180, height: 24)
        let lowAmmo = CGPoint(x: w / 2 + min(120, w * 0.12), y: h * 0.70)
        let pickup = CGRect(x: w / 2 - 60, y: h - b - 34, width: 120, height: 30)
        var scan: CGRect? = nil
        if treasure { scan = CGRect(x: aim.midX - s / 2, y: zoom.minY - s - 8, width: s, height: s) }
        var out = MinimalHUDLayout(pause: pause, health: health, ammo: ammo, aim: aim, fire: fire, fireLeft: fireLeft,
                                   reload: reload, zoom: zoom, score: score, lowAmmo: lowAmmo, pickup: pickup, scan: scan)
        if gadget {
            let gs = (s * 1.25).rounded()
            // inward from FIRE (towards the middle), level with it; a gap so a thumb on FIRE never hits it
            let gx = fire.midX < w / 2 ? fire.maxX + 16 : fire.minX - 16 - gs
            out.gadget = CGRect(x: gx, y: fire.midY - gs / 2 + ring * 0.18, width: gs, height: gs)
        }
        return out
    }

    /// Every rect the player can touch.
    var touchables: [CGRect] { [pause, aim, fire, reload, zoom] + [fireLeft, scan, gadget].compactMap { $0 } }
}

enum AmmoBar25 {
    enum State: Equatable { case normal, low, empty }
    /// Segments drawn (one per round up to 30; bigger magazines group rounds into 30 segments).
    static func segments(mag: Int) -> Int { max(1, min(30, mag)) }
    static func lit(rounds: Int, mag: Int) -> Int {
        guard mag > 0 else { return 0 }
        let n = segments(mag: mag)
        return Int((Double(max(0, min(rounds, mag))) / Double(mag) * Double(n)).rounded(.up))
    }
    /// LOW AMMO at 30% of the magazine or less (at least 1 round), empty at 0.
    static func state(rounds: Int, mag: Int) -> State {
        if rounds <= 0 { return .empty }
        // build 26: a full magazine is never "low" (a 1-shot launcher showed LOW CHARGE when loaded)
        if rounds >= mag { return .normal }
        if mag >= 4, Double(rounds) <= max(1, Double(mag) * 0.3) { return .low }
        if mag < 4, rounds == 1 { return .low }
        return .normal
    }
}

/// Big centre callouts (TRIPLE TAG, DOWN — back in 3, WAVE 5) become one short line under the crosshair.
enum Callout25 {
    static func short(_ s: String, max n: Int = 22) -> String {
        let t = s.replacingOccurrences(of: "«", with: "").replacingOccurrences(of: "»", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count > n ? String(t.prefix(n - 1)) + "…" : t
    }
    /// Seconds a callout stays.
    static let seconds: Double = 1.4
}

// MARK: - Music

enum MusicRule25 {
    /// Match / boss music plays only when Settings › Audio › Music during matches is on (default off from build
    /// 25: the owner found it very annoying). Menu music always follows the music slider.
    static func allowed(matchTrack: Bool, matchMusic: Bool) -> Bool { !matchTrack || matchMusic }
    /// Menu music is quieter than before (0.45 → 0.28 of the slider level).
    static let menuVolume: Float = 0.28
    static let matchVolume: Float = 0.45
}

// MARK: - Mode catalogue (Home hero tile + full-screen mode picker)

/// What starting a mode does.
enum ModeLaunch25: Equatable {
    case screen(Screen)          // straight to the surroundings check, then the match
    case arena(ArenaMode)        // the rules card with difficulty / drill first
    case online                  // the Online Arena lobby
}

struct PlayMode25: Identifiable, Equatable {
    enum Ribbon: Equatable { case new, limited }
    let id: String
    let group: ArenaGroup
    let hex: UInt32
    let symbol: String
    let en: (title: String, line: String, rules: [String], reward: String)
    let ar: (title: String, line: String, rules: [String], reward: String)
    /// Chips: players, minutes, difficulty / range.
    let players: String
    let minutes: String
    let enDiff: String
    let arDiff: String
    let launch: ModeLaunch25
    var ribbon: Ribbon? = nil
    /// Player level needed (0 = open).
    var unlockLevel: Int = 0
    /// Key art file in the bundle (mode_<id>.jpg), rendered from the game's own 3D models.
    var art: String { "mode_" + id }

    static func == (a: PlayMode25, b: PlayMode25) -> Bool { a.id == b.id }

    var title: String { L.lang == .ar ? ar.title : L.tr(en.title) }
    var line: String { L.lang == .ar ? ar.line : L.tr(en.line) }
    var rules: [String] { L.lang == .ar ? ar.rules : en.rules.map(L.tr) }
    var reward: String { L.lang == .ar ? ar.reward : L.tr(en.reward) }
    var difficulty: String { L.lang == .ar ? arDiff : L.tr(enDiff) }

    func locked(level: Int, tester: Bool = TesterMode.active) -> Bool { !tester && level < unlockLevel }
    var unlockText: String {
        L.lang == .ar ? "ينفتح بالمستوى \(unlockLevel)" : L.trf("Unlocks at level {0}", "\(unlockLevel)")
    }
}

enum ModeCatalog25 {
    static func arena(_ m: ArenaMode, players: String, minutes: String, en d: String, ar da: String,
                      enLine: String, arLine: String, reward: (String, String), ribbon: PlayMode25.Ribbon? = .new, unlock: Int = 0) -> PlayMode25 {
        // titles / rules come from the build-24 mode so both screens always agree
        let saved = L.lang
        L.lang = .en
        let enT = m.title, enR = m.rules
        L.lang = .ar
        let arT = m.title, arR = m.rules
        L.lang = saved
        return PlayMode25(id: m.rawValue, group: m.group, hex: m.hex, symbol: m.symbol,
                          en: (enT, enLine, enR, reward.0), ar: (arT, arLine, arR, reward.1),
                          players: players, minutes: minutes, enDiff: d, arDiff: da, launch: .arena(m), ribbon: ribbon, unlockLevel: unlock)
    }

    static let all: [PlayMode25] = {
        var a: [PlayMode25] = []
        // Training
        a.append(arena(.trainingRange, players: "1", minutes: "3", en: "Any skill", ar: "لكل المستويات",
                       enLine: "Targets near and far, beat your accuracy", arLine: "أهداف قريبة وبعيدة، كسّر دقتك",
                       reward: ("Personal best", "أحسن نتيجة")))
        a.append(arena(.aimDrills, players: "1", minutes: "1", en: "Flick · Track · Reflex", ar: "سريع · تتبّع · رد فعل",
                       enLine: "60-second drills with a personal best", arLine: "تمارين 60 ثانية وأحسن نتيجة",
                       reward: ("Personal best", "أحسن نتيجة")))
        a.append(PlayMode25(id: "practice", group: .training, hex: 0x2EE6C8, symbol: "circle.circle",
                            en: ("Ring Practice", "Hit glowing rings for 60 seconds", ["Rings appear around you", "Hit as many as you can", "60 seconds"], "XP + Sparks"),
                            ar: ("تمرين الحلقات", "اضرب الحلقات المضيئة 60 ثانية", ["الحلقات تطلع حواليك", "اضرب أكثر عدد", "60 ثانية"], "خبرة + شرارات"),
                            players: "1", minutes: "1", enDiff: "Easy", arDiff: "سهل", launch: .screen(.practice)))
        a.append(PlayMode25(id: "longRange", group: .training, hex: 0x5BE36B, symbol: "scope",
                            en: ("Long Range", "Rift targets at 50, 75 and 100 m", ["Targets far behind your walls", "Use 4x and 8x zoom", "60 seconds"], "Long-shot bonus"),
                            ar: ("المدى البعيد", "أهداف شق على 50 و75 و100 م", ["أهداف بعيدة ورا حيطانك", "استعمل تقريب 4x و8x", "60 ثانية"], "بونص الرمية البعيدة"),
                            players: "1", minutes: "1", enDiff: "50–100 m", arDiff: "50–100 م", launch: .screen(.longRange)))
        // Solo
        a.append(PlayMode25(id: "waves", group: .solo, hex: 0xFF8A3D, symbol: "water.waves",
                            en: ("Waves of Babylon", "Endless drone waves, a boss every 5", ["Drones come through the gate", "A boss every 5 waves", "Pick a perk between waves"], "XP + Sparks + caches"),
                            ar: ("أمواج بابل", "موجات درونات بلا نهاية وزعيم كل 5", ["الدرونات تطلع من البوابة", "زعيم كل 5 موجات", "اختار ميزة بين الموجات"], "خبرة + شرارات + صناديق"),
                            players: "1", minutes: "5–15", enDiff: "Gets harder", arDiff: "تصعب تدريجياً", launch: .screen(.solo)))
        a.append(PlayMode25(id: "defend", group: .solo, hex: 0x3DF5FF, symbol: "shield.lefthalf.filled",
                            en: ("Defend the Ziggurat", "Drones dive at a core on your floor", ["A core stands on your floor", "Stop the drones before they hit it", "Hold 6 waves"], "XP + Sparks"),
                            ar: ("احمِ الزقورة", "الدرونات تهجم على نواة بأرضك", ["نواة على أرض غرفتك", "اوكف الدرونات قبل توصلها", "اصمد 6 موجات"], "خبرة + شرارات"),
                            players: "1", minutes: "5", enDiff: "Normal", arDiff: "عادي", launch: .screen(.defend)))
        a.append(PlayMode25(id: "timeAttack", group: .solo, hex: 0xFF4F7B, symbol: "timer",
                            en: ("Time Attack", "Tag as many drones as you can in 90 s", ["90 seconds on the clock", "Every tag scores", "Bronze, silver, gold"], "Medals + XP"),
                            ar: ("سباق الوقت", "اطفي أكثر عدد درونات بـ 90 ثانية", ["90 ثانية بس", "كل إصابة نقاط", "برونزية، فضية، ذهبية"], "ميداليات + خبرة"),
                            players: "1", minutes: "1.5", enDiff: "Fast", arDiff: "سريع", launch: .screen(.timeAttack)))
        a.append(PlayMode25(id: "bossRush", group: .solo, hex: 0xFF3B3B, symbol: "flame.fill",
                            en: ("Gate Guardians", "5 bosses back to back, best time wins", ["Five guardians in a row", "No breaks between them", "Fastest clear is your record"], "Big XP"),
                            ar: ("حراس البوابة", "5 زعماء ورا بعض، أسرع وقت يفوز", ["خمس حراس ورا بعض", "بدون استراحة", "أسرع تصفية رقمك"], "خبرة كبيرة"),
                            players: "1", minutes: "6", enDiff: "Hard", arDiff: "صعب", launch: .screen(.bossRush), unlockLevel: 3))
        a.append(PlayMode25(id: "treasure", group: .solo, hex: 0xFFC13D, symbol: "dot.radiowaves.left.and.right",
                            en: ("Babylon Treasure", "Scan your room for 6 hidden artifacts", ["Artifacts hide behind your furniture", "Scan to reveal them", "3 minutes"], "XP + Sparks + cache"),
                            ar: ("كنوز بابل", "سكّن غرفتك ودوّر 6 آثار مخفية", ["الآثار مخفية ورا أثاثك", "السكان يكشفها", "3 دقايق"], "خبرة + شرارات + صندوق"),
                            players: "1", minutes: "3", enDiff: "Explore", arDiff: "استكشاف", launch: .screen(.treasure)))
        // Vs bots
        a.append(arena(.botsTDM, players: "1 + 2 bots", minutes: "4", en: "Easy–Legend", ar: "سهل–أسطورة",
                       enLine: "Your robot squad vs theirs, first to 20", arLine: "فريقك الروبوتي ضد فريقهم، أول 20",
                       reward: ("XP + Sparks", "خبرة + شرارات")))
        a.append(arena(.weaponLadder, players: "1", minutes: "4", en: "Easy–Legend", ar: "سهل–أسطورة",
                       enLine: "Every takedown moves you to the next weapon", arLine: "كل إسقاط ينقلك للسلاح الجاي",
                       reward: ("XP + Sparks", "خبرة + شرارات")))
        a.append(arena(.zoneControl, players: "1", minutes: "4", en: "Easy–Legend", ar: "سهل–أسطورة",
                       enLine: "Hold the glowing zone on your floor", arLine: "سيطر على الدائرة المضيئة بأرضك",
                       reward: ("XP + Sparks", "خبرة + شرارات")))
        a.append(arena(.captureCore, players: "1", minutes: "5", en: "Easy–Legend", ar: "سهل–أسطورة",
                       enLine: "Grab their core and bring it home, 3 times", arLine: "خذ نواتهم وارجعها لقاعدتك 3 مرات",
                       reward: ("XP + Sparks", "خبرة + شرارات")))
        a.append(arena(.survival, players: "1", minutes: "5+", en: "Endless", ar: "بلا نهاية",
                       enLine: "Endless robot waves, weapons on the floor", arLine: "موجات روبوتات بلا نهاية وأسلحة على الأرض",
                       reward: ("XP + Sparks", "خبرة + شرارات")))
        a.append(arena(.sniperDuel, players: "1", minutes: "3", en: "50–100 m", ar: "50–100 م",
                       enLine: "Lance robots far away — lens in first", arLine: "روبوتات رماح بعيدة — نشّن بالعدسة أول",
                       reward: ("XP + Sparks", "خبرة + شرارات"), unlock: 4))
        a.append(arena(.oneShot, players: "1", minutes: "3", en: "Hardcore", ar: "صعب جداً",
                       enLine: "One hit drops — both ways", arLine: "إصابة وحدة تُسقط — بالطرفين",
                       reward: ("XP + Sparks", "خبرة + شرارات"), unlock: 6))
        // Same room
        a.append(PlayMode25(id: "ffa", group: .room, hex: 0xFF4F7B, symbol: "person.3.fill",
                            en: ("Free-for-all", "2–4 friends in one room, last one standing", ["Everyone plays in the same room", "Light beams, no blood", "Last one standing wins"], "XP + Sparks"),
                            ar: ("الكل ضد الكل", "2–4 أصدقاء بنفس الغرفة، آخر واحد يبقى", ["كلكم بنفس الغرفة", "أشعة ضوء بدون دم", "آخر واحد يبقى يفوز"], "خبرة + شرارات"),
                            players: "2–4", minutes: "5", enDiff: "Friends", arDiff: "أصدقاء", launch: .screen(.party(.ffa))))
        a.append(PlayMode25(id: "teams", group: .room, hex: 0x7B5CFF, symbol: "shield.lefthalf.filled",
                            en: ("Teams 3v3", "Two teams in one room, team elimination", ["Up to 6 phones, two teams", "Light beams, no blood", "Wipe the other team"], "XP + Sparks"),
                            ar: ("فرق 3 ضد 3", "فريقين بنفس الغرفة، تصفية فرق", ["لحد 6 تلفونات، فريقين", "أشعة ضوء بدون دم", "صفّي الفريق الثاني"], "خبرة + شرارات"),
                            players: "2–6", minutes: "5", enDiff: "Friends", arDiff: "أصدقاء", launch: .screen(.party(.teams))))
        // Online
        a.append(PlayMode25(id: "online", group: .online, hex: 0x1FB2E6, symbol: "globe.asia.australia.fill",
                            en: ("Online Arena", "2–6 real players via Game Center, same waves", ["Everyone plays the same waves", "Highest score wins", "Invite friends or match up"], "XP + Sparks"),
                            ar: ("ساحة أونلاين", "2–6 لاعبين حقيقيين بـ Game Center، نفس الموجات", ["الكل يلعب نفس الموجات", "أعلى نقاط يفوز", "ادعي أصدقاء أو العب ويا ناس"], "خبرة + شرارات"),
                            players: "2–6", minutes: "5", enDiff: "Online", arDiff: "أونلاين", launch: .online))
        return a
    }()

    static func modes(in g: ArenaGroup) -> [PlayMode25] { all.filter { $0.group == g } }
    static func mode(id: String) -> PlayMode25? { all.first { $0.id == id } }
    /// Default selection: Waves.
    static let defaultID = "waves"
}

/// Footer text on the mode screens. Build 24 said "Everything is free. No ads, no purchases." — not true while
/// optional Pro looks are sold, so it now says only what is true.
enum StoreClaim25 {
    static var footer: String {
        L.t("rewards.free")
    }
}

// MARK: - Armory tracer swatches (no near-identical colours)

enum TracerSwatches {
    /// Two colours closer than this (RGB distance, 0...441) look the same as small dots.
    static let minDistance: Double = 60

    static func distance(_ a: UInt32, _ b: UInt32) -> Double {
        func c(_ h: UInt32, _ s: UInt32) -> Double { Double((h >> s) & 0xFF) }
        let dr = c(a, 16) - c(b, 16), dg = c(a, 8) - c(b, 8), db = c(a, 0) - c(b, 0)
        // weighted (green matters most to the eye)
        return (dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11).squareRoot() * 1.7
    }

    /// Distinct swatches in their original order. Pro (bought) tracers win over a near-identical earned colour,
    /// and the colour in use (`keep`) is always shown.
    static func distinct(_ colors: [BeamColor], keep: String) -> [BeamColor] {
        // first pass: decide which ones survive, preferring kept > pro > earlier
        let ranked = colors.enumerated().sorted { a, b in
            func rank(_ c: BeamColor) -> Int { c.id == keep ? 0 : (c.isPro ? 1 : 2) }
            let ra = rank(a.element), rb = rank(b.element)
            return ra != rb ? ra < rb : a.offset < b.offset
        }
        var kept: [(Int, BeamColor)] = []
        var seen = Set<String>()
        for (i, c) in ranked {
            guard !seen.contains(c.id) else { continue }
            if kept.contains(where: { distance($0.1.hex, c.hex) < minDistance }) { continue }
            kept.append((i, c))
            seen.insert(c.id)
        }
        return kept.sorted { $0.0 < $1.0 }.map { $0.1 }
    }
}

// MARK: - Aiming: what is in the reticle is what gets hit

enum AimRay25 {
    /// Spread cone used for the hit test. While aiming (any zoom: 1x red dot, 2x/4x/8x scope) the shot goes exactly
    /// down the screen-centre ray (cone 0); from the hip the weapon's normal spread applies.
    static func cone(base: Float, aiming: Bool) -> Float { aiming ? 0 : base }

    /// The hit ray: always from the camera (screen centre) along the camera's forward axis, at every zoom level.
    /// The tracer is drawn from the muzzle, but the hit test never starts there. Zoom only magnifies the picture.
    static func ray(cameraPos: SIMD3<Float>, cameraFwd: SIMD3<Float>, zoom: Double) -> (origin: SIMD3<Float>, dir: SIMD3<Float>) {
        _ = zoom
        let f = simd_length(cameraFwd) > 0.0001 ? simd_normalize(cameraFwd) : SIMD3<Float>(0, 0, -1)
        return (cameraPos, f)
    }

    /// Steady aim smoothing never applies while aiming (the reticle must match the hit ray exactly).
    static func useSteady(settingOn: Bool, aiming: Bool) -> Bool { settingOn && !aiming }
}

// MARK: - Tracking hint (small, at the top, before the match only)

enum TrackingHint25 {
    /// Mid-match only the hints that change what happens (camera stopped, finding your spot) are shown; "point at a
    /// lit spot" and "move slowly" show before the fight starts, never over the fight.
    static func visible(_ h: TrackingHint, fighting: Bool) -> Bool {
        switch h {
        case .ok: return false
        case .cameraPaused, .relocalizing: return true
        default: return !fighting
        }
    }
}

// MARK: - Robot modes: sizes and distances (audit C5)

enum Arena25 {
    /// Robot height on screen: 0.58 m (build 24: 0.8 m looked huge and close).
    static let robotSize: Float = 0.58
    /// Zone / enemy core distance from where you start (was 2.4 / 3.2 m).
    static let objectiveDistance: Float = 5.0

    static func flat(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { simd_length(SIMD2<Float>(a.x - b.x, a.z - b.z)) }

    /// Radius robots circle an objective at: small enough that the circle never comes inside the 3.5 m hold distance
    /// from you (so they are never pushed out frame by frame = no jitter), at least 0.3 m.
    static func orbitRadius(objective: SIMD3<Float>, player: SIMD3<Float>, unit: Float) -> Float {
        let dist = flat(objective, player)
        let maxR = max(0.3, min(1.6, dist - Spawn25.holdMin - 0.1))
        let u = max(0, min(1, unit))
        return 0.3 + (maxR - 0.3) * u
    }
    /// Zone: where a robot walks next (in and out of the ring), same limit.
    static func zoneTarget(objective: SIMD3<Float>, player: SIMD3<Float>, unit: Float) -> Float {
        orbitRadius(objective: objective, player: player, unit: unit)
    }

    /// Allies: (right, forward) offset from you — ≥ 2.5 m away, ~55° to each side.
    static func allyOffset(side: Float) -> SIMD2<Float> { SIMD2<Float>(side * 2.1, 1.45) }

    /// Floor weapon pads: 2.6-3.2 m away (never under 2.5 m), in front of a near wall when one is measured.
    static func padDistance(roomFree: Float?, unit: Float) -> Float {
        let u = max(0, min(1, unit))
        let wanted: Float = 2.6 + 0.6 * u
        guard let f = roomFree, f.isFinite else { return wanted }
        return max(2.5, min(wanted, f - Spawn25.wallMargin))
    }

    /// Pick up button: only while aiming right at a pickup (≤ 0.35 m off the centre ray, in front, ≤ 6 m) or standing
    /// next to it (≤ 1.2 m).
    static func offersPickup(along: Float, off: Float, flat: Float) -> Bool {
        (along > 0 && along <= 6 && off <= 0.35) || flat <= 1.2
    }
    /// Lower = better candidate when two qualify.
    static func pickupScore(off: Float, flat: Float) -> Float { off + flat * 0.05 }

    /// Smooth hold: a robot that comes inside the hold distance slides back out over a few frames instead of being
    /// snapped each frame (the snap was the jitter). Returns the blend factor for this frame.
    static func holdBlend(dt: Float) -> Float { min(1, max(0, dt * 8)) }
}

// MARK: - Camera clarity (audit C4): full render resolution, 60 fps where the phone can

enum Camera25 {
    /// Render resolution factor in AR: always native. The camera picture is drawn into the same drawable as the 3D,
    /// so a lower contentScaleFactor (build 16: 0.8-0.9 when warm / battery saver) made the camera itself soft.
    /// Heat is handled by fewer particles / lights / effects instead.
    static let renderScale: Double = 1.0

    /// Frame rate the camera and renderer run at. Auto (default): 60 fps on A15 and newer while the phone is cool
    /// (thermal nominal) and Battery saver is off, otherwise 30. Manual: the Settings choice, still 30 when hot.
    static func frameRate(setting: Int, auto: Bool, capable: Bool, thermalNominal: Bool, saver: Bool) -> Int {
        if saver { return 30 }
        if auto { return capable && thermalNominal ? 60 : 30 }
        return setting == 60 ? 60 : 30
    }
}

enum DeviceClass25 {
    /// "iPhone14,2" → ("iPhone", 14, 2). Simulator / unknown → nil.
    static func parse(_ id: String) -> (family: String, major: Int, minor: Int)? {
        let fam = id.prefix { $0.isLetter }
        let rest = id.dropFirst(fam.count).split(separator: ",")
        guard rest.count == 2, let a = Int(rest[0]), let b = Int(rest[1]), !fam.isEmpty else { return nil }
        return (String(fam), a, b)
    }
    /// A15 Bionic or newer (iPhone 13 / SE 3rd gen and later; iPad mini 6, M1+ iPads, A16 iPad and later).
    static func isA15OrNewer(_ id: String) -> Bool {
        guard let p = parse(id) else { return false }
        switch p.family {
        case "iPhone": return p.major >= 14
        case "iPad":
            if p.major >= 14 { return true }
            if p.major == 13 { return ![1, 2, 18, 19].contains(p.minor) }   // A14 iPad Air 4 and iPad 10th gen
            return false
        default: return false
        }
    }
    static var current: String {
        var u = utsname()
        uname(&u)
        let m = Mirror(reflecting: u.machine)
        let s = m.children.compactMap { c -> String? in
            guard let v = c.value as? Int8, v != 0 else { return nil }
            return String(UnicodeScalar(UInt8(bitPattern: v)))
        }.joined()
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? s
    }
    static let capable60: Bool = isA15OrNewer(current)
}

// MARK: - Default language (audit I8)

enum LangDefault25 {
    /// First launch: the device's preferred language when the game has it (build 27: all 16), English otherwise.
    static func from(preferred: [String]) -> Lang { Lang.match(preferred) }
}

// MARK: - Top level shows MAX (audit M7)

enum XPText25 {
    static func line(level: Int, into: Int, needed: Int) -> String {
        level >= Progression.maxLevel ? "MAX" : "\(into) / \(needed) XP"
    }
    static func frac(level: Int, into: Int, needed: Int) -> Double {
        level >= Progression.maxLevel ? 1 : Double(into) / Double(max(1, needed))
    }
}

// MARK: - Restore Purchases messages (audit I2)

enum RestoreOutcome25 {
    enum Sync: Equatable { case ok, cancelled, failed }
    /// Spark packs are consumables: they are added the moment they are bought and never appear in a restore, so
    /// "nothing found" says so instead of implying the purchase was lost.
    static func message(sync: Sync, restored n: Int, ar: Bool) -> String {
        switch (sync, n) {
        case (_, let k) where k > 0:
            return ar ? "رجّعنا \(k) من مشترياتك. حزم الشرارات تنضاف وقت الشراء وما تحتاج استرجاع." :
                        L.trf("Restored {0} item{1}. Spark packs are added when bought and don't need restoring.", "\(k)", "\(k == 1 ? "" : "s")")
        case (.cancelled, _):
            return ar ? "انلغى الاسترجاع." : L.tr("Restore cancelled.")
        case (.failed, _):
            return ar ? "ما قدرنا نتصل بمتجر Apple. تأكد من الإنترنت وجرّب مرة ثانية." :
                        L.tr("Couldn't reach the App Store. Check your connection and try again.")
        default:
            return ar ? "ما لگينا أطقم Pro سابقة على هذا الحساب. حزم الشرارات تنضاف وقت الشراء وما تحتاج استرجاع." :
                        L.tr("No Pro packs found for this Apple ID. Spark packs are added when bought and don't need restoring.")
        }
    }
}

// MARK: - Person detection orientation (audit I4)

enum PersonOrient25 {
    /// The rear camera's raw picture is landscape-right. In landscape-left it is upside down for Vision, whose person
    /// detector is not rotation-invariant: pass orientation .down (180°) there.
    static func rotated180(landscapeLeft: Bool) -> Bool { landscapeLeft }
    /// A Vision box (normalised, origin bottom-left) found in the rotated picture, back in the raw picture.
    static func toRaw(_ b: CGRect, rotated: Bool) -> CGRect {
        guard rotated else { return b }
        return CGRect(x: 1 - b.maxX, y: 1 - b.maxY, width: b.width, height: b.height)
    }
}

// MARK: - Reset my progress to zero (owner 2026-12-27)

enum ProgressReset25 {
    /// A first-day profile that keeps only who you are and how you set the game up: name, player id and settings
    /// (language, controls, audio, the safety / terms answer). Level, XP, Sparks, unlocks, stats, career and season
    /// go back to zero. Pro packs bought with real money live with the Apple ID and come back from the store.
    static func fresh(from old: Profile) -> Profile {
        var p = Profile()
        p.playerID = old.playerID
        p.name = old.name
        p.settings = old.settings
        return p
    }
    /// Taps on the version label that open the hidden tester card (only in TESTFLIGHT_TOOLS builds).
    static let testerTaps = 7
}

enum AppVersion25 {
    static var text: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return b.isEmpty ? v : "\(v) (\(b))"
    }
}

// MARK: - Online start handshake (audit I3)

enum OnlineHandshake25 {
    static func allAcked(players: [String], acked: Set<String>) -> Bool { !players.isEmpty && Set(players).isSubset(of: acked) }
    static func timedOut(started: Double, now: Double, limit: Double) -> Bool { now - started >= limit }
}

// MARK: - Fair play (audit I5)

enum FairPlay25 {
    /// Base weapon stats: no Spark damage upgrades and no attachments on either weapon.
    static func isBase(tunes: [Int], attachments: Int) -> Bool { tunes.allSatisfy { $0 == 0 } && attachments == 0 }
}

// MARK: - Weapon texture budget (audit I6)

enum WeaponTextureBudget25 {
    static let lowResPixels = 512
    /// Weapon keys ("ak", "sniper") of the models that are loaded but not held.
    static func lowRes(all models: [String], equipped: [String]) -> Set<String> {
        func key(_ m: String) -> String { m.hasPrefix("w_") ? String(m.dropFirst(2)) : m }
        let held = Set(equipped.map(key))
        return Set(models.map(key)).subtracting(held)
    }
    /// A weapon map file name ("wt_ak_albedo") that belongs to a low-res weapon.
    static func isLowRes(_ name: String, lowRes: Set<String>) -> Bool {
        guard name.hasPrefix("wt_") else { return false }
        return lowRes.contains { name.hasPrefix("wt_\($0)_") }
    }
}

enum ArenaGear25 {
    /// Hit flash sits this far below the aim point (chest / vest area, never the face).
    static let vestDrop: Float = 0.12
}

// MARK: - Store: money buys Spark packs only (owner 2026-12-27 03:02)

enum SparkStore25 {
    /// Spark packs (the only things sold for money): 500 ≈ $0.99, 1,200 ≈ $1.99, 3,000 ≈ $4.99.
    /// Old Pro prices map to the Sparks of the pack nearest that price, rounded to a clean number:
    /// set $5.99 → 3,500 · effect $2.99 → 1,800 · charm / medal $1.99 → 1,200 · Midnight $1.99 → 1,200,
    /// Inferno $2.99 → 1,800, Founder ($4.99, no Sparks any more) → 3,000. Nothing random is sold.
    static func price(product id: String) -> Int {
        if let p = ProCatalog.pack(product: id) {
            switch p.kind {
            case .set: return 3_500
            case .fx: return 1_800
            case .charm: return 1_200
            }
        }
        switch id {
        case PurchaseIDs.midnight: return 1_200
        case PurchaseIDs.inferno: return 1_800
        case PurchaseIDs.founder: return 3_000
        default: return 1_500
        }
    }
    /// Product ids that may be offered for money from build 25 on.
    static let forSale: [String] = [PurchaseIDs.sparks500, PurchaseIDs.sparks1200, PurchaseIDs.sparks3000] + SparkPacks28.newPacks
    static func sellable(_ id: String) -> Bool { forSale.contains(id) }
}
