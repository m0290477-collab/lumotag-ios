import Foundation
import SwiftUI

/// Build 47: every cosmetic and the build-40 additions (was Cosmetics + Cosmetics40).

// MARK: - ===== from Cosmetics.swift =====

/// Build 37 cosmetics catalogue (no images needed: every item draws itself from its colours / symbol).
struct Cosmetic: Identifiable, Equatable {
    enum Cat: String, CaseIterable, Codable, Identifiable {
        case beam, hit, kill, muzzle, background, frame, avatar, card, emote, glove, charm, title, flag
        // build 40 (owner: profile and store feel incomplete)
        case banner, namecolor, trail, crosshair, hud, victory, music
        // build 41 (owner 20:25 PST): the player's 3D body
        case suit
        var id: String { rawValue }
        var title: String {
            switch self {
            case .beam: return T("Beam colours", "ألوان الشعاع")
            case .hit: return T("Hit effects", "مؤثرات الإصابة")
            case .kill: return T("Kill effects", "مؤثرات التدمير")
            case .muzzle: return T("Muzzle flashes", "وهج الفوهة")
            case .background: return T("Backgrounds", "الخلفيات")
            case .frame: return T("Frames", "الإطارات")
            case .avatar: return T("Avatars", "الصور الرمزية")
            case .card: return T("Name cards", "بطاقات الاسم")
            case .emote: return T("Emotes", "الحركات")
            case .glove: return T("Gloves", "القفازات")
            case .charm: return T("Charms", "التعليقات")
            case .title: return T("Titles", "الألقاب")
            case .flag: return T("Flags", "الأعلام")
            case .banner: return T("Banners", "البانرات")
            case .namecolor: return T("Name colours", "ألوان الاسم")
            case .trail: return T("Laser trails", "ذيول الليزر")
            case .crosshair: return T("Crosshairs", "علامات التصويب")
            case .hud: return T("HUD themes", "ثيمات الواجهة")
            case .victory: return T("Victory poses", "حركات الفوز")
            case .music: return T("Music packs", "حزم الموسيقى")
            case .suit: return T("Bodies", "الأجسام")
            }
        }
        var icon: String {
            switch self {
            case .beam: return "line.diagonal"
            case .hit: return "burst.fill"
            case .kill: return "sparkles"
            case .muzzle: return "sun.max.fill"
            case .background: return "photo.fill"
            case .frame: return "circle.circle"
            case .avatar: return "person.crop.circle.fill"
            case .card: return "rectangle.fill"
            case .emote: return "hand.wave.fill"
            case .glove: return "hand.raised.fill"
            case .charm: return "star.circle.fill"
            case .title: return "textformat"
            case .flag: return "flag.fill"
            case .banner: return "rectangle.inset.filled"
            case .namecolor: return "textformat.abc"
            case .trail: return "scribble.variable"
            case .crosshair: return "plus.viewfinder"
            case .hud: return "rectangle.3.group.fill"
            case .victory: return "figure.wave"
            case .music: return "music.note"
            case .suit: return "figure.stand"
            }
        }
    }
    enum Source: String { case store, crate, league, level }

    let id: String
    let cat: Cat
    let nameEN: String
    let nameAR: String
    let rarity: Rarity
    let c1: UInt32
    let c2: UInt32
    let symbol: String
    let source: Source
    var name: String { cat == .flag && !Cosmetics.isDefault(id) ? Flags38.name(String(id.dropFirst(5))) : T(nameEN, nameAR) }
    var color: Color { Color(hex: c1) }
    var color2: Color { Color(hex: c2) }
    var rgb: SIMD3<Float> { SIMD3<Float>(Float((c1 >> 16) & 0xFF) / 255, Float((c1 >> 8) & 0xFF) / 255, Float(c1 & 0xFF) / 255) }
    var animated: Bool { rarity == .mythic || (cat == .background && rarity >= .epic) || (cat == .card && rarity >= .legendary) }
    /// Sparks price in the store (0 = not sold: crates, league or level only).
    var price: Int { source == .store && rarity != .mythic && cat != .flag && !Cosmetics.isDefault(id) ? rarity.price : 0 }
    var sellable: Bool { price > 0 }
    var inCrates: Bool { cat != .title && cat != .flag && source != .league }
    /// Build 38: rarer store items need a player level first.
    var unlockLevel: Int {
        guard source == .store else { return 0 }
        switch rarity {
        case .legendary: return 15
        case .epic: return 6
        default: return 0
        }
    }
}

enum Cosmetics {
    static func make(_ cat: Cosmetic.Cat, _ rows: [(String, String, Rarity, UInt32, UInt32, String)], source: Cosmetic.Source = .store) -> [Cosmetic] {
        rows.enumerated().map { i, r in
            Cosmetic(id: "\(cat.rawValue).\(i == 0 ? "default" : String(i))", cat: cat, nameEN: r.0, nameAR: r.1, rarity: i == 0 ? .common : r.2,
                     c1: r.3, c2: r.4, symbol: r.5, source: r.2 == .mythic ? .crate : source)
        }
    }

    static let all: [Cosmetic] = [beams, hits, kills, muzzles, backgrounds, frames, avatars, cards, emotes, gloves, charms, titles, flags,
                                  Cosmetics40.more, Cosmetics40.banners, Cosmetics40.nameColors, Cosmetics40.trails, Cosmetics40.crosshairs,
                                  Cosmetics40.huds, Cosmetics40.victories, Cosmetics40.music, Suits41.items].flatMap { $0 }
    /// Build 38 (owner 12:05 PST): country flags (UN member states, neutral), free to pick; shown on the player card and
    /// as a charm on the weapon. Names come from the phone's own region names in the game language.
    static let flags: [Cosmetic] = [Cosmetic(id: "flag.default", cat: .flag, nameEN: "No flag", nameAR: "بدون علم", rarity: .common,
                                             c1: 0x9AA8B2, c2: 0x14181C, symbol: "flag.slash", source: .level)]
        + Flags38.codes.map { code in
            Cosmetic(id: "flag." + code, cat: .flag, nameEN: code, nameAR: code, rarity: .common,
                     c1: 0xFFFFFF, c2: 0x14181C, symbol: Flags38.emoji(code), source: .level)
        }

