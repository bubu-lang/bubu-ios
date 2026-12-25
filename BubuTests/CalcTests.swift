import XCTest
@testable import Bubu

final class CalcTests: XCTestCase {
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d))!
    }

    /// 锚点：1998-05-03 未时四柱应为 戊寅 丙辰 庚戌 癸未（与万年历核对）。
    func testFourPillarsAnchor() {
        let p = Calc.fourPillars(solar: date(1998, 5, 3), hourBranchIndex: 7)
        XCTAssertEqual(p.year, "戊寅")
        XCTAssertEqual(p.month, "丙辰")
        XCTAssertEqual(p.day, "庚戌")
        XCTAssertEqual(p.hour, "癸未")
    }

    /// 锚点：2000-01-01 为戊午日。
    func testDayPillarAnchor() {
        let p = Calc.fourPillars(solar: date(2000, 1, 1), hourBranchIndex: 0)
        XCTAssertEqual(p.day, "戊午")
    }

    /// 塔罗种子确定性：同问同日结果一致，且牌不重复。
    func testTarotDeterministic() {
        let a = Calc.drawTarot(question: "他会回来吗", date: date(2026, 12, 25))
        let b = Calc.drawTarot(question: "他会回来吗", date: date(2026, 12, 25))
        XCTAssertEqual(a.map(\.card), b.map(\.card))
        XCTAssertEqual(a.map(\.reversed), b.map(\.reversed))
        XCTAssertEqual(Set(a.map(\.card)).count, a.count)
        XCTAssertEqual(Calc.tarotDeck.count, 78)
    }

    /// 每日一卜同日一致。
    func testDailyLineDeterministic() {
        XCTAssertEqual(Calc.dailyLine(date: date(2026, 12, 25)).line,
                       Calc.dailyLine(date: date(2026, 12, 25)).line)
    }

    /// 种子数据完整性：21 派 / 14 本书 / 12 门功课。
    func testSeedDataCounts() {
        XCTAssertEqual(SeedData.schools.count, 21)
        XCTAssertEqual(SeedData.books.count, 14)
        XCTAssertEqual(SeedData.courses.count, 12)
    }
}
