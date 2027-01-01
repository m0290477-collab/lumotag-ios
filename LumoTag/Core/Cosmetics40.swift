import Foundation
import SwiftUI

/// Build 40 catalogue growth (owner 17:20 PST: profile and store feel incomplete): ~40 avatars, ~30 frames,
/// 30 banners, ~30 name cards, ~50 titles, name colours, laser trails, crosshairs, HUD themes, victory poses and calm
/// music packs. Every item draws itself (Pattern40 / CosmeticVisual); nothing here is sold for real money.
enum Cosmetics40 {
    typealias Row = (String, String, Rarity, UInt32, UInt32, String)

    /// Extra rows for existing categories: ids continue after the build 37-39 rows.
    static func extra(_ cat: Cosmetic.Cat, from start: Int, _ rows: [Row], source: Cosmetic.Source = .store) -> [Cosmetic] {
        rows.enumerated().map { i, r in
            Cosmetic(id: "\(cat.rawValue).\(start + i)", cat: cat, nameEN: r.0, nameAR: r.1, rarity: r.2,
                     c1: r.3, c2: r.4, symbol: r.5, source: r.2 == .mythic ? .crate : source)
        }
    }

    static let moreAvatarRows: [Row] = [
        ("Lion", "أسد", .rare, 0xFFC94A, 0x2A1E08, "pawprint.fill"), ("Drone", "درون", .common, 0x45E6D6, 0x061A1A, "airplane"),
        ("Rocket", "صاروخ", .rare, 0xFF5A3C, 0x2A0A08, "paperplane.fill"), ("Comet", "مذنب", .rare, 0x9FE8FF, 0x0A1E2A, "sparkle"),
        ("Moon", "قمر", .common, 0xDDE6F0, 0x1A2030, "moon.fill"), ("Planet", "كوكب", .rare, 0xE2553A, 0x2A0E08, "globe.americas.fill"),
        ("Diamond", "ماسة", .epic, 0x8FB8FF, 0x0A1430, "diamond.fill"), ("Cube", "مكعب", .common, 0x9AA8B2, 0x14181C, "cube.fill"),
        ("Chip", "رقاقة", .rare, 0x5BFF6A, 0x0A2A0E, "cpu.fill"), ("Radar", "رادار", .rare, 0x2FE0C8, 0x082A26, "dot.radiowaves.left.and.right"),
        ("Fox", "ثعلب", .epic, 0xFF8F4A, 0x2A1408, "hare.fill"), ("Owl", "بومة", .epic, 0xC9A36A, 0x1A1408, "bird.fill"),
        ("Fish", "سمكة", .common, 0x3F9EFF, 0x081A2A, "fish.fill"), ("Cat", "قطة", .rare, 0xF2C98A, 0x2A2010, "cat.fill"),
        ("Dragon", "تنين", .legendary, 0xFF4F7A, 0x2A0812, "flame.circle.fill"), ("Ziggurat", "زقورة", .legendary, 0xFFB43C, 0x2A1A08, "building.columns.fill"),
    ]
    static let moreFrameRows: [Row] = [
        ("Hex Core", "نواة سداسية", .rare, 0x45E6D6, 0x06302C, "hexagon"), ("Thorns", "أشواك", .epic, 0x5BFF6A, 0x0A2A0E, "leaf"),
        ("Gear", "ترس", .common, 0x9AA8B2, 0x2A3036, "gearshape"), ("Orbit", "مدار", .rare, 0x7A8CFF, 0x0A0E2A, "circle.dotted"),
        ("Plasma", "بلازما", .epic, 0x3F9EFF, 0xB77CFF, "bolt"), ("Sun Disk", "قرص الشمس", .legendary, 0xFFC94A, 0xFF6A2B, "sun.max"),
        ("Ice Shard", "شظية جليد", .rare, 0x9FF4FF, 0x3A7A8A, "snowflake"), ("Venom", "سم", .rare, 0x9BFF2E, 0x1A2A08, "drop"),
        ("Crimson Ring", "حلقة قرمزية", .common, 0xFF2E3B, 0x3A0A0E, "circle"), ("Star Crown", "تاج النجوم", .epic, 0xFFE14A, 0x3A2A08, "star"),
        ("Cuneiform Gold", "مسماري ذهبي", .legendary, 0xE8B04A, 0x5A3E10, "text.alignleft"), ("Nebula", "سديم", .epic, 0xFF6FCF, 0x5A3CFF, "cloud"),
        ("Circuit Pro", "دائرة برو", .rare, 0x2FE0C8, 0x0A2A2A, "cpu"), ("Obsidian", "سبج", .common, 0x3A3F44, 0x0A0C0E, "circle.fill"),
    ]
    static let moreCardRows: [Row] = [
        ("Lapis Tiles", "بلاط لازوردي", .rare, 0x123A8C, 0x3F6AD8, "square.grid.3x3.fill"), ("Reed Marsh", "هور القصب", .common, 0x2A3A1A, 0x8AAA4A, "leaf.fill"),
        ("Laser Grid", "شبكة ليزر", .epic, 0x12062A, 0x45E6D6, "grid"), ("Solar Wind", "رياح شمسية", .rare, 0x5A2A08, 0xFFB43C, "wind"),
        ("Deep Ocean", "المحيط العميق", .common, 0x041A2A, 0x2F7BFF, "water.waves"), ("Royal Lion", "الأسد الملكي", .legendary, 0x3A0A6A, 0xFFC94A, "pawprint.fill"),
        ("Night Market", "سوق الليل", .epic, 0x2A0A2A, 0xFF8F4A, "moon.stars.fill"), ("Platinum", "بلاتيني", .legendary, 0x5A646A, 0xF4F8FA, "seal.fill"),
    ]
    static let moreTitleRows: [Row] = [
        ("Laser Poet", "شاعر الليزر", .common, 0x45E6D6, 0, "quote.bubble.fill"), ("Night Owl", "بومة الليل", .common, 0x7A8CFF, 0, "moon.fill"),
        ("Cold Aim", "تصويب بارد", .rare, 0x9FF4FF, 0, "snowflake"), ("Hot Barrel", "سبطانة حارة", .rare, 0xFF6A2B, 0, "flame.fill"),
        ("Drone Whisperer", "همّاس الدرونات", .epic, 0x5BFF6A, 0, "airplane"), ("The Calm", "الهادئ", .common, 0x9AA8B2, 0, "leaf.fill"),
        ("Storm Chaser", "مطارد العواصف", .rare, 0x3F9EFF, 0, "cloud.bolt.fill"), ("Star Walker", "ماشي النجوم", .epic, 0xFFF4DD, 0, "star.fill"),
        ("Gold Finger", "إصبع الذهب", .epic, 0xFFC94A, 0, "hand.point.up.fill"), ("Babylon Guard", "حارس بابل", .rare, 0x2456C8, 0, "shield.lefthalf.filled"),
        ("Tigris Wolf", "ذيب دجلة", .rare, 0x2FE0C8, 0, "pawprint.fill"), ("Moonlight", "ضوء القمر", .common, 0xDDE6F0, 0, "moon.stars.fill"),
        ("Neon Knight", "فارس النيون", .epic, 0xFF4FD8, 0, "shield.fill"), ("Quiet Storm", "العاصفة الصامتة", .legendary, 0xB77CFF, 0, "wind"),
        ("First Strike", "الضربة الأولى", .common, 0xFF4D3D, 0, "bolt.fill"), ("Guardian", "الحامي", .rare, 0x4FD36A, 0, "checkmark.shield.fill"),
        ("Phantom", "الشبح", .epic, 0x9AA8B2, 0, "eye.slash.fill"), ("Sunrise", "الشروق", .common, 0xFF8F4A, 0, "sunrise.fill"),
        ("Orbit Ace", "بطل المدار", .legendary, 0x8FB8FF, 0, "circle.dotted"), ("Apex", "القمة", .legendary, 0xFFE14A, 0, "triangle.fill"),
    ]
    /// Rows added to existing categories (ids continue: avatar.24+, frame.10+, card.22+, title.30+). Titles are earned
    /// (Cosmetics.earnedTitles), never sold.
    /// Hit / kill effects (owner: lightning, ice, burst).
    static let moreHitRows: [Row] = [
        ("Ice Burst", "انفجار جليد", .rare, 0x9FF4FF, 0xFFFFFF, "snowflake"), ("Thunder Crack", "صاعقة", .epic, 0x8FA8FF, 0xFFF4DD, "cloud.bolt.fill"),
        ("Ember Pop", "فرقعة جمر", .common, 0xFF6A2B, 0xFFE14A, "flame.fill"),
    ]
    static let moreKillRows: [Row] = [
        ("Frost Nova", "نوفا الصقيع", .epic, 0x9FF4FF, 0x3F9EFF, "snowflake.circle.fill"), ("Storm Burst", "انفجار العاصفة", .legendary, 0x8FA8FF, 0xFFFFFF, "bolt.circle.fill"),
        ("Petal Burst", "انفجار بتلات", .rare, 0xFF5FA8, 0xFFE0F0, "camera.macro"),
    ]
    static let more: [Cosmetic] = extra(.avatar, from: 24, moreAvatarRows) + extra(.frame, from: 10, moreFrameRows)
        + extra(.card, from: 22, moreCardRows) + extra(.title, from: 30, moreTitleRows, source: .level)
        + extra(.hit, from: 12, moreHitRows) + extra(.kill, from: 10, moreKillRows)