    static let beams = make(.beam, [
        ("Weapon default", "لون السلاح", .common, 0x45E6D6, 0xFFFFFF, "line.diagonal"),
        ("Plasma Blue", "أزرق بلازما", .common, 0x3F9EFF, 0xD6ECFF, "line.diagonal"),
        ("Ember", "جمر", .common, 0xFF6A2B, 0xFFD2B8, "line.diagonal"),
        ("Venom", "سم", .rare, 0x5BFF6A, 0xE0FFE3, "line.diagonal"),
        ("Royal Violet", "بنفسجي ملكي", .rare, 0xA86BFF, 0xEADBFF, "line.diagonal"),
        ("Babylon Gold", "ذهب بابل", .epic, 0xFFC94A, 0xFFF2C8, "line.diagonal"),
        ("Glacier", "جليدي", .rare, 0x9FF4FF, 0xFFFFFF, "line.diagonal"),
        ("Rose", "وردي", .common, 0xFF5FA8, 0xFFD6EA, "line.diagonal"),
        ("Crimson", "قرمزي", .rare, 0xFF2E3B, 0xFFC2C6, "line.diagonal"),
        ("Tigris Teal", "فيروز دجلة", .common, 0x2FE0C8, 0xD0FFF8, "line.diagonal"),
        ("Sunset", "غروب", .rare, 0xFF8F4A, 0xFFE0C8, "line.diagonal"),
        ("Lime", "ليموني", .common, 0xC8FF3A, 0xF4FFD6, "line.diagonal"),
        ("Cobalt", "كوبالت", .epic, 0x2E5BFF, 0xC9D5FF, "line.diagonal"),
        ("Ivory Light", "نور عاجي", .epic, 0xFFF4DD, 0xFFFFFF, "line.diagonal"),
        ("Nebula", "سديم", .legendary, 0xC04BFF, 0x3FD8FF, "line.diagonal"),
        ("Ishtar Rainbow", "قوس عشتار", .mythic, 0xFF4F7A, 0x45E6D6, "rainbow"),
    ])
    static let hits = make(.hit, [
        ("Spark", "شرارة", .common, 0xFFB43C, 0xFFFFFF, "burst.fill"),
        ("Prism", "منشور", .rare, 0x9FF4FF, 0xFF8FE0, "triangle.fill"),
        ("Nova", "نوفا", .rare, 0xFFE14A, 0xFFFFFF, "sun.max.fill"),
        ("Star", "نجمة", .common, 0xFFFFFF, 0xFFD27A, "star.fill"),
        ("Ring", "حلقة", .common, 0x45E6D6, 0xFFFFFF, "circle"),
        ("Shards", "شظايا", .rare, 0xB77CFF, 0xFFFFFF, "sparkle"),
        ("Glitch", "خلل", .epic, 0x5BFF6A, 0xFF4FD8, "square.grid.3x3.fill"),
        ("Lotus", "لوتس", .epic, 0xFF5FA8, 0xFFE0F0, "camera.macro"),
        ("Comet", "مذنب", .rare, 0x3F9EFF, 0xFFFFFF, "moon.stars.fill"),
        ("Halo", "هالة", .legendary, 0xFFF4DD, 0xFFC94A, "circle.dashed"),
        ("Lightning", "برق", .epic, 0x8FA8FF, 0xFFFFFF, "bolt.fill"),
        ("Supernova", "سوبرنوفا", .mythic, 0xFF4F7A, 0xFFE14A, "sparkles"),
    ])
    static let kills = make(.kill, [
        ("Burst", "انفجار", .common, 0xFF8C2B, 0xFFE0B0, "burst.fill"),
        ("Shockwave", "موجة صدمة", .rare, 0x45E6D6, 0xFFFFFF, "dot.radiowaves.left.and.right"),
        ("Gold Rain", "مطر ذهب", .epic, 0xFFC94A, 0xFFF2C8, "cloud.rain.fill"),
        ("Pixel Pop", "بكسلات", .rare, 0x5BFF6A, 0x3F9EFF, "square.grid.2x2.fill"),
        ("Vortex", "دوامة", .epic, 0xA86BFF, 0x45E6D6, "hurricane"),
        ("Phoenix", "عنقاء", .legendary, 0xFF5A2B, 0xFFD27A, "flame.fill"),
        ("Black Hole", "ثقب أسود", .legendary, 0x2A1450, 0xB77CFF, "circle.fill"),
        ("Fireworks", "ألعاب نارية", .rare, 0xFF4FD8, 0xFFE14A, "sparkles"),
        ("Cinder", "رماد متوهج", .common, 0xFF6A2B, 0x3A2A22, "smoke.fill"),
        ("Ziggurat Fall", "سقوط الزقورة", .mythic, 0xFFB43C, 0x45E6D6, "building.columns.fill"),
    ])
    static let muzzles = make(.muzzle, [
        ("Standard", "عادي", .common, 0xFFD27A, 0xFFFFFF, "sun.max.fill"),
        ("Star", "نجمة", .common, 0xFFFFFF, 0x9FF4FF, "star.fill"),
        ("Ring", "حلقة", .rare, 0x45E6D6, 0xFFFFFF, "circle.circle"),
        ("Crown", "تاج", .epic, 0xFFC94A, 0xFFFFFF, "crown.fill"),
        ("Spike", "شوكة", .rare, 0xFF4D3D, 0xFFE0D0, "asterisk"),
        ("Bloom", "زهرة", .rare, 0xFF5FA8, 0xFFFFFF, "camera.macro"),
        ("Hex", "سداسي", .epic, 0x5BFF6A, 0xE0FFE3, "hexagon.fill"),
        ("Solar Flare", "وهج شمسي", .legendary, 0xFF8F4A, 0xFFF4DD, "sun.haze.fill"),
    ])
    static let backgrounds = make(.background, [
        ("Babylon Night", "ليل بابل", .common, 0x0B1A2A, 0xFFB43C, "moon.stars.fill"),
        ("Ishtar Gate", "بوابة عشتار", .rare, 0x123A8C, 0xFFC94A, "building.columns.fill"),
        ("Desert Storm", "عاصفة الصحراء", .common, 0x6A4A28, 0xF2C98A, "wind"),
        ("Neon Grid", "شبكة نيون", .rare, 0x12062A, 0xFF4FD8, "square.grid.3x3"),
        ("Hanging Gardens", "الجنائن المعلقة", .epic, 0x0E3A22, 0x8CFF9A, "leaf.fill"),
        ("Ziggurat Dawn", "فجر الزقورة", .rare, 0x3A1E3A, 0xFF8F4A, "sunrise.fill"),
        ("Deep Space", "الفضاء العميق", .epic, 0x05060F, 0x7A8CFF, "sparkles"),
        ("Tigris Blue", "أزرق دجلة", .common, 0x0A2A3A, 0x45E6D6, "water.waves"),
        ("Lion Frieze", "جدارية الأسد", .legendary, 0x10306E, 0xE8B04A, "pawprint.fill"),
        ("Starfall", "سقوط النجوم", .epic, 0x0A0A22, 0xFFFFFF, "star.fill"),
        ("Aurora", "الشفق", .legendary, 0x041A1E, 0x5BFF9A, "wand.and.stars"),
        ("Golden Hour", "الساعة الذهبية", .rare, 0x3A2210, 0xFFC94A, "sun.max.fill"),
    ])
    static let frames = make(.frame, [
        ("Steel", "فولاذ", .common, 0x9AA8B2, 0x3A4248, "circle"),
        ("Lapis", "لازورد", .rare, 0x2456C8, 0xFFC94A, "circle.hexagongrid.fill"),
        ("Cuneiform", "مسماري", .rare, 0xC9A36A, 0x5A3E20, "text.alignleft"),
        ("Winged Lion", "الأسد المجنح", .epic, 0xFFC94A, 0x123A8C, "pawprint.fill"),
        ("Circuit", "دائرة", .rare, 0x45E6D6, 0x0A2A2A, "cpu"),
        ("Flame", "لهب", .epic, 0xFF6A2B, 0xFFE14A, "flame.fill"),
        ("Frost", "صقيع", .rare, 0x9FF4FF, 0xFFFFFF, "snowflake"),
        ("Royal", "ملكي", .legendary, 0xA86BFF, 0xFFC94A, "crown.fill"),
        ("Neon", "نيون", .epic, 0xFF4FD8, 0x45E6D6, "light.max"),
        ("Eternal", "الخالد", .mythic, 0xFF4F7A, 0xFFF4DD, "infinity"),
    ]) + leagueFrames
    /// League frames: earned by the final tier of a season (not sold, not in crates).
    static let leagueFrames: [Cosmetic] = {
        let rows: [(String, String, Rarity, UInt32, UInt32, String)] = [
            ("Bronze League", "دوري البرونز", .rare, 0xCD7F32, 0x5A3A1A, "shield.fill"),
            ("Silver League", "دوري الفضة", .rare, 0xC9D2D8, 0x5A646A, "shield.fill"),
            ("Gold League", "دوري الذهب", .epic, 0xFFC94A, 0x7A5A10, "shield.fill"),
            ("Platinum League", "دوري البلاتين", .epic, 0x7FE0E8, 0x1A5A60, "shield.fill"),
            ("Diamond League", "دوري الماس", .legendary, 0x8FB8FF, 0x1A2A6A, "shield.fill"),
            ("Master League", "دوري الأساتذة", .legendary, 0xB77CFF, 0x2A1450, "shield.fill"),
            ("Legend S1", "أسطورة م١", .mythic, 0xFF4F7A, 0xFFC94A, "crown.fill"),
        ]
        return rows.enumerated().map { i, r in
            Cosmetic(id: "frame.league.\(i + 1)", cat: .frame, nameEN: r.0, nameAR: r.1, rarity: r.2, c1: r.3, c2: r.4, symbol: r.5, source: .league)
        }
    }()
    static let avatars = make(.avatar, [
        ("Bolt", "صاعقة", .common, 0x45E6D6, 0x0A2A2A, "bolt.fill"), ("Flame", "لهب", .common, 0xFF6A2B, 0x2A1208, "flame.fill"),
        ("Star", "نجمة", .common, 0xFFE14A, 0x2A2208, "star.fill"), ("Shield", "درع", .common, 0x9AA8B2, 0x1A2026, "shield.fill"),
        ("Crown", "تاج", .epic, 0xFFC94A, 0x2A1E08, "crown.fill"), ("Night", "ليل", .rare, 0x7A8CFF, 0x0A0E2A, "moon.stars.fill"),
        ("Sun", "شمس", .rare, 0xFF8F4A, 0x2A1408, "sun.max.fill"), ("Hare", "أرنب", .common, 0xF2C98A, 0x2A2010, "hare.fill"),
        ("Tortoise", "سلحفاة", .common, 0x8CFF9A, 0x0A2A12, "tortoise.fill"), ("Falcon", "صقر", .rare, 0xC9A36A, 0x2A1E10, "bird.fill"),
        ("Ant", "نملة", .common, 0xFF4D3D, 0x2A0A08, "ant.fill"), ("Ladybug", "دعسوقة", .rare, 0xFF2E3B, 0x1A0A0A, "ladybug.fill"),
        ("Leaf", "ورقة", .common, 0x5BFF6A, 0x0A2A0E, "leaf.fill"), ("Snow", "ثلج", .rare, 0x9FF4FF, 0x0A1E2A, "snowflake"),
        ("Hurricane", "إعصار", .epic, 0xA86BFF, 0x14082A, "hurricane"), ("Tornado", "زوبعة", .rare, 0x9AA8B2, 0x14181C, "tornado"),
        ("Eye", "عين", .epic, 0x45E6D6, 0x061A1A, "eye.fill"), ("Scope", "منظار", .rare, 0xFF4D3D, 0x1A0808, "scope"),
        ("Target", "هدف", .common, 0xFFB43C, 0x2A1A08, "target"), ("Atom", "ذرة", .epic, 0x3F9EFF, 0x081A2A, "atom"),
        ("World", "العالم", .rare, 0x2FE0C8, 0x082A26, "globe.europe.africa.fill"), ("Sparkles", "بريق", .legendary, 0xFFC94A, 0x2A1E08, "sparkles"),
        ("Wizard", "ساحر", .legendary, 0xB77CFF, 0x1A0A2A, "wand.and.stars"), ("Gamer", "لاعب", .common, 0x9AA8B2, 0x14181C, "gamecontroller.fill"),
    ])
    static let cards = make(.card, [
        ("Steel Plate", "لوح فولاذ", .common, 0x2A3238, 0x14181C, "rectangle.fill"),
        ("Ishtar Blue", "أزرق عشتار", .rare, 0x123A8C, 0x2456C8, "building.columns.fill"),
        ("Desert Gold", "ذهب الصحراء", .rare, 0x7A5A28, 0xF2C98A, "sun.max.fill"),
        ("Neon Wave", "موجة نيون", .epic, 0xFF4FD8, 0x3F9EFF, "waveform"),
        ("Toxic", "سام", .rare, 0x2A4A10, 0x9BFF2E, "allergens"),
        ("Crimson Ops", "عمليات قرمزية", .rare, 0x4A0A10, 0xFF2E3B, "scope"),
        ("Arctic", "قطبي", .common, 0xC8E8F0, 0x5A8090, "snowflake"),
        ("Midnight", "منتصف الليل", .common, 0x0A0E1A, 0x2A3A5A, "moon.fill"),
        ("Carbon", "كربون", .rare, 0x1A1A1A, 0x3A3A3A, "square.grid.3x3.fill"),
        ("Sunset Strip", "شريط الغروب", .epic, 0xFF8F4A, 0xA86BFF, "sunset.fill"),
        ("Hanging Garden", "حديقة معلقة", .epic, 0x0E3A22, 0x5BFF6A, "leaf.fill"),
        ("Lion Gate", "بوابة الأسد", .legendary, 0x10306E, 0xFFC94A, "pawprint.fill"),
        ("Circuit Board", "لوحة إلكترونية", .rare, 0x062A26, 0x45E6D6, "cpu"),
        ("Lava", "حمم", .epic, 0x3A0A04, 0xFF6A2B, "flame.fill"),
        ("Starlight", "ضوء النجوم", .legendary, 0x0A0A22, 0xFFF4DD, "sparkles"),
        ("Eternal Flame", "الشعلة الخالدة", .mythic, 0xFF4F7A, 0xFFC94A, "flame.circle.fill"),
        // build 39 (owner 15:42 PST): profile cards that make an account stand out (Store > Profile Cards)
        ("Gold Card", "البطاقة الذهبية", .epic, 0x8A6410, 0xFFD45A, "crown.fill"),
        ("Royal Purple", "البنفسجي الملكي", .epic, 0x3A0A6A, 0xC77CFF, "sparkle"),
        ("Aurora (animated)", "الشفق (متحركة)", .legendary, 0x0A3A4A, 0x7FFFE0, "wind"),
        ("Inferno (animated)", "الجحيم (متحركة)", .legendary, 0x4A0A08, 0xFF7A2B, "flame.fill"),
        ("Babylon Legend", "أسطورة بابل", .legendary, 0x0A1A5A, 0xFFD45A, "building.columns.fill"),
        ("Galaxy (animated)", "المجرة (متحركة)", .mythic, 0x10002A, 0xFF4FD8, "moon.stars.fill"),
    ])
    static let emotes = make(.emote, [
        ("Inspect", "تفحّص", .common, 0x45E6D6, 0x0A2A2A, "eye.fill"), ("Wave", "تلويح", .common, 0xFFB43C, 0x2A1A08, "hand.wave.fill"),
        ("Thumbs up", "عاشت إيدك", .common, 0x5BFF6A, 0x0A2A0E, "hand.thumbsup.fill"), ("Salute", "تحية", .rare, 0x9AA8B2, 0x14181C, "hand.raised.fill"),
        ("Twirl", "لف السلاح", .rare, 0xA86BFF, 0x14082A, "arrow.triangle.2.circlepath"), ("Toss & catch", "رمي ومسك", .epic, 0xFFC94A, 0x2A1E08, "arrow.up.and.down"),
        ("Blow the barrel", "نفخ الفوهة", .rare, 0x9FF4FF, 0x0A1E2A, "wind"), ("Heart", "قلب", .common, 0xFF5FA8, 0x2A0A1A, "heart.fill"),
        ("Clap", "تصفيق", .rare, 0xFFE14A, 0x2A2208, "hands.clap.fill"), ("Point", "إشارة", .common, 0x3F9EFF, 0x081A2A, "hand.point.up.left.fill"),
        ("Victory", "نصر", .legendary, 0xFFC94A, 0x2A1E08, "trophy.fill"), ("Spin out", "دوران", .epic, 0xFF4D3D, 0x2A0A08, "tornado"),
    ])
    static let gloves = make(.glove, [
        ("Tactical Black", "تكتيكي أسود", .common, 0x3A3A3A, 0x1A1A1A, "hand.raised.fill"),
        ("Desert Tan", "رملي", .common, 0xC9A36A, 0x5A3E20, "hand.raised.fill"),
        ("Arctic White", "أبيض قطبي", .rare, 0xE8EEF0, 0x9AA8B2, "hand.raised.fill"),
        ("Crimson", "قرمزي", .rare, 0xB01E28, 0x3A0A0E, "hand.raised.fill"),
        ("Royal Purple", "بنفسجي ملكي", .epic, 0x6A2AB0, 0x1A0A2A, "hand.raised.fill"),
        ("Neon Teal", "فيروزي نيون", .epic, 0x2FE0C8, 0x062A26, "hand.raised.fill"),
        ("Gold Leaf", "ورق ذهب", .legendary, 0xE8B04A, 0x5A3E10, "hand.raised.fill"),
        ("Carbon", "كربون", .rare, 0x222428, 0x0A0A0C, "hand.raised.fill"),
        ("Camo Green", "مموّه أخضر", .common, 0x4A5A2A, 0x1A2A0A, "hand.raised.fill"),
        ("Molten", "منصهر", .mythic, 0xFF6A2B, 0xFFE14A, "hand.raised.fill"),
    ])
    /// Build 38 (owner 12:05 PST): medals / charms are space-themed (planets, stars, rockets, galaxies). Drawn by
    /// SpaceArt from the symbol key.
    static let charms = make(.charm, [
        ("None", "بدون", .common, 0x9AA8B2, 0x14181C, "none"), ("Red Planet", "الكوكب الأحمر", .common, 0xE2553A, 0x5A1E12, "planet"),
        ("Ringed Giant", "العملاق ذو الحلقات", .rare, 0xE8C27A, 0x7A5A2A, "ringed"), ("Crescent Moon", "هلال", .common, 0xDDE6F0, 0x3A4656, "moon"),
        ("North Star", "النجم القطبي", .common, 0xFFE9A0, 0xFFB43C, "star"), ("Rocket", "صاروخ", .rare, 0xF2F4F8, 0xFF5A3C, "rocket"),
        ("Spiral Galaxy", "مجرة حلزونية", .epic, 0xB98CFF, 0x3FD8FF, "galaxy"), ("Comet", "مذنب", .rare, 0x9FE8FF, 0x2F7BFF, "comet"),
        ("Astronaut", "رائد فضاء", .rare, 0xF4F6FA, 0xFFB43C, "astronaut"), ("Satellite", "قمر صناعي", .common, 0xC9D2D8, 0x2F7BFF, "satellite"),
        ("UFO", "صحن طائر", .rare, 0x7CFFB0, 0x3A4656, "ufo"), ("Constellation", "كوكبة", .common, 0xFFFFFF, 0x1A2450, "constellation"),
        ("Nebula", "سديم", .epic, 0xFF6FCF, 0x5A3CFF, "nebula"), ("Black Hole", "ثقب أسود", .legendary, 0x2A1450, 0xFFB43C, "blackhole"),
        ("Supernova", "مستعر أعظم", .legendary, 0xFFF4C8, 0xFF5A3C, "supernova"), ("Star of Babylon", "نجمة بابل", .mythic, 0xFFC94A, 0x45E6D6, "babylonstar"),
    ])
    static let titles = make(.title, [
        ("Rookie", "مبتدئ", .common, 0x9AA8B2, 0, "textformat"), ("Drone Hunter", "صياد الدرونات", .common, 0x45E6D6, 0, "scope"),
        ("Sharpshooter", "قنّاص ماهر", .rare, 0x3F9EFF, 0, "target"), ("Wave Rider", "راكب الموج", .rare, 0x2FE0C8, 0, "water.waves"),
        ("Boss Breaker", "محطم الزعماء", .epic, 0xFF4D3D, 0, "bolt.shield.fill"), ("Speed Demon", "شيطان السرعة", .epic, 0xFF8F4A, 0, "timer"),
        ("Untouchable", "ما ينلمس", .legendary, 0xFFF4DD, 0, "shield.fill"), ("Gatekeeper", "حارس البوابة", .rare, 0x2456C8, 0, "building.columns.fill"),
        ("Lionheart", "قلب الأسد", .epic, 0xE8B04A, 0, "pawprint.fill"), ("Star of Ishtar", "نجمة عشتار", .legendary, 0xFFC94A, 0, "star.fill"),
        ("Sky Guard", "حارس السماء", .rare, 0x9FF4FF, 0, "cloud.fill"), ("Iron Will", "إرادة حديد", .rare, 0x9AA8B2, 0, "hammer.fill"),
        ("Laser Lord", "سيد الليزر", .epic, 0xFF4FD8, 0, "light.max"), ("Garden Keeper", "حارس الجنائن", .rare, 0x5BFF6A, 0, "leaf.fill"),
        ("Tigris Storm", "عاصفة دجلة", .epic, 0x2FE0C8, 0, "hurricane"), ("Euphrates Ghost", "شبح الفرات", .epic, 0xB77CFF, 0, "eye.slash.fill"),
        ("Clay Tablet", "لوح الطين", .common, 0xC9A36A, 0, "doc.plaintext"), ("Scribe", "الكاتب", .common, 0xF2C98A, 0, "pencil"),
        ("Archer of Babylon", "رامي بابل", .rare, 0xFFB43C, 0, "arrow.up.right"), ("Ziggurat King", "ملك الزقورة", .legendary, 0xFFC94A, 0, "crown.fill"),
        ("Bronze Ace", "بطل البرونز", .rare, 0xCD7F32, 0, "shield.fill"), ("Silver Ace", "بطل الفضة", .rare, 0xC9D2D8, 0, "shield.fill"),
        ("Gold Ace", "بطل الذهب", .epic, 0xFFC94A, 0, "shield.fill"), ("Platinum Ace", "بطل البلاتين", .epic, 0x7FE0E8, 0, "shield.fill"),
        ("Diamond Ace", "بطل الماس", .legendary, 0x8FB8FF, 0, "shield.fill"), ("Master", "أستاذ", .legendary, 0xB77CFF, 0, "graduationcap.fill"),
        ("Legend S1", "أسطورة الموسم ١", .mythic, 0xFF4F7A, 0, "crown.fill"), ("Collector", "جامع", .epic, 0x45E6D6, 0, "square.stack.3d.up.fill"),
        ("Crate Lord", "سيد الصناديق", .legendary, 0xFFB43C, 0, "shippingbox.fill"), ("Eternal", "الخالد", .mythic, 0xFFF4DD, 0, "infinity"),
    ], source: .level)

