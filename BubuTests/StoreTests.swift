import XCTest
@testable import Bubu

@MainActor
final class StoreTests: XCTestCase {
    override func setUp() {
        super.setUp()
        // 清理持久化，保证测试隔离
        let defaults = UserDefaults.standard
        ["luck", "checkins", "favorites", "profile", "nickname"].forEach {
            defaults.removeObject(forKey: $0)
        }
    }

    func testLuckAccumulates() {
        let store = BubuStore()
        store.luck += 1
        store.luck += 1
        XCTAssertEqual(store.luck, 2)
        XCTAssertEqual(BubuStore().luck, 2, "好运值应持久化")
    }

    func testCheckInAndStreak() {
        let store = BubuStore()
        XCTAssertFalse(store.checkedInToday)
        store.checkIn()
        XCTAssertTrue(store.checkedInToday)
        XCTAssertEqual(store.streak, 1)
        store.checkIn()
        XCTAssertEqual(store.checkinDays.count, 1, "同日重复打卡不重复计数")
    }

    func testFavoriteToggle() {
        let store = BubuStore()
        store.toggleFavorite("daodejing-0")
        XCTAssertTrue(store.favorites.contains("daodejing-0"))
        store.toggleFavorite("daodejing-0")
        XCTAssertFalse(store.favorites.contains("daodejing-0"))
    }
}
