import Foundation

/// 本地确定性计算示例：八字四柱（节气近似）与塔罗抽牌（种子确定）。
/// 正式版排盘走后端 API（见 APIClient），本地实现保证离线可玩、同输入同结果。
enum Calc {
    static let stems = ["甲","乙","丙","丁","戊","己","庚","辛","壬","癸"]
    static let branches = ["子","丑","寅","卯","辰","巳","午","未","申","酉","戌","亥"]

    static func pillar(_ index: Int) -> String {
        let i = ((index % 60) + 60) % 60
        return stems[i % 10] + branches[i % 12]
    }

    /// 四柱：年柱以立春近似（2月4日）分界；月柱按节气月近似；日柱以 2000-01-01 戊午日为锚点；时柱按日干起子时。
    static func fourPillars(solar: Date, hourBranchIndex: Int) -> (year: String, month: String, day: String, hour: String) {
        let cal = Calendar(identifier: .gregorian)
        var year = cal.component(.year, from: solar)
        let month = cal.component(.month, from: solar)
        let day = cal.component(.day, from: solar)
        if month == 1 || (month == 2 && day < 4) { year -= 1 }
        let yearIndex = year - 1984            // 1984 = 甲子年
        // 节气月：寅月起于立春（约2月4日），逐月顺推（近似交节日）
        let termDays = [6, 4, 6, 5, 6, 6, 7, 8, 8, 8, 7, 7] // 各月节气日近似
        var solarMonthIndex = month - 2        // 2月=寅月(0)
        if day < termDays[month - 1] { solarMonthIndex -= 1 }
        solarMonthIndex = ((solarMonthIndex % 12) + 12) % 12
        let yearStem = ((yearIndex % 10) + 10) % 10
        let monthStemStart = [2, 4, 6, 8, 0][yearStem % 5]  // 甲己之年丙作首…
        let monthStem = (monthStemStart + solarMonthIndex) % 10
        let monthBranch = (2 + solarMonthIndex) % 12
        let monthPillar = stems[monthStem] + branches[monthBranch]

        let anchor = cal.date(from: DateComponents(year: 2000, month: 1, day: 1))!
        let startOfDay = cal.startOfDay(for: solar)
        let diff = cal.dateComponents([.day], from: anchor, to: startOfDay).day ?? 0
        let dayIndex = 54 + diff               // 2000-01-01 = 戊午（干支序54）
        let dayStem = ((dayIndex % 10) + 10) % 10
        let hourStemStart = [0, 2, 4, 6, 8][dayStem % 5]   // 甲己还加甲…
        let hourStem = (hourStemStart + hourBranchIndex) % 10
        let hourPillar = stems[hourStem] + branches[hourBranchIndex % 12]

        return (pillar(yearIndex), monthPillar, pillar(dayIndex), hourPillar)
    }

    // MARK: - 塔罗（78张，问题+日期种子确定）

    static let tarotDeck: [String] = {
        let major = ["愚者","魔术师","女祭司","女皇","皇帝","教皇","恋人","战车","力量","隐者",
                     "命运之轮","正义","倒吊人","死神","节制","恶魔","高塔","星星","月亮","太阳","审判","世界"]
        let suits = ["权杖","圣杯","宝剑","星币"]
        let ranks = ["一","二","三","四","五","六","七","八","九","十","侍从","骑士","王后","国王"]
        return major + suits.flatMap { suit in ranks.map { suit + $0 } }
    }()

    struct TarotDraw: Identifiable {
        let id = UUID()
        let card: String
        let reversed: Bool
        let position: String
    }

    static func drawTarot(question: String, count: Int = 3, date: Date = Date()) -> [TarotDraw] {
        let dayKey = Calendar.current.startOfDay(for: date).timeIntervalSince1970
        var seed = UInt64(bitPattern: Int64(dayKey)) &+ UInt64(question.unicodeScalars.reduce(0) { $0 &+ Int($1.value) })
        func next() -> UInt64 { // LCG，确定性
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return seed >> 33
        }
        var pool = Array(tarotDeck.indices)
        let positions = ["过去", "现在", "未来", "建议", "结果"]
        var result: [TarotDraw] = []
        for i in 0..<min(count, pool.count) {
            let pick = Int(next() % UInt64(pool.count))
            let cardIndex = pool.remove(at: pick)
            result.append(TarotDraw(card: tarotDeck[cardIndex],
                                    reversed: next() % 2 == 0,
                                    position: positions[min(i, positions.count - 1)]))
        }
        return result
    }

    /// 每日一卜：按日期确定性选句，全站同日同一句。
    static func dailyLine(date: Date = Date()) -> (line: String, source: String) {
        let lines: [(String, String)] = [
            ("上善若水，水善利万物而不争。", "《道德经》第八章"),
            ("一切有为法，如梦幻泡影。", "《金刚经》"),
            ("天行健，君子以自强不息。", "《周易·乾卦》"),
            ("地势坤，君子以厚德载物。", "《周易·坤卦》"),
            ("知人者智，自知者明。", "《道德经》第三十三章"),
            ("不以物喜，不以己悲。", "《岳阳楼记》"),
            ("行到水穷处，坐看云起时。", "王维《终南别业》"),
            ("本来无一物，何处惹尘埃。", "《坛经》"),
            ("祸兮福之所倚，福兮祸之所伏。", "《道德经》第五十八章"),
            ("山重水复疑无路，柳暗花明又一村。", "陆游《游山西村》"),
            ("色即是空，空即是色。", "《心经》"),
            ("吾日三省吾身。", "《论语·学而》"),
            ("天地与我并生，而万物与我为一。", "《庄子·齐物论》"),
            ("命由我作，福自己求。", "《了凡四训》"),
        ]
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return lines[((day % lines.count) + lines.count) % lines.count]
    }
}