    static func isDefault(_ id: String) -> Bool { id.hasSuffix(".default") }
    static func item(_ id: String) -> Cosmetic? { all.first { $0.id == id } }
    static func list(_ c: Cosmetic.Cat) -> [Cosmetic] { all.filter { $0.cat == c } }

    /// Titles unlocked by what the player has done (granted automatically after a match).
    static func earnedTitles(_ p: Profile) -> [String] {
        var t = ["title.default"]
        func add(_ i: Int, _ ok: Bool) { if ok { t.append("title.\(i)") } }
        add(1, p.kills >= 50)
        add(2, p.shots >= 100 && p.hits * 100 >= p.shots * 70)
        add(3, p.bestWave >= 10)
        add(4, (p.bests[GameMode.bossRush.rawValue] ?? 0) > 0)
        add(5, (p.bests[GameMode.timeAttack.rawValue] ?? 0) >= 6_000)
        add(8, p.kills >= 500)
        add(11, p.matches >= 50)
        add(16, p.matches >= 1)
        add(17, p.level >= 5)
        add(18, p.level >= 10)
        add(19, p.level >= 30)
        add(27, p.cos.count >= 40)
        add(28, p.crates >= 50)
        let tier = League.tier(p.league.lp)
        add(20, tier >= 3); add(21, tier >= 6); add(22, tier >= 9); add(23, tier >= 12); add(24, tier >= 15); add(25, tier >= 15)
        // build 40: 20 more titles, each earned by playing (never sold)
        add(30, p.matches >= 5); add(31, p.matches >= 20); add(32, p.shots >= 200 && p.hits * 100 >= p.shots * 60)
        add(33, p.shots >= 2_000); add(34, p.kills >= 1_000); add(35, p.level >= 3); add(36, p.bestWave >= 7)
        add(37, p.level >= 20); add(38, p.kills >= 2_000); add(39, p.level >= 15); add(40, p.x.winsTotal >= 25)
        add(41, p.loginStreak >= 3); add(42, p.level >= 40); add(43, p.level >= 75); add(44, p.kills >= 10)
        add(45, p.x.winsTotal >= 5); add(46, p.crates >= 10); add(47, p.loginStreak >= 7); add(48, p.level >= 100)
        add(49, p.x.prestige >= 1)
        return t
    }
}

