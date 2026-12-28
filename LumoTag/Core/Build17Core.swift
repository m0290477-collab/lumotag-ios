import CoreGraphics
import QuartzCore
import Foundation
import SwiftUI

// Build 17 (owner, iPhone 17 Pro Max, landscape): "menus and Settings feel big, disorganised and missing things".
// Same Babylon AR game and build-8 look; this file holds the pure rules behind the re-laid-out menus and the new
// Settings options, so they can be unit-tested.

// MARK: - Aim help level (Settings › Controls)

/// How generous the hit test is around a target. Standard = the game exactly as before (×1). Same-room party
/// and the online race always use Standard, so nobody gets an edge.
enum AimAssistLevel: String, Codable, CaseIterable, Identifiable {
    case low, standard, high
    var id: String { rawValue }
    var multiplier: Float {
        switch self {
        case .low: return 0.85
        case .standard: return 1
        case .high: return 1.15
        }
    }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .low: return ar ? "قليل" : L.tr("Low")
        case .standard: return ar ? "عادي" : L.tr("Standard")
        case .high: return ar ? "عالي" : L.tr("High")
        }
    }
    /// The multiplier a match actually uses: competitive play (online race) ignores the setting.
    static func effective(_ level: AimAssistLevel, competitive: Bool) -> Float { competitive ? 1 : level.multiplier }
}

// MARK: - Reduce motion (Settings › Accessibility)

enum MotionRule {
    /// Reduce motion is on when the player turns it on, or when iOS "Reduce Motion" is on.
    static func reduced(setting: Bool, system: Bool) -> Bool { setting || system }
    /// Screen shake amount (points) for the match HUD: none when motion is reduced.
    static func shake(_ amount: CGFloat, reduced: Bool) -> CGFloat { reduced ? 0 : amount }
    /// Gun kick from nearby explosions: a third when motion is reduced (recoil itself stays, it is feedback).
    static func weaponShake(_ k: Float, reduced: Bool) -> Float { reduced ? k * 0.3 : k }
    static var current: Bool { reduced(setting: GameConfig.settings.reduceMotion, system: UIAccessibilityReduceMotion.isOn) }
}

/// Small wrapper so the pure rule does not import UIKit in tests.
enum UIAccessibilityReduceMotion {
    static var isOn: Bool {
        #if canImport(UIKit)
        return UIAccessibility.isReduceMotionEnabled
        #else
        return false
        #endif
    }
}

// MARK: - Sound captions (Settings › Accessibility)

/// Text captions for the sounds that carry information (you were hit, a boss is coming, incoming fire...), for
/// players with the sound off or who are hard of hearing. Off by default.
enum CaptionRule {
    /// The caption for a sound, or nil when the sound is only flavour.
    static func text(for s: SFX.Sound, ar: Bool) -> String? {
        switch s {
        case .hurt, .tagged, .taggedHit: return ar ? "[انضربت]" : L.tr("[You're hit]")
        case .boss: return ar ? "[الزعيم جاي]" : L.tr("[Boss incoming]")
        case .wave: return ar ? "[موجة جديدة]" : L.tr("[New wave]")
        case .droneShot: return ar ? "[طلقة جاية عليك]" : L.tr("[Incoming fire]")
        case .heartbeat: return ar ? "[الدرع واطي]" : L.tr("[Shield low]")
        case .portal: return ar ? "[البوابة انفتحت]" : L.tr("[Gate opens]")
        case .empty: return ar ? "[فاضي - ريلود]" : L.tr("[Empty - reload]")
        case .overheat: return ar ? "[السلاح حار]" : L.tr("[Overheated]")
        case .explosion, .explosionBig: return ar ? "[انفجار]" : L.tr("[Explosion]")
        case .powerup: return ar ? "[قوة إضافية]" : L.tr("[Power-up]")
        case .go: return ar ? "[انطلق]" : L.tr("[Go]")
        default: return nil
        }
    }
    /// The same caption again within this many seconds is skipped (drone fire can be constant).
    static let repeatGap: Double = 1.2
    static let showFor: Double = 1.6
}

