import Foundation

/// String tables. English and Arabic are written in code (both ship together and the in-app switch is instant);
/// build 27 ships the 14 other languages: their text comes from Resources/tr27.json (offline machine translation of
/// the English plus a hand-checked glossary, keyed by the English text / template), anything missing falls back to English.
enum Lang: String, CaseIterable, Codable {
    case en, ar
    case id, ja, ru, de, fr, it
    case zhHans = "zh-Hans", zhHant = "zh-Hant"
    case ko, vi, pl, ms, ur, bn
    /// Build 27 (owner 2026-12-28): all 16 languages are translated and can be picked (no "Coming soon" state).
    var available: Bool { true }
    /// This language if it can be played now, otherwise English.
    var playable: Lang { available ? self : .en }
    static var selectable: [Lang] { allCases.filter(\.available) }
    /// Right-to-left scripts (Arabic, Urdu).
    var isRTL: Bool { self == .ar || self == .ur }
    /// The language's own name (shown in the picker).
    var label: String {
        switch self {
        case .en: return "English"
        case .ar: return "العربية"
        case .id: return "Bahasa Indonesia"
        case .ja: return "日本語"
        case .ru: return "Русский"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .it: return "Italiano"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .ko: return "한국어"
        case .vi: return "Tiếng Việt"
        case .pl: return "Polski"
        case .ms: return "Bahasa Melayu"
        case .ur: return "اردو"
        case .bn: return "বাংলা"
        }
    }
    /// English name (second line in the picker).
    var englishName: String {
        switch self {
        case .en: return "English"
        case .ar: return "Arabic"
        case .id: return "Indonesian"
        case .ja: return "Japanese"
        case .ru: return "Russian"
        case .de: return "German"
        case .fr: return "French"
        case .it: return "Italian"
        case .zhHans: return "Chinese (Simplified)"
        case .zhHant: return "Chinese (Traditional)"
        case .ko: return "Korean"
        case .vi: return "Vietnamese"
        case .pl: return "Polish"
        case .ms: return "Malay"
        case .ur: return "Urdu"
        case .bn: return "Bengali"
        }
    }
    /// Locale for numbers and dates.
    var localeID: String {
        switch self {
        case .en: return "en_US_POSIX"
        case .zhHans: return "zh_Hans"
        case .zhHant: return "zh_Hant"
        default: return rawValue
        }
    }
    /// First launch: the device's preferred language when we have it, else English.
    static var deviceDefault: Lang { match(Locale.preferredLanguages).playable }
    static func match(_ preferred: [String]) -> Lang {
        for p in preferred {
            let lp = p.lowercased()
            if lp.hasPrefix("zh") {
                if lp.contains("hant") || lp.contains("-tw") || lp.contains("-hk") || lp.contains("-mo") { return .zhHant }
                return .zhHans
            }
            if lp.hasPrefix("nb") || lp.hasPrefix("no") { continue }
            if lp.hasPrefix("in") { return .id }    // old code for Indonesian
            let code = String(lp.split(separator: "-").first ?? Substring(lp))
            if let l = Lang(rawValue: code) { return l }
        }
        return .en
    }
}

enum L {
    /// Current language, mirrored from `ProfileStore.settings.lang` so plain functions can read it.
    static var lang: Lang = .ar

    /// Build 27: translations for the 14 added languages, [lang: [english text: translated text]].
    static let extra: [String: [String: String]] = {
        guard let u = Bundle.main.url(forResource: "tr27", withExtension: "json"), let d = try? Data(contentsOf: u),
              let m = try? JSONDecoder().decode([String: [String: String]].self, from: d) else { return [:] }
        return m
    }()

    /// The English text in the current language (one of the 14 added ones), or the English text itself.
    static func tr(_ english: String) -> String {
        guard lang != .en, lang != .ar, let t = extra[lang.rawValue]?[english], !t.isEmpty else { return english }
        return t
    }