// MARK: - Crates (PUBG style, paid with Sparks; odds always shown)

struct CrateDef: Identifiable, Equatable {
    let id: String
    let nameEN: String
    let nameAR: String
    let price: Int
    let odds: [Rarity: Double]   // percent
    let pityEpic: Int?
    let pityLegendary: Int?
    let tint: UInt32
    var name: String { T(nameEN, nameAR) }
    /// Ten crates cost nine.
    var priceTen: Int { price * 9 }
    var oddsRows: [(Rarity, Double)] { Rarity.allCases.compactMap { r in odds[r].map { (r, $0) } } }
}

struct CrateResult: Equatable, Identifiable {
    let id = UUID()
    let rarity: Rarity
    let reward: String           // cosmetic id or "skin:weapon.skin"
    let duplicate: Bool
    let shards: Int
    var name: String {
        if reward.hasPrefix("sparks:") { return "+" + String(reward.dropFirst(7)) + " " + T("Sparks", "شرارة") }
        if reward.hasPrefix("shards:") { return "+" + String(reward.dropFirst(7)) + " " + T("Sparks", "شرارة") }
        if reward.hasPrefix("weapon:") { return Catalog.weapon(String(reward.dropFirst(7))).name }
        if reward.hasPrefix("skin:") {
            let k = reward.dropFirst(5).split(separator: ".").map(String.init)
            return Catalog.weapon(k.first ?? "vex").name + " · " + Catalog.skin(k.last ?? "factory").name
        }
        return Cosmetics.item(reward)?.name ?? reward
    }
}

