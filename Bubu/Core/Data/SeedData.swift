import Foundation

/// 本地种子数据：21 派 / 14 本书 / 12 门功课 / 人设卡。
/// 书目原文为公版古籍示例节选，白话为自写；正式版全文走后端下发。
enum SeedData {
    static let schools: [School] = [
        // 中国 10
        School(id: "bazi", name: "八字", region: "中国", tagline: "四柱十神大运", inputHint: "农历生日与时辰"),
        School(id: "ziwei", name: "紫微斗数", region: "中国", tagline: "命宫主星十二宫", inputHint: "农历生日与时辰"),
        School(id: "liuyao", name: "六爻", region: "中国", tagline: "纳甲世应六亲", inputHint: "心中所问之事"),
        School(id: "qimen", name: "奇门遁甲", region: "中国", tagline: "九宫八门八神", inputHint: "起局时间与问题"),
        School(id: "meihua", name: "梅花易数", region: "中国", tagline: "体用互变", inputHint: "数字或时间起卦"),
        School(id: "xiaoliuren", name: "小六壬", region: "中国", tagline: "三传落宫", inputHint: "农历月日时"),
        School(id: "cezi", name: "测字", region: "中国", tagline: "笔画取卦", inputHint: "随手写一个字"),
        School(id: "fengshui", name: "风水", region: "中国", tagline: "九运飞星坐向", inputHint: "房屋坐向与户型"),
        School(id: "xingming", name: "姓名", region: "中国", tagline: "笔画五格三才", inputHint: "姓名"),
        School(id: "hepan", name: "合盘", region: "中国", tagline: "双方日主夫妻宫", inputHint: "两个人的生日"),
        // 西方 6
        School(id: "tarot", name: "塔罗", region: "西方", tagline: "78张牌阵", inputHint: "心中所问之事"),
        School(id: "astrology", name: "占星", region: "西方", tagline: "行星星座宫位", inputHint: "出生时间与地点"),
        School(id: "lenormand", name: "雷诺曼", region: "西方", tagline: "36张组合", inputHint: "心中所问之事"),
        School(id: "runes", name: "卢恩符文", region: "西方", tagline: "24符文", inputHint: "心中所问之事"),
        School(id: "numerology", name: "生命灵数", region: "西方", tagline: "灵数与个人年", inputHint: "阳历生日"),
        School(id: "oracle", name: "神谕卡", region: "西方", tagline: "每日指引", inputHint: "心中所问之事"),
        // 印度 2
        School(id: "vedic", name: "吠陀占星", region: "印度", tagline: "纳克沙特拉与大运", inputHint: "出生时间与地点"),
        School(id: "indian-numerology", name: "印度数秘", region: "印度", tagline: "迦勒底数秘", inputHint: "姓名与生日"),
        // 日本 1
        School(id: "kyusei", name: "九星气学", region: "日本", tagline: "本命星与方位", inputHint: "阳历生日"),
        // 玛雅·凯尔特 2
        School(id: "maya", name: "玛雅历", region: "玛雅·凯尔特", tagline: "Kin图腾调性", inputHint: "阳历生日"),
        School(id: "celtic", name: "凯尔特树占", region: "玛雅·凯尔特", tagline: "生日树", inputHint: "阳历生日"),
    ]

    static let regions = ["中国", "西方", "印度", "日本", "玛雅·凯尔特"]

    private static func book(_ id: String, _ title: String, _ layer: String, _ author: String,
                             _ intro: String, _ chapters: [(String, String, String)]) -> Book {
        Book(id: id, title: title, layer: layer, author: author, intro: intro,
             chapters: chapters.enumerated().map {
                 Chapter(id: "\(id)-\($0.offset)", title: $0.element.0,
                         original: $0.element.1, plain: $0.element.2)
             })
    }