/// Holds the caption currently on screen (main thread). SFX calls `note` from anywhere.
final class Captions: ObservableObject {
    static let shared = Captions()
    struct Line: Equatable, Identifiable { let id: Int; let text: String }
    @Published private(set) var line: Line?
    /// Mirrors Settings.captions (set by GameConfig.apply) so the audio path never touches the profile.
    static var enabled = false
    private var last: [String: CFTimeInterval] = [:]
    private var n = 0

    static func note(_ s: SFX.Sound) {
        guard enabled, let t = CaptionRule.text(for: s, ar: L.lang == .ar) else { return }
        DispatchQueue.main.async { shared.show(t) }
    }

    private func show(_ t: String) {
        let now = CACurrentMediaTime()
        if let p = last[t], now - p < CaptionRule.repeatGap { return }
        last[t] = now
        n += 1
        let id = n
        line = Line(id: id, text: t)
        DispatchQueue.main.asyncAfter(deadline: .now() + CaptionRule.showFor) { [weak self] in
            if self?.line?.id == id { self?.line = nil }
        }
    }
}

// MARK: - Settings reset (keeps language, safety answer and saves)

enum SettingsReset {
    /// Back to the default options, keeping the language and the safety answer (progress and purchases are not
    /// settings and are never touched).
    static func defaults(keeping old: Settings) -> Settings {
        var s = Settings()
        s.lang = old.lang
        s.safetyAccepted = old.safetyAccepted
        s.birthYear = old.birthYear          // build 26: the age answer is not a setting
        s.birthMonth = old.birthMonth
        s.langChosen = old.langChosen
        s.dailyReminder = old.dailyReminder  // a scheduled reminder keeps matching its switch
        return s
    }
}

// MARK: - Menu metrics (landscape, one size for every menu)

/// Build 17 menu type scale and spacing. Smaller than builds 8-16 (the owner found the menus too big) and the
/// same on every screen.
enum MenuMetrics {
    static let title: CGFloat = 17      // screen titles ("CHOOSE MODE")
    static let heading: CGFloat = 14    // card / weapon names
    static let body: CGFloat = 12
    static let caption: CGFloat = 10.5
    static let tab: CGFloat = 12
    static let topBar: CGFloat = 40
    static let pad: CGFloat = 12
    static let gap: CGFloat = 10
    static let radius: CGFloat = 12
    static let sideRail: CGFloat = 150

    /// Horizontal padding inside the safe area: tight on wide phones (the system safe area already keeps clear of
    /// the Dynamic Island), a little more on narrow ones.
    static func edge(width: CGFloat) -> CGFloat { width >= 800 ? 6 : 12 }

    /// Columns for a card grid of `count` items in `width` points (cards at least `minCard` wide, at most 4).
    static func columns(count: Int, width: CGFloat, minCard: CGFloat = 128) -> Int {
        guard count > 0, width > 0 else { return 1 }
        return max(1, min(4, min(count, Int(width / minCard))))
    }
}

// MARK: - Settings tabs (side rail)

enum SettingsTab: String, CaseIterable, Identifiable {
    case graphics, controls, audio, gameplay, language, account, accessibility, help
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .graphics: return "sparkles.tv"
        case .controls: return "gamecontroller"
        case .audio: return "speaker.wave.2"
        case .gameplay: return "scope"
        case .language: return "globe"
        case .account: return "person.crop.circle"
        case .accessibility: return "accessibility"
        case .help: return "lock.shield"
        }
    }
    var title: String {
        let ar = L.lang == .ar
        switch self {
        case .graphics: return ar ? "الرسوميات" : L.tr("Graphics")
        case .controls: return ar ? "التحكم" : L.tr("Controls")
        case .audio: return ar ? "الصوت" : L.tr("Audio")
        case .gameplay: return ar ? "اللعب والواجهة" : L.tr("Gameplay & HUD")
        case .language: return ar ? "اللغة" : L.tr("Language")
        case .account: return ar ? "الحساب و Game Center" : L.tr("Account & Game Center")
        case .accessibility: return ar ? "سهولة الاستخدام" : L.tr("Accessibility")
        case .help: return ar ? "الخصوصية والمساعدة" : L.tr("Privacy & Help")
        }
    }
}

// MARK: - Store › Finishes