enum Crates {
    /// Build 38 (owner 12:12 PST: "crates give you everything"): mostly Common / Rare items or a small Sparks / shards
    /// drop, Legendary and Mythic truly rare, slower pity, every item in the game in the pools. Odds always shown.
    static let all: [CrateDef] = [
        CrateDef(id: "standard", nameEN: "STANDARD CRATE", nameAR: "صندوق عادي", price: 300,
                 odds: [.common: 72, .rare: 24, .epic: 3.4, .legendary: 0.55, .mythic: 0.05], pityEpic: 30, pityLegendary: nil, tint: 0x9FB3BF),
        CrateDef(id: "premium", nameEN: "PREMIUM CRATE", nameAR: "صندوق مميز", price: 900,
                 odds: [.common: 38, .rare: 47, .epic: 12.4, .legendary: 2.3, .mythic: 0.3], pityEpic: 20, pityLegendary: 90, tint: 0xB77CFF),
        CrateDef(id: "legendary", nameEN: "LEGENDARY CRATE", nameAR: "صندوق أسطوري", price: 2_400,
                 odds: [.rare: 52, .epic: 38, .legendary: 9, .mythic: 1], pityEpic: nil, pityLegendary: 35, tint: 0xFFB43C),
    ]
    /// Share of Common / Rare rolls that give a small Sparks or shards drop instead of an item (shown with the odds).
    static let fillerShare: Double = 0.35
    static func crate(_ id: String) -> CrateDef { all.first { $0.id == id } ?? all[0] }

