import Foundation
import SwiftUI

/// 本地状态：好运值、打卡、收藏、生日档案，UserDefaults 持久化。
/// 正式版与后端账号同步（见 APIClient）。
final class BubuStore: ObservableObject {
    @Published var luck: Int { didSet { defaults.set(luck, forKey: "luck") } }
    @Published var checkinDays: Set<String> { didSet { defaults.set(Array(checkinDays), forKey: "checkins") } }
    @Published var favorites: Set<String> { didSet { defaults.set(Array(favorites), forKey: "favorites") } }
    @Published var profile: BirthProfile { didSet { saveProfile() } }
    @Published var nickname: String { didSet { defaults.set(nickname, forKey: "nickname") } }
    /// 登录态（token 在 Keychain，见 APIClient）。未登录时全部走本地兜底。
    @Published var isLoggedIn: Bool = APIClient.shared.isLoggedIn
    /// 计划进度（planId -> 已完成天），本地持久化。
    @Published var planProgress: [String: [Int]] { didSet { saveJSON(planProgress, "planProgress") } }
    /// 最近阅读（bookId/chapterId/标题），继续读卡用。
    @Published var lastRead: [String: String] { didSet { saveJSON(lastRead, "lastRead") } }
    /// 收藏章节的展示信息（chapterId -> "书名|章名|bookId"），离线也能显示。
    @Published var favoriteMeta: [String: String] { didSet { saveJSON(favoriteMeta, "favoriteMeta") } }
    /// 后端统计（登录后拉 /me）。
    @Published var remoteStats: APIClient.MeStats?

    private let defaults = UserDefaults.standard

    init() {
        luck = defaults.integer(forKey: "luck")
        checkinDays = Set(defaults.stringArray(forKey: "checkins") ?? [])
        favorites = Set(defaults.stringArray(forKey: "favorites") ?? [])
        nickname = defaults.string(forKey: "nickname") ?? "卜友"
        planProgress = Self.loadJSON([String: [Int]].self, "planProgress") ?? [:]
        lastRead = Self.loadJSON([String: String].self, "lastRead") ?? [:]
        favoriteMeta = Self.loadJSON([String: String].self, "favoriteMeta") ?? [:]
        if let data = defaults.data(forKey: "profile"),
           let decoded = try? JSONDecoder().decode(BirthProfile.self, from: data) {
            profile = decoded
        } else {
            profile = BirthProfile()
        }
    }

    private func saveJSON<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
    private static func loadJSON<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    func planDone(_ planId: String) -> Set<Int> { Set(planProgress[planId] ?? []) }
    func togglePlanDay(_ planId: String, _ day: Int) {
        var days = planDone(planId)
        if days.contains(day) { days.remove(day) } else { days.insert(day) }
        planProgress[planId] = Array(days).sorted()
        syncPlanProgress()
    }

    /// 计划进度同步账号（完整集合上报，取消打勾也同步）；失败保留本地，下次登录合并。
    func syncPlanProgress() {
        guard isLoggedIn else { return }
        let snapshot = planProgress
        Task { try? await APIClient.shared.savePlanProgress(snapshot) }
    }
    func recordRead(bookId: String, bookTitle: String, chapterId: String, chapterTitle: String) {
        lastRead = ["bookId": bookId, "bookTitle": bookTitle,
                    "chapterId": chapterId, "chapterTitle": chapterTitle]
    }
    /// 拉后端统计+收藏+打卡，合并本地；登录后也在这里上报推送 token。
    /// 退出时本地已清空（见 logout），重新登录合并结果即账号数据，不串号。
    func syncRemote() {
        guard isLoggedIn else { return }
        NotificationManager.shared.reportPushTokenIfNeeded()
        Task { @MainActor in
            if let me = try? await APIClient.shared.me() {
                remoteStats = me.stats
                checkinDays.formUnion(me.checkinDates)
                if me.stats.luck > luck { luck = me.stats.luck }
                if let remoteNickname = me.user.nickname, !remoteNickname.isEmpty {
                    nickname = remoteNickname
                }
                // 服务端打卡合并后，今天可能已打卡，断签提醒跟着重排。
                NotificationManager.shared.reschedule()
            }
            // 本地未登录时收藏的章节，登录后补传账号，不丢。
            for chapterId in favorites {
                try? await APIClient.shared.addFavorite(kind: "chapter", refId: chapterId)
            }
            if let favs = try? await APIClient.shared.favorites() {
                let chapterFavs = favs.filter { $0.kind == "chapter" }
                favorites.formUnion(chapterFavs.map(\.refId))
                for fav in chapterFavs {
                    if let bookId = fav.bookId, !bookId.isEmpty,
                       let bookTitle = fav.bookTitle, !bookTitle.isEmpty,
                       let chapterTitle = fav.chapterTitle, !chapterTitle.isEmpty {
                        favoriteMeta[fav.refId] =
                            "\(bookTitle)|\(chapterTitle)|\(bookId)"
                    }
                }
            }
            if let remoteProgress = try? await APIClient.shared.planProgress() {
                // 本地与账号取并集再上报，换手机/重登不丢，离线打勾也补上。
                var merged = planProgress
                for (planId, days) in remoteProgress {
                    merged[planId] = Array(
                        Set(merged[planId] ?? []).union(days)).sorted()
                }
                if merged != planProgress { planProgress = merged }
                try? await APIClient.shared.savePlanProgress(merged)
            }
        }
    }

