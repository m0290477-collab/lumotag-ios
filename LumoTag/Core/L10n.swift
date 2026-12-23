import Foundation

/// Two-language string table (Arabic default, English). Kept in code so both languages ship together
/// and the in-app language switch works instantly without restarting.
enum Lang: String, CaseIterable, Codable {
    case ar, en
    var isRTL: Bool { self == .ar }
    var label: String { self == .ar ? "العربية" : "English" }
}

enum L {
    /// Current language, mirrored from `ProfileStore.settings.lang` so plain functions can read it.
    static var lang: Lang = .ar

    static func t(_ key: String) -> String {
        guard let pair = table[key] else { return key }
        return lang == .ar ? pair.1 : pair.0
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: lang == .ar ? "ar" : "en_US_POSIX"), arguments: args)
    }

    static func has(_ key: String) -> Bool { table[key] != nil }

    // (English, Arabic)
    static let table: [String: (String, String)] = [
        // brand / home
        "app.name": ("Lumo Tag", "لومو تاغ"),
        "app.tagline": ("Light tag in your real room", "لعبة ضوء بالواقع المعزز بغرفتك"),
        "home.solo": ("Solo vs Drones", "فردي ضد الدرونات"),
        "home.solo.sub": ("Waves, bosses and power cores", "موجات وزعماء وطاقات"),
        "home.party": ("Party Match", "لعب جماعي"),
        "home.party.sub": ("2–6 friends in the same room", "من ٢ إلى ٦ أصدقاء بنفس المكان"),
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
        "safety.4": ("Beams are virtual light. Hits land on phones and badges only, never on people.", "الأشعة ضوء افتراضي. الإصابة تنحسب على الأجهزة والشارات بس، مو على الأشخاص."),
        "safety.5": ("Kids play with an adult around. Take a break every 20 minutes.", "الأطفال يلعبون بوجود شخص كبير. خذ استراحة كل ٢٠ دقيقة."),
        "safety.privacy": ("Rear camera only. Everything stays on this iPhone: no recording, no saving, no uploads, no accounts.", "الكاميرا الخلفية بس. كل شي يبقى على جهازك: لا تسجيل ولا حفظ ولا رفع ولا حسابات."),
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
        "common.preview": ("Preview mode — AR needs a real iPhone camera. Drag to look around.", "وضع المعاينة — الواقع المعزز يحتاج كاميرا آيفون حقيقي. اسحب حتى تتلفّت."),

        // lobby
        "lobby.host": ("Host a match", "سوّي غرفة"),
        "lobby.join": ("Join nearby", "انضم لغرفة قريبة"),
        "lobby.code": ("Room code", "رمز الغرفة"),
        "lobby.code.enter": ("Enter 4-letter code", "اكتب الرمز (٤ حروف)"),
        "lobby.searching": ("Looking for rooms nearby…", "ندوّر على غرف قريبة…"),
        "lobby.none": ("No rooms yet. Ask the host to open one and stay close.", "ماكو غرف بعد. خلي المضيف يفتح غرفة وخلّك قريب."),
        "lobby.players": ("Players", "اللاعبين"),
        "lobby.mode": ("Mode", "النمط"),
        "lobby.ffa": ("Free-for-all", "كل واحد لنفسه"),
        "lobby.ffa.sub": ("2–4 players · last shield standing", "٢–٤ لاعبين · آخر درع يبقى يفوز"),
        "lobby.teams": ("Teams 3v3", "فرق ٣ ضد ٣"),
        "lobby.teams.sub": ("Up to 6 · first team to the target", "لحد ٦ · أول فريق يوصل للهدف"),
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
        "loadout.blasters": ("Light blasters", "قاذفات الضوء"),
        "loadout.cores": ("Power cores (pick 2)", "الطاقات (اختار ٢)"),
        "loadout.colors": ("Beam color", "لون الشعاع"),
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
        "rewards.odds": ("Odds: Sparks 60% · Color 25% · XP boost 15%. Earned by playing, never sold.", "الاحتمالات: شرارات ٦٠٪ · لون ٢٥٪ · خبرة ١٥٪. تنكسب باللعب، ما تنباع أبداً."),
        "rewards.got.sparks": ("+%d Sparks", "+%d شرارة"),
        "rewards.got.color": ("New beam color: %@", "لون شعاع جديد: %@"),
        "rewards.got.xp": ("+%d XP", "+%d خبرة"),
        "rewards.achievements": ("Achievements", "الإنجازات"),
        "rewards.free": ("Everything is free. No ads, no purchases.", "كل شي مجاني. لا إعلانات ولا مشتريات."),

        // badge
        "badge.title": ("Your tag badge", "شارتك"),
        "badge.body": ("Optional: print this badge about 15 cm wide (or show it on a tablet) and clip it to your shirt or hold it. Other phones can register hits on it even before the beacons link.", "اختياري: اطبع هالشارة بعرض ١٥ سم تقريباً (أو اعرضها على آيباد) وعلّقها على ملابسك أو امسكها. الأجهزة الثانية تكدر تسجل الإصابة عليها حتى قبل ما ترتبط الإشارات."),
        "badge.share": ("Share / print badge", "شارك أو اطبع الشارة"),

        // settings
        "settings.lang": ("Language", "اللغة"),
        "settings.name": ("Player name", "اسم اللاعب"),
        "settings.sound": ("Sound", "الصوت"),
        "settings.haptics": ("Haptics", "الاهتزاز"),
        "settings.lefty": ("Beam button on the left", "زر الإطلاق على اليسار"),
        "settings.privacy": ("Privacy", "الخصوصية"),
        "settings.privacy.body": ("Lumo Tag collects no data. The rear camera feed is processed on this iPhone only to place AR content and find beacons and badges; frames are never recorded, saved or sent. Party matches talk directly to nearby phones over Apple's peer-to-peer networking; only game messages (names, scores, AR anchors) are exchanged and nothing is stored after the match. No accounts, ads, analytics or tracking.", "لومو تاغ ما يجمع أي بيانات. صورة الكاميرا الخلفية تتعالج على جهازك بس حتى نحط عناصر الواقع المعزز ونلقى الإشارات والشارات، وما تتسجل ولا تتحفظ ولا تنرسل. اللعب الجماعي يتصل مباشرة بالأجهزة القريبة، وتنتقل بس رسائل اللعبة (الأسماء والنقاط ومراسي الواقع المعزز) وما يتحفظ شي بعد المباراة. لا حسابات ولا إعلانات ولا تتبع."),
        "settings.safety": ("Safety rules", "قواعد الأمان"),
        "settings.support": ("Support & privacy page", "صفحة الدعم والخصوصية"),
        "settings.reset": ("Reset progress", "صفّر التقدم"),
        "settings.version": ("Version %@", "الإصدار %@"),
        "settings.credits": ("All art, effects and sounds are original to Lumo Tag.", "كل الرسوم والمؤثرات والأصوات أصلية من لومو تاغ."),

        // stats
        "stats.matches": ("Party matches", "المباريات الجماعية"),
        "stats.wins": ("Wins", "الفوز"),
        "stats.tags": ("Tags landed", "اللمسات"),
        "stats.drones": ("Drones cleared", "الدرونات المطفية"),
        "stats.bestWave": ("Best wave", "أفضل موجة"),
        "stats.bosses": ("Bosses beaten", "الزعماء المهزومين"),
        "stats.accuracy": ("Accuracy", "الدقة"),

        "ar.unsupported": ("This device can't run AR world tracking.", "هذا الجهاز ما يدعم الواقع المعزز."),
        "ar.camera.denied": ("Camera access is off. Turn it on in Settings › Lumo Tag to play in AR.", "صلاحية الكاميرا مطفية. شغّلها من الإعدادات › Lumo Tag حتى تلعب بالواقع المعزز."),
        "ar.limited": ("Move slowly — tracking is warming up", "تحرك على مهل — التتبع دا يجهز"),
    ]
}