    /// Rarity of a weapon skin when it drops from a crate.
    static func skinRarity(_ s: String) -> Rarity {
        switch s {
        case "factory": return .common
        case "crimson", "ivory": return .rare
        case "obsidian", "violet": return .epic
        default: return .legendary
        }
    }

    /// Everything a crate can give, by rarity.
    static func pool(_ r: Rarity) -> [String] {
        var out = Cosmetics.all.filter { $0.inCrates && $0.rarity == r && !Cosmetics.isDefault($0.id) }.map(\.id)
        for w in Catalog.weapons { for s in Catalog.skins where skinRarity(s.id) == r { out.append("skin:\(w.id).\(s.id)") } }
        // build 46 (audit H5): looks only. Tier weapons (extra damage) are never in crates or spins any more; they are
        // bought with Sparks or earned by play.
        return out
    }

    static func roll(_ odds: [Rarity: Double], _ u: Double) -> Rarity {
        let rows = Rarity.allCases.compactMap { r in odds[r].map { (r, $0) } }
        let total = rows.reduce(0) { $0 + $1.1 }
        var x = max(0, min(u, 0.999_999)) * total
        for (r, w) in rows {
            if x < w { return r }
            x -= w
        }
        return rows.last?.0 ?? .common
    }

    static func owns(_ p: Profile, _ reward: String) -> Bool {
        if reward.hasPrefix("weapon:") { return p.owns(weapon: String(reward.dropFirst(7))) }
        if reward.hasPrefix("gship:") { return p.x43.ships.contains(String(reward.dropFirst(6))) }
        if reward.hasPrefix("skin:") {
            let k = reward.dropFirst(5).split(separator: ".").map(String.init)
            guard k.count == 2 else { return true }
            return p.ownedSkins.contains(Catalog.skinKey(k[0], k[1])) || Catalog.weapon(k[0]).defaultSkin == k[1]
        }
        return p.ownsCos(reward)
    }

    static func grant(_ p: inout Profile, _ reward: String) {
        if reward.hasPrefix("weapon:") {
            let id = String(reward.dropFirst(7))
            if !p.ownedWeapons.contains(id) { p.ownedWeapons.append(id) }
        } else if reward.hasPrefix("gship:") {
            let id = String(reward.dropFirst(6))
            if !p.x43.ships.contains(id) { p.x43.ships.append(id) }
        } else if reward.hasPrefix("skin:") {
            let k = reward.dropFirst(5).split(separator: ".").map(String.init)
            if k.count == 2 { p.ownedSkins.append(Catalog.skinKey(k[0], k[1])) }
        } else if !p.cos.contains(reward) {
            p.cos.append(reward)
        }
    }

    /// One open (pure: the caller pays). Pity: Epic or better every `pityEpic` opens, Legendary every `pityLegendary`.
    static func open(_ c: CrateDef, _ p: inout Profile, u: Double, pick: Double) -> CrateResult {
        let ke = c.id + ".epic", kl = c.id + ".leg"
        let sinceE = (p.pity[ke] ?? 0) + 1
        let sinceL = (p.pity[kl] ?? 0) + 1
        var r = roll(c.odds, u)
        if let n = c.pityLegendary, sinceL >= n { r = max(r, .legendary) } else if let n = c.pityEpic, sinceE >= n { r = max(r, .epic) }
        p.pity[ke] = r >= .epic ? 0 : sinceE
        p.pity[kl] = r >= .legendary ? 0 : sinceL
        p.crates += 1
        // small drops instead of an item on part of the Common / Rare rolls
        let f = (pick * 7.13).truncatingRemainder(dividingBy: 1)
        if r <= .rare && f < fillerShare {
            let sparksDrop = f < fillerShare / 2
            let n = sparksDrop ? (r == .rare ? 250 : 80 + Int(f * 400)) : (r == .rare ? 60 : 15 + Int(f * 60))
            if sparksDrop { p.addSparks(n, "crate") } else { p.shards += n }
            return CrateResult(rarity: r, reward: (sparksDrop ? "sparks:" : "shards:") + String(n), duplicate: false, shards: sparksDrop ? 0 : n)
        }
        var rr = r
        var list = pool(rr)
        while list.isEmpty, rr != .common { rr = Rarity.allCases[rr.rank - 1]; list = pool(rr) }
        let reward = list.isEmpty ? "title.default" : list[min(list.count - 1, Int(pick * Double(list.count)))]
        if owns(p, reward) {
            let n = duplicateSparks(r)
            p.shards += n
            return CrateResult(rarity: r, reward: reward, duplicate: true, shards: n)
        }
        grant(&p, reward)
        return CrateResult(rarity: r, reward: reward, duplicate: false, shards: 0)
    }

    /// Build 46: an item the player already owns pays a fair share of its store price in Sparks (20 %).
    static func duplicateSparks(_ r: Rarity) -> Int { [60, 180, 500, 1_200, 3_000][max(0, min(4, r.rank))] }
    /// Rarity of any reward string.
    static func rarity(of reward: String) -> Rarity {
        if reward.hasPrefix("weapon:") { return Tiers.rarity(Tiers.tier(String(reward.dropFirst(7)))) }
        if reward.hasPrefix("skin:") { return skinRarity(String(reward.split(separator: ".").last ?? "factory")) }
        if reward.hasPrefix("gship:") { return .epic }
        return Cosmetics.item(reward)?.rarity ?? .rare
    }

    /// Shard shop: any store cosmetic for shards (price = Sparks price / 4), Mythics for 3,000.
    static func shardPrice(_ c: Cosmetic) -> Int { c.rarity == .mythic ? 3_000 : max(60, c.rarity.price / 3) }
}

// MARK: - Premium spin (paid with Sparks; odds on the wheel)