enum FinishState: Equatable {
    case equipped, owned, buy(Int), locked(Int), shop
    static func of(_ sk: WeaponSkin, owned: Bool, equipped: Bool, level: Int) -> FinishState {
        if owned { return equipped ? .equipped : .owned }
        if sk.isPremium { return .shop }
        if level < sk.unlockLevel { return .locked(sk.unlockLevel) }
        return .buy(sk.price)
    }
}

extension WeaponSkin {
    /// Short line about the look, shown under the 3D preview.
    var look: String {
        let ar = L.lang == .ar
        switch pattern {
        case .solid: return ar ? "ألوان المصنع الأصلية" : L.tr("Original factory colours")
        case .glazedBrick: return ar ? "طابوق أزرق مزجّج مثل بوابة عشتار، بحواف ذهبية" : L.tr("Blue glazed brick like the Ishtar Gate, gold joints")
        case .mosaic: return ar ? "فسيفساء أور: مربعات صدف وأحمر وأزرق" : L.tr("Ur mosaic: shell, red and lapis tiles")
        case .spiral: return ar ? "حلزون سامراء محفور على فخار" : L.tr("Samarra spiral cut into fired clay")
        case .anodised: return ar ? "معدن مؤكسد أزرق لمّاع" : L.tr("Bright blue anodised metal")
        case .scales: return ar ? "حراشف تنين بابل بخطوط ذهبية" : L.tr("Babylon dragon scales with gold lines")
        case .goldInlay: return ar ? "أسود لامع بتطعيم ذهبي" : L.tr("Gloss black with gold inlay")
        case .cuneiform: return ar ? "طين سومري بكتابة مسمارية" : L.tr("Sumerian clay with cuneiform marks")
        case .gradient: return ar ? "تدرّج مي دجلة من الفيروزي للأزرق الغامق" : L.tr("Tigris water fade, turquoise to deep blue")
        case .reedCamo: return ar ? "تمويه قصب الأهوار" : L.tr("Marsh reed camouflage")
        case .palmCamo: return ar ? "تمويه سعف النخيل" : L.tr("Palm frond camouflage")
        case .neonFlow: return ar ? "خطوط فيروزية تضوي على أسود" : L.tr("Glowing turquoise lines on black")
        case .carbon: return ar ? "ألياف كاربون غامقة" : L.tr("Dark carbon weave")
        case .damascus: return ar ? "ذهب بتموّج دمشقي" : L.tr("Gold with a Damascus ripple")
        case .proComet: return ar ? "خطوط ضوء تركض على السلاح مثل المذنّب" : L.tr("Light streaks racing along the gear like comets")
        case .proCryo: return ar ? "شقوق جليد تتنفس ضوء أزرق" : L.tr("Frost cracks breathing blue light")
        case .proHive: return ar ? "خلايا عسل تضوي بموجة ذهبية" : L.tr("Honeycomb cells lighting up in a golden wave")
        case .proLance: return ar ? "خطوط طاقة ونبضات تركض للباعث" : L.tr("Energy lines with pulses running to the emitter")
        case .proNova: return ar ? "حلقات نوفا تنفجر من النص" : L.tr("Nova rings bursting from the centre")
        case .proPrism: return ar ? "ألوان قوس قزح تتحرك على معدن لمّاع" : L.tr("Rainbow colours drifting over polished metal")
        case .proBreaker: return ar ? "شقوق حمم تضوي وتجري" : L.tr("Glowing, flowing lava cracks")
        case .proSingularity: return ar ? "دوّامة بنفسجية بطيئة" : L.tr("A slow violet swirl")
        case .proWeaver: return ar ? "خيوط عاصفة منسوجة تتحرك" : L.tr("Woven storm threads sliding past each other")
        case .proNeedle: return ar ? "خطوط دقيقة وشعاع يمسح السلاح" : L.tr("Pinstripes and a scanning light band")
        case .zigzag: return ar ? "أشرطة زكزاك آشورية" : L.tr("Assyrian zigzag bands")
        case .tigerStripe: return ar ? "خطوط نمر حمرين" : L.tr("Hamrin tiger stripes")
        case .honeycomb: return ar ? "خلية عسل ذهبية ثابتة" : L.tr("Still golden honeycomb")
        }
    }
}