    static let books: [Book] = [
        book("zhouyi", "周易", "卜书", "佚名", "群经之首，六十四卦。", [
            ("乾卦", "天行健，君子以自强不息。", "天道运行刚健不息，人也当自强不止。"),
            ("坤卦", "地势坤，君子以厚德载物。", "大地宽厚，人当以深厚德行承载万物。"),
        ]),
        book("meihua-book", "梅花易数", "卜书", "邵雍", "以数起卦，体用断事。", [
            ("起卦", "凡起卦，须静心凝神。", "起卦之前先静心，心不定卦不准。"),
        ]),
        book("zengshan", "增删卜易", "卜书", "野鹤老人", "六爻实占集大成。", [
            ("用神", "用神者，事之主也。", "先定用神，才知道看哪一爻。"),
        ]),
        book("ditiansui", "滴天髓", "卜书", "京图", "八字命理经典。", [
            ("天道", "欲识三元万法宗，先观帝载与神功。", "看命先看天干地支的配合。"),
        ]),
        book("ziping", "子平真诠", "卜书", "沈孝瞻", "格局用神正宗。", [
            ("用神", "八字用神，专求月令。", "用神从月令中取，这是格局派的根本。"),
        ]),
        book("ziwei-book", "紫微斗数全书", "卜书", "陈希夷（托名）", "紫微排盘源头。", [
            ("命宫", "命宫者，一身之主也。", "命宫是全盘的中心，先看命宫。"),
        ]),
        book("qimen-book", "奇门遁甲", "卜书", "佚名", "帝王之学，九宫排局。", [
            ("总纲", "奇门者，奇与门也。", "三奇六仪配八门，排成九宫局。"),
        ]),
        book("daodejing", "道德经", "静心", "老子", "五千言，道法自然。", [
            ("第一章", "道可道，非常道。", "能说出口的道，就不是永恒的道。"),
            ("第八章", "上善若水，水善利万物而不争。", "最高的善像水，滋养万物却不争抢。"),
        ]),
        book("xinjing", "心经", "静心", "玄奘译", "二百六十字，照见五蕴皆空。", [
            ("全文节选", "色即是空，空即是色。", "形相与空性本是一体，不必执着。"),
        ]),
        book("tanjing", "坛经", "静心", "慧能", "禅宗根本典籍。", [
            ("行由品", "本来无一物，何处惹尘埃。", "本性清净，烦恼无处附着。"),
        ]),
        book("liaofan", "了凡四训", "静心", "袁了凡", "命由我作，福自己求。", [
            ("立命之学", "命由我作，福自己求。", "命运自己造，福气自己求。"),
        ]),
        book("caigentan", "菜根谭", "静心", "洪应明", "处世修身格言集。", [
            ("节选", "宠辱不惊，闲看庭前花开花落。", "得失都淡然，看花开花落自在。"),
        ]),
        book("zhuangzi", "庄子", "哲学", "庄子", "逍遥齐物，自由之书。", [
            ("逍遥游", "北冥有鱼，其名为鲲。", "大鹏起于北冥，志在九万里。"),
            ("齐物论", "天地与我并生，而万物与我为一。", "人与天地万物本是一体。"),
        ]),
        book("lunyu", "论语", "哲学", "孔子弟子", "仁者爱人，为学做人。", [
            ("学而", "学而时习之，不亦说乎。", "学了又时常温习，不是很快乐吗。"),
        ]),
    ]