enum PremiumSpin {
    enum Prize: Equatable { case sparks(Int), shards(Int), item(Rarity) }
    /// Build 46 (audit H5): a spin no longer undercuts the store: 400 Sparks (5 for 1,800), smaller Sparks prizes,
    /// looks only. Aiming for one rarity costs more than buying it (Rare ~1,340 vs 900, Epic ~3,300 vs 2,500).
    static let price = 400
    static let priceFive = 1_800
    static let segments: [Prize] = [.sparks(40), .item(.rare), .sparks(100), .item(.epic), .shards(60), .item(.legendary), .sparks(500), .item(.mythic)]
    /// Average Sparks a spin gives back (for tests and the odds sheet).
    static var sparksBack: Double {
        let total = weights.reduce(0, +)
        return zip(segments, weights).reduce(0.0) { acc, sw in
            switch sw.0 {
            case .sparks(let n), .shards(let n): return acc + Double(n) * sw.1 / total
            case .item: return acc
            }
        }
    }
    static let weights: [Double] = [34, 27, 20, 11, 6, 1.6, 0.35, 0.05]
    static var count: Int { segments.count }
    static func pick(_ u: Double) -> Int {
        let total = weights.reduce(0, +)
        var x = max(0, min(u, 0.999_999)) * total
        for (i, w) in weights.enumerated() {
            if x < w { return i }
            x -= w
        }
        return count - 1
    }
    static func label(_ p: Prize) -> String {
        switch p {
        case .sparks(let n): return n.grouped
        case .shards(let n): return "\(n) " + T("Sparks", "شرارة")
        case .item(let r): return r.title
        }
    }
    static func color(_ p: Prize) -> Color {
        switch p {
        case .sparks: return Theme.amber
        case .shards: return Theme.teal
        case .item(let r): return r.color
        }
    }
    /// Spins once (pure: the caller pays). Returns the segment and what was given.
    static func spin(_ p: inout Profile, u: Double, pick: Double) -> (segment: Int, result: CrateResult?, sparks: Int, shards: Int) {
        let i = self.pick(u)
        switch segments[i] {
        case .sparks(let n): p.addSparks(n, "premium"); return (i, nil, n, 0)
        case .shards(let n): p.shards += n; return (i, nil, 0, n)
        case .item(let r):
            var list = Crates.pool(r).filter { !Crates.owns(p, $0) }
            if list.isEmpty { list = Crates.pool(r) }
            let dup = Crates.duplicateSparks(r)
            guard !list.isEmpty else { p.shards += dup; return (i, nil, 0, dup) }
            let reward = list[min(list.count - 1, Int(pick * Double(list.count)))]
            if Crates.owns(p, reward) { p.shards += dup; return (i, CrateResult(rarity: r, reward: reward, duplicate: true, shards: dup), 0, dup) }
            Crates.grant(&p, reward)
            return (i, CrateResult(rarity: r, reward: reward, duplicate: false, shards: 0), 0, 0)
        }
    }
}

// MARK: - Store rotation (seeded by the UTC date; refresh 00:00 UTC)

enum StoreRotation {
    static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }
    static func dayIndex(_ d: Date) -> Int { Int(floor(d.timeIntervalSince1970 / 86_400)) }
    /// Monday-based week number (1970-01-05 was a Monday).
    static func weekIndex(_ d: Date) -> Int { Int(floor((d.timeIntervalSince1970 - 345_600) / 604_800)) }
    static func nextReset(_ d: Date) -> Date { Date(timeIntervalSince1970: Double(dayIndex(d) + 1) * 86_400) }

    /// Small deterministic generator (same picks for everyone on the same day).
    struct Seeded {
        var s: UInt64
        mutating func next() -> Double {
            s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((s >> 33) & 0x7FFF_FFFF) / Double(0x8000_0000)
        }
    }

    /// Six Featured items for the day; slot 0 carries the daily discount (20-40 %).
    static func featured(_ d: Date = TrustedClock.now()) -> (items: [Cosmetic], discount: Int) {
        var g = Seeded(s: UInt64(max(0, dayIndex(d))) &* 2_654_435_761 &+ 97)
        let pool = Cosmetics.all.filter { $0.sellable && $0.rarity < .legendary }
        var picked: [Cosmetic] = []
        var guardN = 0
        while picked.count < 6 && guardN < 200 {
            guardN += 1
            let c = pool[min(pool.count - 1, Int(g.next() * Double(pool.count)))]
            if !picked.contains(c) && !picked.contains(where: { $0.cat == c.cat && picked.count < 5 }) { picked.append(c) }
        }
        let disc = 20 + Int(g.next() * 5) * 5
        return (picked, disc)
    }

    static func price(_ c: Cosmetic, discount: Int) -> Int { max(50, c.price * (100 - discount) / 100 / 10 * 10) }

    /// Build 38: each category sells only today's picks (seeded by the UTC day, the same for everyone). Legendary items
    /// are never in the daily picks: they come as this week's limited items, from crates or the Shard shop.
    static func daily(_ cat: Cosmetic.Cat, count: Int = 6, _ d: Date = TrustedClock.now(), skip: Set<String> = []) -> [Cosmetic] {
        let pool = Cosmetics.list(cat).filter { $0.sellable && $0.rarity < .legendary && !skip.contains($0.id) }
        guard !pool.isEmpty else { return [] }
        var g = Seeded(s: UInt64(max(0, dayIndex(d))) &* 40_503 &+ UInt64(Cosmetic.Cat.allCases.firstIndex(of: cat) ?? 0) &* 977 &+ 13)
        var out: [Cosmetic] = []
        var n = 0
        while out.count < min(count, pool.count) && n < 300 {
            n += 1
            let c = pool[min(pool.count - 1, Int(g.next() * Double(pool.count)))]
            if !out.contains(c) { out.append(c) }
        }
        return out
    }

    /// Three Legendary items on sale only this week (Monday 00:00 UTC to Sunday 24:00).
    static func weeklyLimited(_ d: Date = TrustedClock.now()) -> [Cosmetic] {
        let pool = Cosmetics.all.filter { $0.sellable && $0.rarity == .legendary }
        guard !pool.isEmpty else { return [] }
        var g = Seeded(s: UInt64(max(0, weekIndex(d))) &* 7_919 &+ 31)
        var out: [Cosmetic] = []
        var n = 0
        while out.count < min(3, pool.count) && n < 200 {
            n += 1
            let c = pool[min(pool.count - 1, Int(g.next() * Double(pool.count)))]
            if !out.contains(c) { out.append(c) }
        }
        return out
    }

    /// Whether a store item can be bought today (rotation + weekly limited).
    static func onSale(_ c: Cosmetic, _ d: Date = TrustedClock.now()) -> Bool {
        guard c.sellable else { return false }
        if c.rarity == .legendary { return weeklyLimited(d).contains(c) }
        return daily(c.cat, count: 6, d).contains(c) || featured(d).items.contains(c)
    }
}