    /// Build 27: an English template with {0}, {1} ... for `args` (from `cond ? "عربي \(x)" : "English \(x)"`), in the
    /// current added language when translated, else the English with the values put back in.
    static func trf(_ template: String, _ args: String...) -> String {
        var out = template
        if lang != .en, lang != .ar, let t = extra[lang.rawValue]?[template], !t.isEmpty { out = t }
        for (i, a) in args.enumerated() { out = out.replacingOccurrences(of: "{\(i)}", with: a) }
        return out
    }

    /// True when the current added language has its own text for this English (tests / coverage).
    static func translated(_ english: String, in l: Lang) -> Bool { extra[l.rawValue]?[english].map { !$0.isEmpty } ?? false }

    /// Build 26: an English / Arabic pair written in code (`isAr ? arabic : english` before build 26). Arabic when
    /// `isAr`, English in English, else the added language's text for the English template `key` (the English with
    /// {0}, {1} ... for its interpolated values `args`), falling back to the English.
    static func p(_ isAr: Bool, _ en: String, _ ar: String, k key: String? = nil, _ args: String...) -> String {
        if isAr { return ar }
        if lang == .en || lang == .ar { return en }
        guard let t = extra[lang.rawValue]?[key ?? en], !t.isEmpty else { return en }
        if args.isEmpty { return t }
        var out = t
        for (i, a) in args.enumerated() { out = out.replacingOccurrences(of: "{\(i)}", with: a) }
        return out
    }