    static let courses: [Course] = [
        Course(id: "baduanjin", name: "八段锦", category: "中国功法", minutes: 12,
               intro: "国家体育总局推广版，八式调身调息。",
               steps: ["两手托天理三焦", "左右开弓似射雕", "调理脾胃须单举", "五劳七伤往后瞧",
                       "摇头摆尾去心火", "两手攀足固肾腰", "攒拳怒目增气力", "背后七颠百病消"]),
        Course(id: "wuqinxi", name: "五禽戏", category: "中国功法", minutes: 15,
               intro: "华佗五禽，虎鹿熊猿鸟。",
               steps: ["虎戏", "鹿戏", "熊戏", "猿戏", "鸟戏"]),
        Course(id: "yijinjing", name: "易筋经", category: "中国功法", minutes: 18,
               intro: "伸筋拔骨，十二势。",
               steps: ["韦驮献杵", "横担降魔杵", "掌托天门", "摘星换斗", "倒拽九牛尾", "出爪亮翅"]),
        Course(id: "taiji", name: "太极", category: "中国功法", minutes: 20,
               intro: "起势云手，松沉缓慢。",
               steps: ["起势", "野马分鬃", "白鹤亮翅", "搂膝拗步", "手挥琵琶", "倒卷肱", "云手", "收势"]),
        Course(id: "zhanzhuang", name: "站桩", category: "中国功法", minutes: 10,
               intro: "浑圆桩，站出内劲。",
               steps: ["双脚与肩同宽", "膝微屈", "双手抱球", "沉肩坠肘", "呼吸自然", "收功"]),
        Course(id: "paibaxu", name: "拍八虚", category: "中国功法", minutes: 8,
               intro: "拍打八处关节窝，疏通气血。",
               steps: ["拍肘窝", "拍腋窝", "拍腹股沟", "拍腘窝", "左右各一组"]),
        Course(id: "yoga-morning", name: "瑜伽·晨起", category: "瑜伽", minutes: 10,
               intro: "唤醒身体的晨间序列。",
               steps: ["猫牛式", "下犬式", "拜日式", "战士一式", "山式站立"]),
        Course(id: "yoga-sleep", name: "瑜伽·睡前", category: "瑜伽", minutes: 12,
               intro: "放松神经，助眠序列。",
               steps: ["婴儿式", "仰卧扭转", "靠墙抬腿", "摊尸式"]),
        Course(id: "yoga-neck", name: "瑜伽·肩颈", category: "瑜伽", minutes: 8,
               intro: "久坐肩颈缓解。",
               steps: ["颈部侧屈", "肩部绕环", "鹰式手臂", "开胸伸展"]),
        Course(id: "breath478", name: "478呼吸", category: "呼吸冥想", minutes: 5,
               intro: "吸4秒、屏7秒、呼8秒。",
               steps: ["吸气4秒", "屏息7秒", "呼气8秒", "重复4轮"]),
        Course(id: "meditation", name: "静坐冥想", category: "呼吸冥想", minutes: 10,
               intro: "观呼吸，不评判。",
               steps: ["坐稳闭眼", "注意呼吸进出", "走神就回来", "睁眼收功"]),
        Course(id: "sleep-sound", name: "助眠放松", category: "呼吸冥想", minutes: 15,
               intro: "身体扫描，逐段放松。",
               steps: ["从脚趾开始", "逐段向上放松", "呼吸放缓", "沉入睡眠"]),
    ]

    static let personas: [PersonaCard] = [
        PersonaCard(id: "ouhuang", title: "欧皇", line: "今天运气站在你这边，别浪费。"),
        PersonaCard(id: "feiqiu", title: "非酋", line: "今天宜躺平，抽卡免谈。"),
        PersonaCard(id: "xianyanbao", title: "显眼包", line: "今天你就是人群焦点，收着点。"),
        PersonaCard(id: "cuipi", title: "脆皮", line: "电量不足，今天对自己好一点。"),
        PersonaCard(id: "malou", title: "吗喽", line: "吗喽的命也是命，今天摸鱼有理。"),
        PersonaCard(id: "foxi", title: "佛系", line: "随缘就好，今天不强求。"),
        PersonaCard(id: "juwang", title: "卷王", line: "状态拉满，今天适合冲一把。"),
        PersonaCard(id: "tangping", title: "躺平", line: "躺平也是一种修行，今天歇了。"),
    ]

    /// 今日人设：按日期确定性抽取。
    static func personaOfDay(date: Date = Date()) -> PersonaCard {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return personas[((day % personas.count) + personas.count) % personas.count]
    }
}