/// Fixed bundles (Sparks). A bundle gives everything not owned yet; its price never pretends a "was" price.
struct Bundle37: Identifiable {
    let id: String
    let nameEN: String
    let nameAR: String
    let price: Int
    let weapon: String?
    let items: [String]
    let sparksBonus: Int
    var name: String { T(nameEN, nameAR) }
    static let all: [Bundle37] = [
        Bundle37(id: "starter", nameEN: "Starter Laser Pack", nameAR: "باقة البداية", price: 1_800, weapon: "smg", items: ["beam.3", "glove.1", "avatar.1"], sparksBonus: 0),
        Bundle37(id: "ishtar", nameEN: "Ishtar Collection", nameAR: "مجموعة عشتار", price: 4_500, weapon: nil, items: ["background.1", "frame.1", "card.1", "beam.5"], sparksBonus: 0),
        Bundle37(id: "storm", nameEN: "Storm Operator", nameAR: "مشغّل العاصفة", price: 6_500, weapon: "arc", items: ["hit.10", "kill.1", "glove.5"], sparksBonus: 0),
        Bundle37(id: "royal", nameEN: "Royal Babylon", nameAR: "بابل الملكية", price: 14_000, weapon: "warden", items: ["frame.7", "background.8", "glove.6", "muzzle.7"], sparksBonus: 0),
        // build 40 themed full sets (cheaper than buying the pieces one by one)
        Bundle37(id: "set.gardens", nameEN: "Hanging Gardens Set", nameAR: "طقم الجنائن المعلقة", price: 5_500, weapon: nil, items: ["background.4", "banner.5", "card.10", "namecolor.6"], sparksBonus: 0),
        Bundle37(id: "set.plasma", nameEN: "Plasma Storm Set", nameAR: "طقم عاصفة البلازما", price: 6_500, weapon: nil, items: ["banner.23", "trail.6", "hud.4", "namecolor.8"], sparksBonus: 0),
        Bundle37(id: "set.lion", nameEN: "Lion Frieze Set", nameAR: "طقم جدارية الأسد", price: 16_000, weapon: nil, items: ["background.8", "banner.10", "card.11", "crosshair.8"], sparksBonus: 0),
    ]
}

// MARK: - Leagues (local now; Game Center recurring boards behind Flags.leaguesGC)

enum League {
    /// Game Center recurring leaderboards (NOT created in App Store Connect yet: needs the owner's OK).
    static let weeklyBoard = "babylon.league.weekly"
    static let seasonBoard = "babylon.league.season"
    static let weekendBoard = "babylon.league.weekend"
    static let names: [(String, String)] = [("Bronze", "برونز"), ("Silver", "فضة"), ("Gold", "ذهب"), ("Platinum", "بلاتين"), ("Diamond", "ماس")]
    static let colors: [UInt32] = [0xCD7F32, 0xC9D2D8, 0xFFC94A, 0x7FE0E8, 0x8FB8FF, 0xB77CFF, 0xFF4F7A]
    /// 0 = Bronze III ... 14 = Diamond I, 15 = Master, 16 = Legend.
    static func tier(_ lp: Int) -> Int {
        if lp >= 2_000 { return 16 }
        if lp >= 1_500 { return 15 }
        return max(0, min(14, lp / 100))
    }
    static func tierName(_ t: Int) -> String {
        if t >= 16 { return T("LEGEND", "أسطورة") }
        if t == 15 { return T("MASTER", "أستاذ") }
        let n = names[t / 3]
        let div = ["III", "II", "I"][t % 3]
        return T(n.0.uppercased(), n.1) + " " + div
    }
    static func color(_ t: Int) -> Color { Color(hex: colors[min(6, t >= 15 ? t - 10 : t / 3)]) }
    /// LP needed for the next division (nil at Legend).
    static func nextAt(_ lp: Int) -> Int? {
        let t = tier(lp)
        if t >= 16 { return nil }
        if t == 15 { return 2_000 }
        if t == 14 { return 1_500 }
        return (t + 1) * 100
    }
    static func floorLP(_ t: Int) -> Int { t >= 16 ? 2_000 : (t == 15 ? 1_500 : t * 100) }
    /// League Points for one run (0 when the run was left early). At most 10 runs a day count.
    static func points(_ r: MatchResult) -> Int {
        guard r.sparks > 0 else { return 0 }   // a run left early pays nothing
        // build 39: League Points come slowly and mostly from wins (the shown tier is also capped by level)
        switch r.mode {
        case .waves, .survival: return min(20, max(0, r.wave - 3) * 2 + (r.isWin ? 4 : 0))
        case .timeAttack: return min(20, r.score / 400)
        case .bossRush: return r.victory ? min(20, 8 + Int(max(0, 240 - r.seconds) / 20)) : min(4, r.kills)
        case .training: return 0
        default: return r.isWin ? 8 : 1
        }
    }
    static func weekKey(_ d: Date) -> String { "W\(StoreRotation.weekIndex(d))" }
    static func seasonKey(_ d: Date) -> String { "S\(StoreRotation.weekIndex(d) / 4)" }
    static func dayKey(_ d: Date) -> String { "D\(StoreRotation.dayIndex(d))" }
    /// Weekend tournament runs Friday 00:00 to Sunday 24:00 UTC.
    static func weekendOpen(_ d: Date) -> Bool {
        let wd = StoreRotation.utc.component(.weekday, from: d)   // 1 = Sunday, 6 = Friday, 7 = Saturday
        return wd == 6 || wd == 7 || wd == 1
    }
    static let weekendTries = 3
    static func seasonEnds(_ d: Date) -> Date {
        let w = StoreRotation.weekIndex(d)
        let next = (w / 4 + 1) * 4
        return Date(timeIntervalSince1970: Double(next) * 604_800 + 345_600)
    }
    /// Soft reset at season end: Legend -> Diamond I, Master -> Diamond II, the rest one tier (3 divisions) down.
    static func softReset(_ lp: Int) -> Int {
        let t = tier(lp)
        if t >= 16 { return 1_400 }
        if t == 15 { return 1_300 }
        return max(0, floorLP(t) - 300)
    }
    /// Season reward by final tier: (Sparks, cosmetic id or nil).
    static func seasonReward(_ t: Int) -> (Int, String?) {
        switch t {
        case 16: return (1_000, "frame.league.7")
        case 15: return (600, "frame.league.6")
        case 12...14: return (350, "frame.league.5")
        case 9...11: return (200, "frame.league.4")
        case 6...8: return (120, "frame.league.3")
        case 3...5: return (60, "frame.league.2")
        default: return (30, "frame.league.1")
        }
    }

    /// Applies one finished run to the league state (pure, unit-tested). Returns LP gained.
    @discardableResult
    static func apply(_ r: MatchResult, to s: inout LeagueState, now: Date = TrustedClock.now(), weekend: Bool = false) -> Int {
        roll(&s, now: now)
        if weekend && weekendOpen(now) && s.tourneyTries < weekendTries {
            s.tourneyTries += 1
            s.tourneyBest = max(s.tourneyBest, r.score)
        }
        guard s.runsToday < 10 else { return 0 }
        let lp = points(r)
        guard lp > 0 else { return 0 }
        s.runsToday += 1
        s.lp += lp
        s.weekLP += lp
        return lp
    }

    /// New day / week / season / weekend bookkeeping.
    static func roll(_ s: inout LeagueState, now: Date) {
        let day = dayKey(now), week = weekKey(now), season = seasonKey(now)
        if s.day != day { s.day = day; s.runsToday = 0 }
        if s.week != week { s.week = week; s.weekLP = 0 }
        if s.tourney != week { s.tourney = week; s.tourneyTries = 0; s.tourneyBest = 0 }
        if s.season != season {
            if !s.season.isEmpty { s.lastSeasonTier = tier(s.lp); s.lp = softReset(s.lp) }
            s.season = season
        }
    }
}

// MARK: - ===== from Cosmetics40.swift =====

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