    static func t(_ key: String) -> String {
        guard let pair = table[key] else { return key }
        if lang == .ar { return pair.1 }
        return tr(pair.0)
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: lang.localeID == "en_US_POSIX" ? "en_US_POSIX" : lang.localeID), arguments: args)
    }

    static func has(_ key: String) -> Bool { table[key] != nil }

    // (English, Arabic)
    static let table: [String: (String, String)] = [
        // brand / home
        "app.name": (Brand.nameEN, Brand.nameAR),
        "app.tagline": ("AR battles in your own room", "معارك واقع معزز بغرفتك"),
        "home.solo": ("Solo vs Drones", "فردي ضد الدرونات"),
        "home.solo.sub": ("Waves, bosses and power cores", "موجات وزعماء وطاقات"),
        "home.party": ("Party Match", "لعب جماعي"),
        "home.party.sub": ("2–6 friends in the same room", "من 2 إلى 6 أصدقاء بنفس المكان"),
        "home.practice": ("Practice Range", "ساحة التدريب"),
        "home.practice.sub": ("Warm up on floating rings", "تمرّن على حلقات طايرة"),
        "home.loadout": ("Loadout", "العتاد"),
        "home.rewards": ("Rewards", "المكافآت"),
        "home.badge": ("My Badge", "شارتي"),
        "home.settings": ("Settings", "الإعدادات"),
        "home.level": ("Level %d", "المستوى %d"),
        "home.daily.ready": ("Daily reward ready", "مكافأة اليوم جاهزة"),
        "home.stats": ("Stats", "الإحصائيات"),

        // safety
        "safety.title": ("Play safe", "العب بأمان"),
        "safety.1": ("Play in an open, clear space. Move furniture and keep away from stairs, pools and roads.", "العب بمكان مفتوح وفاضي. بعّد الأثاث وابتعد عن الدرج والمسابح والشوارع."),
        "safety.2": ("Stay in your spot. Turn to aim — no running or jumping.", "ابقى بمكانك ولف حتى تنشّن — لا ركض ولا قفز."),
        "safety.3": ("Only play with friends who joined the match. Never point your phone at strangers or people who aren't playing.", "العب بس ويا الأصدقاء اللي داخلين اللعبة. لا توجّه جهازك على ناس غرباء أو ناس مو لاعبين."),
        "safety.4": ("Beams are virtual light: nothing leaves your device. Play with friends only, in a private space.", "الأشعة ضوء افتراضي: ولا شي يطلع من جهازك. العب ويا أصدقائك بس، بمكان خاص."),
        "safety.5": ("Take a break every 20 minutes. Stop at once if you feel dizzy, sick or unwell.", "خذ استراحة كل 20 دقيقة. وقّف فوراً إذا دخت أو حسّيت بتعب أو ضيق."),
        "safety.6": ("Flashing lights: the game has bright flashes and light effects. If you have epilepsy or are sensitive to flashing lights, ask a doctor before playing.", "أضواء وامضة: اللعبة بيها ومضات وتأثيرات ضوء قوية. إذا عندك صرع أو تتأثر بالأضواء الوامضة، اسأل طبيب قبل ما تلعب."),
        "safety.7": ("Never play while driving, cycling or walking near traffic. Don't aim at strangers, the police, or in public places.", "لا تلعب أبداً وإنت تسوق أو راكب دراجة أو ماشي قرب الشارع. لا تصوّب على ناس غرباء أو على الشرطة أو بالأماكن العامة."),
        "safety.privacy": ("Rear camera only. Everything stays on this device: no recording, no saving, no uploads, no accounts.", "الكاميرا الخلفية بس. كل شي يبقى على جهازك: لا تسجيل ولا حفظ ولا رفع ولا حسابات."),
        "safety.agree": ("I understand — let's play", "فهمت — يلا نلعب"),

        // common
        "common.back": ("Back", "رجوع"),
        "common.close": ("Close", "إغلاق"),
        "common.start": ("Start", "ابدأ"),
        "common.leave": ("Leave", "خروج"),
        "common.done": ("Done", "تم"),
        "common.continue": ("Continue", "استمر"),
        "common.locked": ("Unlocks at level %d", "ينفتح بالمستوى %d"),
        "common.equip": ("Equip", "جهّز"),
        "common.equipped": ("Equipped", "مجهّز"),
        "common.sparks": ("Sparks", "شرارات"),
        "common.on": ("On", "شغّال"),
        "common.off": ("Off", "طافي"),
        "common.preview": ("Preview mode — AR needs a real device camera. Drag to look around.", "وضع المعاينة — الواقع المعزز يحتاج كاميرا جهاز حقيقي. اسحب حتى تتلفّت."),

        // lobby
        "lobby.host": ("Host a match", "سوّي غرفة"),
        "lobby.join": ("Join nearby", "انضم لغرفة قريبة"),
        "lobby.code": ("Room code", "رمز الغرفة"),
        "lobby.code.enter": ("Enter 4-letter code", "اكتب الرمز (4 حروف)"),
        "lobby.searching": ("Looking for rooms nearby…", "ندوّر على غرف قريبة…"),
        "lobby.none": ("No rooms yet. Ask the host to open one and stay close.", "ماكو غرف بعد. خلي المضيف يفتح غرفة وخلّك قريب."),
        "lobby.players": ("Players", "اللاعبين"),
        "lobby.mode": ("Mode", "النمط"),
        "lobby.ffa": ("Free-for-all", "كل واحد لنفسه"),
        "lobby.ffa.sub": ("2–4 players · 500 HP · last one standing", "2–4 لاعبين · 500 صحة · آخر واحد يبقى يفوز"),
        "lobby.teams": ("Teams 3v3", "فرق 3 ضد 3"),
        "lobby.teams.sub": ("Up to 6 (3v3) · team elimination", "لحد 6 (3 ضد 3) · إقصاء الفريق"),
        "lobby.fair": ("Fair play (base gear, no power-ups)", "لعب عادل (عتاد أساسي بدون طاقات)"),
        "lobby.time": ("Time limit", "الوقت"),
        "lobby.target": ("Team target", "هدف الفريق"),
        "lobby.waiting": ("Waiting for the host to start…", "ننتظر المضيف يبدأ…"),
        "lobby.start": ("Start match", "ابدأ المباراة"),
        "lobby.need": ("Need at least 2 players", "تحتاج لاعبين اثنين على الأقل"),
        "lobby.full": ("Room is full for this mode", "الغرفة مليانة لهذا النمط"),
        "lobby.team.a": ("Team Aurora", "فريق الشفق"),
        "lobby.team.b": ("Team Ember", "فريق الجمرة"),
        "lobby.swap": ("Switch team", "بدّل الفريق"),
        "lobby.you": ("you", "إنت"),
        "lobby.host.tag": ("host", "المضيف"),
        "lobby.hostLeft": ("The host left the room.", "المضيف طلع من الغرفة."),
        "lobby.nearby": ("Rooms nearby", "غرف قريبة"),
        "lobby.offline": ("No internet needed — phones talk directly.", "ما يحتاج إنترنت — الأجهزة تتكلم مباشرة."),

        // match
        "match.sync.title": ("Link up", "ربط الأجهزة"),
        "match.sync.body": ("Everyone: stand together and slowly scan the same floor and walls for a few seconds. Glowing beacons appear over linked phones. Printed badges work right away.", "كل اللاعبين: وقفوا سوا وامسحوا نفس الأرضية والحيطان على مهل لكم ثانية. راح تطلع إشارات مضوية فوق الأجهزة المربوطة. الشارات المطبوعة تشتغل فوراً."),
        "match.sync.linked": ("Linked %d of %d", "مربوط %d من %d"),
        "match.sync.go": ("Begin", "ابدأ"),
        "match.sync.wait": ("Waiting for host…", "ننتظر المضيف…"),
        "match.fire": ("BEAM", "إطلاق"),
        "match.focus": ("FOCUS", "تركيز"),
        "match.shield": ("Shield", "الدرع"),
        "match.heat": ("Heat", "الحرارة"),
        "match.overheat": ("Overheated!", "سخن!"),
        "match.tagged.you": ("You were tagged — recharging", "انلمست — دا يتشحن الدرع"),
        "match.out.you": ("You're out — cheer your friends on!", "طلعت — شجّع أصحابك!"),
        "match.feed": ("%@ tagged %@", "%@ لمس %@"),
        "match.hit": ("Hit!", "إصابة!"),
        "match.guard": ("Guarded", "محمي"),
        "match.time": ("Time", "الوقت"),
        "match.win.you": ("You win!", "فزت!"),
        "match.win": ("%@ wins!", "فاز %@!"),
        "match.win.team": ("%@ wins!", "فاز %@!"),
        "match.draw": ("Draw!", "تعادل!"),
        "match.rematch": ("Back to lobby", "ارجع للغرفة"),
        "match.results": ("Results", "النتائج"),
        "match.tags": ("Tags", "اللمسات"),
        "match.xp": ("+%d XP", "+%d خبرة"),
        "match.sparks": ("+%d Sparks", "+%d شرارة"),
        "match.glare": ("Glare!", "وهج!"),

        // solo
        "solo.wave": ("Wave %d", "الموجة %d"),
        "solo.boss": ("Boss: %@", "الزعيم: %@"),
        "solo.pick": ("Choose a power core", "اختار طاقة"),
        "solo.over": ("Run over", "انتهت الجولة"),
        "solo.best": ("Best wave %d", "أفضل موجة %d"),
        "solo.score": ("Score %d", "النقاط %d"),
        "solo.again": ("Play again", "العب مرة ثانية"),
        "solo.home": ("Home", "الرئيسية"),
        "solo.pause": ("Paused", "متوقف"),
        "solo.resume": ("Resume", "كمّل"),
        "solo.cache": ("Prism Cache earned!", "حصلت على صندوق موشور!"),
        "solo.surge": ("Surge wave!", "موجة اندفاع!"),
        "practice.score": ("Rings %d", "الحلقات %d"),

        // loadout
        "loadout.blasters": ("Taggers", "الأسلحة"),
        "loadout.cores": ("Power cores (pick 2)", "الطاقات (اختار 2)"),
        "loadout.colors": ("Beam colour", "لون الشعاع"),
        "loadout.tune": ("Tune (+%d)", "تطوير (+%d)"),
        "loadout.tune.cost": ("Tune for %d Sparks", "طوّر بـ %d شرارة"),
        "loadout.tune.max": ("Fully tuned", "مطوّر بالكامل"),
        "loadout.power": ("Power", "القوة"),
        "loadout.rate": ("Rate", "السرعة"),
        "loadout.cool": ("Cooling", "التبريد"),
        "loadout.assist": ("Aim help", "مساعدة التنشين"),

        // rewards
        "rewards.daily": ("Daily streak", "سلسلة الأيام"),
        "rewards.claim": ("Claim", "استلم"),
        "rewards.claimed": ("Come back tomorrow", "ارجع باچر"),
        "rewards.day": ("Day %d", "اليوم %d"),
        "rewards.caches": ("Prism Caches: %d", "صناديق الموشور: %d"),
        "rewards.open": ("Open a cache", "افتح صندوق"),
        "rewards.odds": ("Odds: Sparks 60% · Color 25% · XP boost 15%. Earned by playing, never sold.", "الاحتمالات: شرارات 60٪ · لون 25٪ · خبرة 15٪. تنكسب باللعب، ما تنباع أبداً."),
        "rewards.got.sparks": ("+%d Sparks", "+%d شرارة"),
        "rewards.got.color": ("New beam color: %@", "لون شعاع جديد: %@"),
        "rewards.got.xp": ("+%d XP", "+%d خبرة"),
        "rewards.achievements": ("Achievements", "الإنجازات"),
        "rewards.free": ("No ads. Weapons and modes unlock by playing; Pro packs are optional looks.", "بدون إعلانات. الأسلحة والأوضاع تنفتح باللعب؛ أطقم Pro شكليات اختيارية."),

        // badge
        "badge.title": ("Your tag badge", "شارتك"),
        "badge.body": ("Optional: print this badge about 15 cm wide (or show it on a tablet) and clip it to your shirt or hold it. Other phones can register hits on it even before the beacons link.", "اختياري: اطبع هالشارة بعرض 15 سم تقريباً (أو اعرضها على آيباد) وعلّقها على ملابسك أو امسكها. الأجهزة الثانية تكدر تسجل الإصابة عليها حتى قبل ما ترتبط الإشارات."),
        "badge.share": ("Share / print badge", "شارك أو اطبع الشارة"),

        // settings
        "settings.lang": ("Language", "اللغة"),
        "settings.name": ("Player name", "اسم اللاعب"),
        "settings.sound": ("Sound", "الصوت"),
        "settings.haptics": ("Haptics", "الاهتزاز"),
        "settings.lefty": ("Swap controls (main fire on the left)", "اعكس الأزرار (زر الرمي الرئيسي يسار)"),
        "settings.privacy": ("Privacy", "الخصوصية"),
        "settings.privacy.body": ("Babylon AR collects no data. The rear camera feed is processed on this device only to place AR content and find beacons and badges; frames are never recorded, saved or sent. Party matches talk directly to nearby phones over Apple's peer-to-peer networking; only game messages (names, scores, AR anchors) are exchanged and nothing is stored after the match. No accounts, ads, analytics or tracking.", "بابل ما يجمع أي بيانات. صورة الكاميرا الخلفية تتعالج على جهازك بس حتى نحط عناصر الواقع المعزز ونلقى الإشارات والشارات، وما تتسجل ولا تتحفظ ولا تنرسل. اللعب الجماعي يتصل مباشرة بالأجهزة القريبة، وتنتقل بس رسائل اللعبة (الأسماء والنقاط ومراسي الواقع المعزز) وما يتحفظ شي بعد المباراة. لا حسابات ولا إعلانات ولا تتبع."),
        "settings.safety": ("Safety rules", "قواعد الأمان"),
        "settings.support": ("Support & privacy page", "صفحة الدعم والخصوصية"),
        "settings.reset": ("Reset progress", "صفّر التقدم"),
        "settings.version": ("Version %@", "الإصدار %@"),
        "settings.credits": ("See Help › Credits & licences.", "شوف المساعدة › الحقوق والتراخيص."),

        // stats
        "stats.matches": ("Party matches", "المباريات الجماعية"),
        "stats.wins": ("Wins", "الفوز"),
        "stats.tags": ("Tags landed", "اللمسات"),
        "stats.drones": ("Drones cleared", "الدرونات المطفية"),
        "stats.bestWave": ("Best wave", "أفضل موجة"),
        "stats.bosses": ("Bosses beaten", "الزعماء المهزومين"),
        "stats.accuracy": ("Accuracy", "الدقة"),

        // round 2: landscape shell, armory, store, standings, settings tabs
        "tab.home": ("Home", "الرئيسية"),
        "tab.armory": ("Armory", "الأسلحة"),
        "tab.standings": ("Standings", "الترتيب"),
        "tab.store": ("Store", "المتجر"),
        "tab.progress": ("Progress", "التقدم"),
        "home.armory": ("Armory", "الأسلحة"),
        "home.play": ("PLAY", "العب"),
        "home.secondary": ("Secondary", "السلاح الثاني"),
        "mode.choose": ("Choose mode", "اختار النمط"),
        "check.title": ("Check your surroundings", "تأكد من المكان حولك"),
        "check.1": ("My space is open, well lit and clear of stairs, traffic, water and fragile things.", "المكان مفتوح ومضوي وما بيه درج ولا سيارات ولا مي ولا أغراض تنكسر."),
        "check.2": ("Everyone in view is playing and knows the game is on.", "كل اللي بالمكان داخلين اللعبة ويدرون بيها."),
        "check.3": ("I'll watch where I'm going: no running, no roads.", "راح أنتبه وين أمشي: لا ركض ولا شوارع."),
        "check.drive": ("Never play while driving or in a moving vehicle.", "لا تلعب أبداً وانت سايق أو بسيارة ماشية."),
        "check.4": ("Flashing lights: if you or your family have a history of seizures, ask a doctor first.", "أضواء وامضة: إذا عندك أو عند أهلك تاريخ نوبات صرع، اسأل الطبيب أول."),
        "check.5": ("Shots are virtual light. They only count on the glowing beacon over a phone or a printed badge.", "الطلقات ضوء افتراضي. تنحسب بس على الإشارة اللي فوق الجهاز أو الشارة المطبوعة."),
        "check.agree": ("I AGREE", "موافق"),
        "common.lv": ("Lv %d", "مستوى %d"),
        "common.preview.short": ("Preview (Simulator) — drag to look", "معاينة — اسحب حتى تتلفّت"),
        "armory.primary": ("Primary", "الأساسي"),
        "armory.secondary": ("Secondary", "الثاني"),
        "armory.kit": ("Field kit", "عدّة الميدان"),
        "armory.colors.hint": ("Beam colour of your shots. More colours in the Store.", "لون خط الشعاع. ألوان أكثر بالمتجر."),
        "stat.damage": ("Damage", "الضرر"),
        "stat.rate": ("Fire rate", "سرعة الرمي"),
        "stat.range": ("Range", "المدى"),
        "stat.reload": ("Recharge", "إعادة الشحن"),
        "stat.mag": ("Charge", "الشحنة"),
        "stat.handling": ("Handling", "الثبات"),
        "store.finishes": ("Finishes", "الطلاءات"),
        "store.tracers": ("Beams", "ألوان الأشعة"),
        "store.effects": ("Tag effects", "مؤثرات الإصابة"),
        "store.rewards": ("Rewards", "المكافآت"),
        "store.free": ("All weapons, modes and upgrades unlock with Sparks earned by playing. Pro packs are optional paid looks; Spark packs are optional shortcuts.", "كل الأسلحة والأوضاع والترقيات تنفتح بالشرارات اللي تكسبها باللعب. أطقم Pro شكليات مدفوعة اختيارية، وحزم الشرارات اختصارات اختيارية."),
        "store.shop": ("Babylon Shop", "سوق بابل"),
        "store.got": ("Unlocked: %@", "انفتح: %@"),
        "spin.title": ("Daily spin", "عجلة اليوم"),
        "spin.body": ("One free spin every day. Every slot is a prize.", "لفة مجانية كل يوم. كل خانة بيها جائزة."),
        "spin.go": ("SPIN", "لِف"),
        "spin.spinning": ("Spinning…", "دا تلف…"),
        "spin.done": ("Come back tomorrow", "ارجع باچر"),
        "spin.ready": ("Daily spin ready", "عجلة اليوم جاهزة"),
        "spin.won": ("You won %@", "ربحت %@"),
        "standings.solo": ("Solo", "فردي"),
        "standings.squads": ("Squads", "فرق"),
        "standings.local": ("Saved on this device only", "محفوظ على جهازك بس"),
        "standings.player": ("Player", "اللاعب"),
        "standings.score": ("Score", "النقاط"),
        "standings.matches": ("%d matches", "%d مباراة"),
        "standings.empty": ("Play a solo run to set your first record.", "العب جولة فردي حتى تسجل أول رقم."),
        "lobby.create": ("CREATE ROOM", "سوّي غرفة"),
        "lobby.joinBtn": ("Join", "انضم"),
        "lobby.scan": ("Find rooms", "دوّر غرف"),
        "lobby.fair.short": ("Fair play", "لعب عادل"),
        "lobby.invite": ("Invite: share the code", "ادعُ: شارك الرمز"),
        "lobby.ready": ("READY", "جاهز"),
        "lobby.ready.on": ("READY ✓", "جاهز ✓"),
        "match.alive": ("%d in play", "%d باللعب"),
        "settings.music": ("Music", "الموسيقى"),
        "settings.tab.account": ("Account", "الحساب"),
        "settings.tab.safety": ("Safety", "الأمان"),
        "settings.tab.game": ("Game", "اللعبة"),
        "settings.tab.alerts": ("Alerts", "التنبيهات"),
        "settings.tab.privacy": ("Privacy", "الخصوصية"),
        "settings.tab.help": ("Help", "المساعدة"),
        "settings.account.local": ("Your profile lives on this device. No sign-in, no account, nothing uploaded.", "ملفك محفوظ على جهازك. بدون تسجيل دخول ولا حساب ولا رفع أي شي."),
        "settings.alerts.body": ("Babylon AR only sends the optional daily-gift reminder you can turn on in Settings, and never runs in the background.", "بابل يرسل بس تذكير هدية اليوم الاختياري اللي تشغله من الإعدادات، وما يشتغل بالخلفية."),
        "settings.safety.age": ("Rated 17+. Imaginary sci-fi light gear, light effects only.", "التصنيف 17+. عتاد ضوئي خيالي، وتأثيرات ضوئية بس."),
        "help.1": ("Solo: aim at the drones and press either fire button. Hit the glowing core for bonus damage. Bosses every 5 waves.", "فردي: صوّب على الدرونات واضغط أي زر رمي. اضرب النواة المضوية لضرر أكبر. زعيم كل 5 موجات."),
        "help.2": ("Aim button zooms in; the Light lance has a lens. Recharge with the circular-arrows button; switch gear with the gear card.", "زر التنشين يقرّب، ورمح الضوء بيه عدسة. اشحن بزر الأسهم الدائرية، وبدّل العتاد من كرت العتاد."),
        "help.3": ("Party: one phone creates a room, others join nearby or with the 4-letter code. Scan the same floor to link, then aim at your friend's body and fire. The camera checks a real player is under the crosshair, so bystanders and mirrors never count.", "جماعي: جهاز يسوي غرفة والباقي ينضمون من القريبين أو بالرمز. امسحوا نفس الأرضية حتى ترتبطون، وبعدين صوّب على جسم صاحبك واضرب. الكاميرا تتأكد إن اللي بالنص لاعب حقيقي، فالمارّة والمراية ما تنحسب."),
        "help.4": ("Gadgets: robot and drone modes give you one gadget per match, such as the pulse orb or shield disc (button above the left controls). Not linking? Show your badge (Account › My Badge).", "الأدوات: بأنماط الروبوتات والدرونات تاخذ أداة وحدة بكل جولة، مثل كرة النبض أو قرص الدرع (الزر فوق أزرار اليسار). ما يرتبط؟ راوي شارتك (الحساب › شارتي)."),
        "credits.title": ("Credits & licences", "الحقوق والتراخيص"),
        "ar.unsupported": ("This device can't run AR world tracking.", "هذا الجهاز ما يدعم الواقع المعزز."),
        "ar.camera.denied": ("Camera access is off. Turn it on in Settings › Babylon AR to play in AR.", "صلاحية الكاميرا مطفية. شغّلها من الإعدادات › بابل حتى تلعب بالواقع المعزز."),
        "ar.limited": ("Move slowly — tracking is warming up", "تحرك على مهل — التتبع دا يجهز"),
    ]
}