    private func saveProfile() {
        if let data = try? JSONEncoder().encode(profile) {
            defaults.set(data, forKey: "profile")
        }
    }

    private func key(for date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    var checkedInToday: Bool { checkinDays.contains(key(for: Date())) }

    func checkIn() {
        checkinDays.insert(key(for: Date()))
        // 今天已打卡：今晚的断签提醒取消，改排明天。
        NotificationManager.shared.reschedule()
        syncCheckIn()
    }

    /// 打卡同步后端；失败不影响本地连卜。
    func syncCheckIn() {
        guard isLoggedIn else { return }
        Task { _ = try? await APIClient.shared.checkIn() }
    }

    /// 攒好运同步后端，服务端值为准；失败保留本地值。
    func syncLuckTap() {
        guard isLoggedIn else { return }
        Task { @MainActor in
            if let value = try? await APIClient.shared.tapLuck(), value > luck {
                luck = value
            }
        }
    }

    func refreshLoginState() { isLoggedIn = APIClient.shared.isLoggedIn }

    /// 退出账号：清 session token + 全部本地用户数据，回到未登录态，
    /// 界面（@Published）立即刷新。清掉的包括：后端统计、好运、打卡、
    /// 收藏及展示信息、计划进度、最近阅读、昵称、生日档案。
    /// 不清设备偏好：通知提醒开关/时间、推送 token 缓存都保留。
    /// （阅读字号等阅读设置目前不存在；将来加了也应放设备偏好、不随退出清。）
    /// 账号里的数据（连卜/收藏/好运/占卜记录）重新登录后 syncRemote 拉回；
    /// 最近阅读、生日档案只存本机，清掉无法恢复，退出前 UI 已提示；
    /// 计划进度已同步账号，重新登录拉回。
    func logout() {
        APIClient.shared.logout()
        remoteStats = nil
        luck = 0
        checkinDays = []
        favorites = []
        favoriteMeta = [:]
        planProgress = [:]
        lastRead = [:]
        nickname = "卜友"
        profile = BirthProfile()
        // 本地阅读数据也清，避免换账号后看到上个账号高亮/笔记/书签。
        for key in ["reading.localHighlights", "reading.localNotes",
                    "reading.localBookmarks"] {
            defaults.removeObject(forKey: key)
        }
        isLoggedIn = false
        // 换号登录后推送 token 要重新上报给新账号；打卡清空后断签提醒恢复今晚。
        NotificationManager.shared.resetPushReport()
        NotificationManager.shared.reschedule()
    }

    /// 连卜天数：从今天（或昨天）往前连续计数。
    var streak: Int {
        let cal = Calendar.current
        var count = 0
        var cursor = Date()
        if !checkedInToday {
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        while checkinDays.contains(key(for: cursor)) {
            count += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return count
    }

    /// 昵称先本地生效，登录时同步账号；失败保留本地并返回 false 供 UI 提示。
    @MainActor
    func saveNickname(_ raw: String) async -> Bool {
        let name = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        guard !name.isEmpty else { return false }
        nickname = name
        guard isLoggedIn else { return true }
        do {
            try await APIClient.shared.updateNickname(name)
            return true
        } catch {
            return false
        }
    }

    func toggleFavorite(_ id: String) {
        let adding = !favorites.contains(id)
        if adding { favorites.insert(id) } else { favorites.remove(id) }
        guard isLoggedIn else { return }
        Task {
            if adding { try? await APIClient.shared.addFavorite(kind: "chapter", refId: id) }
            else { try? await APIClient.shared.removeFavorite(kind: "chapter", refId: id) }
        }
    }
}
