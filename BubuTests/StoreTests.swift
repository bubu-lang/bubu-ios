import XCTest
@testable import Bubu

/// build 8 原则：未登录不能做记录数据的事，数据存账号，退出全清。
@MainActor
final class StoreTests: XCTestCase {
    override func setUp() {
        super.setUp()
        // 强制未登录 + 清理持久化，保证测试隔离
        APIClient.shared.logout()
        let defaults = UserDefaults.standard
        ["luck", "checkins", "favorites", "favoriteMeta", "planProgress",
         "lastRead", "profile", "nickname", "avatarUrl", "inviteCode",
         "profileSet", "birthProfileSynced"].forEach {
            defaults.removeObject(forKey: $0)
        }
    }

    func testLoggedOutStartsEmptyAndClearsOldData() {
        // 旧版本留下的本地数据不能冒充账号数据
        let defaults = UserDefaults.standard
        defaults.set(99, forKey: "luck")
        defaults.set("旧昵称", forKey: "nickname")
        defaults.set(["2026-12-27"], forKey: "checkins")

        let store = BubuStore()
        XCTAssertFalse(store.isLoggedIn)
        XCTAssertEqual(store.luck, 0)
        XCTAssertEqual(store.nickname, "")
        XCTAssertEqual(store.avatarUrl, "")
        XCTAssertEqual(store.inviteCode, "")
        XCTAssertFalse(store.profileSet)
        XCTAssertTrue(store.checkinDays.isEmpty)
        XCTAssertTrue(store.favorites.isEmpty)
        XCTAssertTrue(store.planProgress.isEmpty)
        XCTAssertTrue(store.lastRead.isEmpty)
        XCTAssertNil(defaults.object(forKey: "luck"), "未登录 init 应清旧 key")
        XCTAssertNil(defaults.object(forKey: "nickname"))
    }

    func testLoggedOutRecordsNothing() {
        let store = BubuStore()
        store.checkIn()
        store.tapLuck()
        store.toggleFavorite("daodejing-0")
        store.togglePlanDay("jingxin21", 1)
        store.recordRead(bookId: "daodejing", bookTitle: "道德经",
                         chapterId: "daodejing-0", chapterTitle: "第一章")
        XCTAssertFalse(store.checkedInToday)
        XCTAssertEqual(store.streak, 0)
        XCTAssertEqual(store.luck, 0)
        XCTAssertTrue(store.favorites.isEmpty)
        XCTAssertTrue(store.planDone("jingxin21").isEmpty)
        XCTAssertTrue(store.lastRead.isEmpty)
    }

    func testLogoutClearsEverything() {
        let store = BubuStore()
        // 直接塞值模拟已登录缓存，logout 后必须全清
        store.luck = 10
        store.nickname = "阿卜"
        store.avatarUrl = "preset:fox"
        store.inviteCode = "ABC123"
        store.profileSet = true
        store.checkinDays = ["2026-12-27"]
        store.favorites = ["daodejing-0"]
        store.planProgress = ["jingxin21": [1, 2]]
        store.lastRead = ["bookId": "daodejing"]

        store.logout()
        XCTAssertFalse(store.isLoggedIn)
        XCTAssertEqual(store.luck, 0)
        XCTAssertEqual(store.nickname, "")
        XCTAssertEqual(store.avatarUrl, "")
        XCTAssertEqual(store.inviteCode, "")
        XCTAssertFalse(store.profileSet)
        XCTAssertFalse(store.birthProfileSynced)
        XCTAssertTrue(store.checkinDays.isEmpty)
        XCTAssertTrue(store.favorites.isEmpty)
        XCTAssertTrue(store.likedDaily.isEmpty)
        XCTAssertTrue(store.planProgress.isEmpty)
        XCTAssertTrue(store.lastRead.isEmpty)
        XCTAssertNil(store.remoteStats)
    }
}