    static let banners = Cosmetics.make(.banner, [
        // build 41 (owner IMG_0366: the default banner looked empty): everyone starts with the Babylon Dawn skyline
        ("Babylon Dawn", "فجر بابل", .common, 0x143A52, 0xFFB43C, "building.columns.fill"),
        ("Ishtar Chevron", "شيفرون عشتار", .rare, 0x123A8C, 0xFFC94A, "building.columns.fill"),
        ("Desert Dunes", "كثبان", .common, 0x6A4A28, 0xF2C98A, "sun.haze.fill"),
        ("Laser Rain", "مطر ليزر", .rare, 0x0A0E2A, 0x45E6D6, "cloud.rain.fill"),
        ("Crimson Strike", "الضربة القرمزية", .rare, 0x3A0A10, 0xFF2E3B, "bolt.fill"),
        ("Hanging Gardens", "الجنائن المعلقة", .epic, 0x0E3A22, 0x8CFF9A, "leaf.fill"),
        ("Nebula Drift", "انجراف السديم", .epic, 0x14082A, 0xFF6FCF, "sparkles"),
        ("Tigris Flow", "جريان دجلة", .common, 0x0A2A3A, 0x2FE0C8, "water.waves"),
        ("Gold Circuit", "دائرة ذهبية", .epic, 0x2A1E08, 0xFFC94A, "cpu"),
        ("Arctic Light", "ضوء قطبي", .rare, 0x0A1E2A, 0x9FF4FF, "snowflake"),
        ("Lion Frieze", "جدارية الأسد", .legendary, 0x10306E, 0xE8B04A, "pawprint.fill"),
        ("Starfield", "حقل النجوم", .rare, 0x05060F, 0xFFFFFF, "star.fill"),
        ("Sunset Ridge", "قمة الغروب", .common, 0x3A1E3A, 0xFF8F4A, "sunset.fill"),
        ("Toxic Hazard", "خطر سام", .rare, 0x1A2A08, 0x9BFF2E, "exclamationmark.triangle.fill"),
        ("Royal Velvet", "مخمل ملكي", .epic, 0x3A0A6A, 0xC77CFF, "crown.fill"),
        ("Carbon Weave", "نسيج كربون", .common, 0x1A1A1A, 0x3A3A3A, "square.grid.3x3.fill"),
        ("Magma Veins", "عروق الحمم", .epic, 0x3A0A04, 0xFF6A2B, "flame.fill"),
        ("Ocean Deep", "عمق المحيط", .common, 0x041A2A, 0x2F7BFF, "drop.fill"),
        ("Neon Skyline", "أفق نيون", .legendary, 0x12062A, 0xFF4FD8, "building.2.fill"),
        ("Moon Gate", "بوابة القمر", .rare, 0x1A2030, 0xDDE6F0, "moon.fill"),
        ("Drone Swarm", "سرب الدرونات", .epic, 0x061A1A, 0x45E6D6, "airplane"),
        ("Cuneiform", "مسماري", .rare, 0x5A3E20, 0xC9A36A, "text.alignleft"),
        ("Aurora", "الشفق", .legendary, 0x041A1E, 0x5BFF9A, "wand.and.stars"),
        ("Plasma Storm", "عاصفة بلازما", .epic, 0x081A3A, 0x3F9EFF, "cloud.bolt.fill"),
        ("Ruby Facets", "أوجه الياقوت", .rare, 0x3A0812, 0xFF4F7A, "diamond.fill"),
        ("Sand Glass", "ساعة رمل", .common, 0x3A2A10, 0xFFE14A, "hourglass"),
        ("Orbit Rings", "حلقات المدار", .rare, 0x0A0E2A, 0x7A8CFF, "circle.dotted"),
        ("Phoenix Wings", "أجنحة العنقاء", .legendary, 0x3A0A04, 0xFFD27A, "flame.circle.fill"),
        ("Babylon Sun", "شمس بابل", .epic, 0x3A2210, 0xFFC94A, "sun.max.fill"),
        ("Eternal Galaxy", "المجرة الخالدة", .mythic, 0x10002A, 0xFF4FD8, "moon.stars.fill"),
    ])
    static let nameColors = Cosmetics.make(.namecolor, [
        ("White", "أبيض", .common, 0xEEF3F6, 0xEEF3F6, "textformat"), ("Teal", "فيروزي", .common, 0x45E6D6, 0x45E6D6, "textformat"),
        ("Amber", "كهرماني", .common, 0xFFB43C, 0xFFB43C, "textformat"), ("Rose", "وردي", .common, 0xFF5FA8, 0xFF5FA8, "textformat"),
        ("Sky", "سماوي", .common, 0x3F9EFF, 0x3F9EFF, "textformat"), ("Lime", "ليموني", .rare, 0xC8FF3A, 0x5BFF6A, "textformat"),
        ("Sunset", "غروب", .rare, 0xFF8F4A, 0xFF4F7A, "textformat"), ("Ocean", "محيط", .rare, 0x2FE0C8, 0x2F7BFF, "textformat"),
        ("Royal", "ملكي", .epic, 0xA86BFF, 0xFFC94A, "textformat"), ("Fire", "نار", .epic, 0xFFE14A, 0xFF2E3B, "textformat"),
        ("Ice", "جليد", .epic, 0xFFFFFF, 0x9FF4FF, "textformat"), ("Gold", "ذهبي", .legendary, 0xFFF2C8, 0xE8B04A, "textformat"),
        ("Aurora", "شفق", .legendary, 0x5BFF9A, 0xB77CFF, "textformat"), ("Rainbow", "قوس قزح", .mythic, 0xFF4F7A, 0x45E6D6, "textformat"),
    ])
    static let trails = Cosmetics.make(.trail, [
        ("None", "بدون", .common, 0x9AA8B2, 0x14181C, "line.diagonal"), ("Teal Wake", "أثر فيروزي", .common, 0x45E6D6, 0x0A2A2A, "scribble"),
        ("Ember Sparks", "شرر الجمر", .rare, 0xFF6A2B, 0xFFE14A, "sparkles"), ("Frost Mist", "ضباب الصقيع", .rare, 0x9FF4FF, 0xFFFFFF, "snowflake"),
        ("Violet Ribbon", "شريط بنفسجي", .rare, 0xA86BFF, 0xEADBFF, "wave.3.right"), ("Gold Dust", "غبار ذهب", .epic, 0xFFC94A, 0xFFF2C8, "sparkle"),
        ("Lightning Tail", "ذيل البرق", .epic, 0x8FA8FF, 0xFFFFFF, "bolt.fill"), ("Toxic Smoke", "دخان سام", .rare, 0x9BFF2E, 0x1A2A08, "smoke.fill"),
        ("Comet Tail", "ذيل المذنب", .legendary, 0x3FD8FF, 0xFFFFFF, "moon.stars.fill"), ("Star Dust", "غبار النجوم", .legendary, 0xFFF4DD, 0xFFC94A, "star.fill"),
        ("Ishtar Prism", "منشور عشتار", .mythic, 0xFF4F7A, 0x45E6D6, "rainbow"),
    ])
    /// Crosshair themes: symbol is the drawn shape key (Crosshair40).
    static let crosshairs = Cosmetics.make(.crosshair, [
        ("Classic", "كلاسيك", .common, 0xFFFFFF, 0x000000, "cross"), ("Dot", "نقطة", .common, 0x45E6D6, 0x000000, "dot"),
        ("Circle", "دائرة", .common, 0x5BFF6A, 0x000000, "circle"), ("Chevron", "شيفرون", .rare, 0xFFB43C, 0x000000, "chevron"),
        ("Triangle", "مثلث", .rare, 0xFF4F7A, 0x000000, "triangle"), ("Square", "مربع", .rare, 0x3F9EFF, 0x000000, "square"),
        ("Star", "نجمة", .epic, 0xFFE14A, 0x000000, "star"), ("Brackets", "أقواس", .epic, 0x9FF4FF, 0x000000, "brackets"),
        ("Ishtar", "عشتار", .legendary, 0xFFC94A, 0x2456C8, "ishtar"), ("Reticle Pro", "منظار برو", .legendary, 0xFF2E3B, 0xFFFFFF, "reticle"),
    ])
    static let huds = Cosmetics.make(.hud, [
        ("Standard", "عادي", .common, 0x45E6D6, 0x0A2A2A, "rectangle.3.group"), ("Amber Ops", "عمليات كهرمانية", .common, 0xFFB43C, 0x2A1A08, "rectangle.3.group.fill"),
        ("Arctic", "قطبي", .rare, 0x9FF4FF, 0x0A1E2A, "snowflake"), ("Crimson", "قرمزي", .rare, 0xFF4D3D, 0x2A0A08, "flame.fill"),
        ("Royal", "ملكي", .epic, 0xB77CFF, 0x14082A, "crown.fill"), ("Venom", "سم", .rare, 0x9BFF2E, 0x1A2A08, "allergens"),
        ("Gold Line", "خط ذهبي", .legendary, 0xFFC94A, 0x2A1E08, "seal.fill"), ("Mono", "أحادي", .common, 0xEEF3F6, 0x14181C, "circle.lefthalf.filled"),
    ])
    static let victories = Cosmetics.make(.victory, [
        ("Stand Tall", "وقفة فخر", .common, 0x9AA8B2, 0x14181C, "figure.stand"), ("Wave", "تلويح", .common, 0x45E6D6, 0x0A2A2A, "figure.wave"),
        ("Dance", "رقصة", .rare, 0xFF5FA8, 0x2A0A1A, "figure.dance"), ("Boxer", "ملاكم", .rare, 0xFF4D3D, 0x2A0A08, "figure.boxing"),
        ("Archer", "رامي", .epic, 0xFFB43C, 0x2A1A08, "figure.archery"), ("Martial", "قتالي", .epic, 0xA86BFF, 0x14082A, "figure.martial.arts"),
        ("Calm Mind", "عقل هادئ", .rare, 0x5BFF6A, 0x0A2A0E, "figure.mind.and.body"), ("Champion", "البطل", .legendary, 0xFFC94A, 0x2A1E08, "trophy.fill"),
    ])
    /// Calm music packs for the menus (Music40 maps them to tracks; all made for this game, see Settings > Help).
    static let music = Cosmetics.make(.music, [
        ("Babylon Theme", "لحن بابل", .common, 0xFFB43C, 0x2A1A08, "music.note"),
        ("Tigris Calm", "هدوء دجلة", .rare, 0x2FE0C8, 0x082A26, "water.waves"),
        ("Desert Night", "ليل الصحراء", .rare, 0xF2C98A, 0x2A2010, "moon.stars.fill"),
        ("Star Drift", "انجراف النجوم", .epic, 0x7A8CFF, 0x0A0E2A, "sparkles"),
    ])
}

/// Menu music per music pack (build 40). Tracks are short calm loops made for the game.
enum Music40 {
    static func track(_ id: String?) -> String {
        switch id ?? "" {
        case "music.1": return "music_calm1"
        case "music.2": return "music_calm2"
        case "music.3": return "music_calm3"
        default: return "music_menu"
        }
    }
}
