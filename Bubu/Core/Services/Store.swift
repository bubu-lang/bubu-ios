import Foundation
import SwiftUI

/// 账号状态（build 8 原则）：
/// - 未登录不能做记录数据的事：好运/打卡/收藏/计划进度/最近阅读/
///   昵称/头像/生日档案全部为空或 0，init 时直接清掉旧 UserDefaults，
///   不拿旧本地数据冒充；记录类方法未登录直接 return（UI 层弹登录）。
/// - 数据存账号：登录后 syncRemote 拉 /me + favorites + planProgress
///   全量覆盖本地，不与旧本地数据 union/补传；本地 UserDefaults
///   只是已登录账号的缓存。
/// - 退出全清：logout 清全部账号数据（含头像/昵称/邀请码），
///   只保留设备偏好（通知提醒开关/时间、推送 token 缓存）。
final class BubuStore: ObservableObject {
    @Published var luck: Int { didSet { persist(luck, "luck") } }
    @Published var checkinDays: Set<String> { didSet { persist(Array(checkinDays), "checkins") } }
    /// 章节收藏 chapterId 集合（kind=chapter）；每日一卜点赞在 likedDaily。
    @Published var favorites: Set<String> { didSet { persist(Array(favorites), "favorites") } }
    /// 每日一卜点赞（kind=daily 收藏，带 text/source），「我喜欢的」数据源。
    @Published var likedDaily: [APIClient.Favorite] = []
    @Published var profile: BirthProfile { didSet { profileDidChange() } }
    /// 真昵称，未登录/未设置为空字符串，不再用「卜友」冒充。
    @Published var nickname: String { didSet { persist(nickname, "nickname") } }
    /// 头像：https 地址或 "preset:<id>" 预设标识；空 = 没设置。
    @Published var avatarUrl: String { didSet { persist(avatarUrl, "avatarUrl") } }
    /// 我的邀请码（加好友用）；未登录为空。
    @Published var inviteCode: String { didSet { persist(inviteCode, "inviteCode") } }
    /// 资料是否已设置（后端 profileSet）；false 时首次登录弹资料引导。
    @Published var profileSet: Bool { didSet { persist(profileSet, "profileSet") } }
    /// 生日档案是否已同步到账号（PUT /me/birth-profile 成功）。
    @Published var birthProfileSynced: Bool { didSet { persist(birthProfileSynced, "birthProfileSynced") } }
    /// 登录态（token 在 Keychain，见 APIClient）。
    @Published var isLoggedIn: Bool
    /// 计划进度（planId -> 已完成天），账号数据，本地只是缓存。
    @Published var planProgress: [String: [Int]] { didSet { saveJSON(planProgress, "planProgress") } }
    /// 最近阅读（bookId/chapterId/标题），继续读卡用；未登录不记录。
    @Published var lastRead: [String: String] { didSet { saveJSON(lastRead, "lastRead") } }
    /// 收藏章节的展示信息（chapterId -> "书名|章名|bookId"），离线也能显示。
    @Published var favoriteMeta: [String: String] { didSet { saveJSON(favoriteMeta, "favoriteMeta") } }
    /// 后端统计（登录后拉 /me）。
    @Published var remoteStats: APIClient.MeStats?
    /// 首次登录且 profileSet=false 时置 true，RootView 弹资料引导页。
    @Published var showProfileSetup = false

    private let defaults = UserDefaults.standard
    /// syncRemote 回填生日档案时置 true，避免触发 PUT 把服务端数据再传回去。
    private var applyingRemoteProfile = false
    private var birthSyncTask: Task<Void, Never>?

    /// 全部账号数据 key（退出/未登录启动时清这些）。
    private static let userDataKeys = [
        "luck", "checkins", "favorites", "favoriteMeta", "planProgress",
        "lastRead", "nickname", "profile", "avatarUrl", "inviteCode",
        "profileSet", "birthProfileSynced",
        "reading.localHighlights", "reading.localNotes", "reading.localBookmarks",
    ]

    init() {
        let loggedIn = APIClient.shared.isLoggedIn
        isLoggedIn = loggedIn
        if loggedIn {
            // 已登录：本地缓存先行展示，随后 syncRemote 全量覆盖。
            luck = defaults.integer(forKey: "luck")
            checkinDays = Set(defaults.stringArray(forKey: "checkins") ?? [])
            favorites = Set(defaults.stringArray(forKey: "favorites") ?? [])
            nickname = defaults.string(forKey: "nickname") ?? ""
            avatarUrl = defaults.string(forKey: "avatarUrl") ?? ""
            inviteCode = defaults.string(forKey: "inviteCode") ?? ""
            profileSet = defaults.bool(forKey: "profileSet")
            birthProfileSynced = defaults.bool(forKey: "birthProfileSynced")
            planProgress = Self.loadJSON([String: [Int]].self, "planProgress") ?? [:]
            lastRead = Self.loadJSON([String: String].self, "lastRead") ?? [:]
            favoriteMeta = Self.loadJSON([String: String].self, "favoriteMeta") ?? [:]
            if let data = defaults.data(forKey: "profile"),
               let decoded = try? JSONDecoder().decode(BirthProfile.self, from: data) {
                profile = decoded
            } else {
                profile = BirthProfile()
            }
        } else {
            // 未登录：清掉全部旧账号数据，界面一律空/0，不冒充。
            for key in Self.userDataKeys { defaults.removeObject(forKey: key) }
            luck = 0
            checkinDays = []
            favorites = []
            nickname = ""
            avatarUrl = ""
            inviteCode = ""
            profileSet = false
            birthProfileSynced = false
            planProgress = [:]
            lastRead = [:]
            favoriteMeta = [:]
            profile = BirthProfile()
        }
    }

    // MARK: 持久化（只缓存已登录账号数据；未登录不写）

    private func persist(_ value: Any, _ key: String) {
        guard isLoggedIn else { return }
        defaults.set(value, forKey: key)
    }

    private func saveJSON<T: Encodable>(_ value: T, _ key: String) {
        guard isLoggedIn else { return }
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
    private static func loadJSON<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func profileDidChange() {
        guard isLoggedIn, !applyingRemoteProfile else { return }
        if let data = try? JSONEncoder().encode(profile) {
            defaults.set(data, forKey: "profile")
        }
        birthProfileSynced = false
        scheduleBirthProfileSync()
    }

    /// 生日档案改动后防抖 PUT 到账号（BirthInputView 连续改年月日只传一次）。
    private func scheduleBirthProfileSync() {
        birthSyncTask?.cancel()
        birthSyncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled, let self, self.isLoggedIn else { return }
            _ = await self.saveBirthProfile()
        }
    }

    /// 立即把生日档案存账号；成功 birthProfileSynced=true。
    @MainActor
    @discardableResult
    func saveBirthProfile() async -> Bool {
        guard isLoggedIn else { return false }
        do {
            try await APIClient.shared.saveBirthProfile(
                APIClient.BirthProfileDTO(profile: profile))
            birthProfileSynced = true
            return true
        } catch {
            birthProfileSynced = false
            return false
        }
    }

    // MARK: 计划进度

    func planDone(_ planId: String) -> Set<Int> { Set(planProgress[planId] ?? []) }

    func togglePlanDay(_ planId: String, _ day: Int) {
        guard isLoggedIn else { return }
        var days = planDone(planId)
        if days.contains(day) { days.remove(day) } else { days.insert(day) }
        planProgress[planId] = Array(days).sorted()
        syncPlanProgress()
    }

    /// 计划进度同步账号（完整集合上报，取消打勾也同步）。
    func syncPlanProgress() {
        guard isLoggedIn else { return }
        let snapshot = planProgress
        Task { try? await APIClient.shared.savePlanProgress(snapshot) }
    }

    func recordRead(bookId: String, bookTitle: String, chapterId: String, chapterTitle: String) {
        guard isLoggedIn else { return }
        lastRead = ["bookId": bookId, "bookTitle": bookTitle,
                    "chapterId": chapterId, "chapterTitle": chapterTitle]
    }

    // MARK: 全量同步（覆盖，不合并旧本地）

    /// 拉 /me + favorites + planProgress 全量覆盖本地。
    /// afterLogin=true 表示刚登录成功：profileSet=false 时弹资料引导。
    /// 失败保留现有缓存（已登录账号的），不清空界面。
    func syncRemote(afterLogin: Bool = false) {
        guard isLoggedIn else { return }
        NotificationManager.shared.reportPushTokenIfNeeded()
        Task { @MainActor in
            if let me = try? await APIClient.shared.me() {
                remoteStats = me.stats
                luck = me.stats.luck
                checkinDays = Set(me.checkinDates)
                nickname = me.user.nickname ?? ""
                avatarUrl = me.user.avatarUrl ?? ""
                inviteCode = me.user.inviteCode ?? ""
                profileSet = me.user.profileSet ?? !nickname.isEmpty
                if let remoteProfile = me.birthProfile {
                    applyingRemoteProfile = true
                    profile = remoteProfile.toBirthProfile()
                    applyingRemoteProfile = false
                    if let data = try? JSONEncoder().encode(profile) {
                        defaults.set(data, forKey: "profile")
                    }
                    birthProfileSynced = true
                } else if defaults.data(forKey: "profile") != nil, !birthProfileSynced {
                    // 账号还没有生日档案、本地有未同步的（旧版本留下的）：
                    // 传上账号完成迁移，而不是清掉或继续只存本机。
                    _ = await saveBirthProfile()
                } else {
                    birthProfileSynced = false
                }
                if afterLogin, !profileSet {
                    showProfileSetup = true
                }
                // 服务端打卡覆盖后，今天可能已打卡，断签提醒跟着重排。
                NotificationManager.shared.reschedule()
            }
            if let favs = try? await APIClient.shared.favorites() {
                applyFavorites(favs)
            }
            if let remoteProgress = try? await APIClient.shared.planProgress() {
                planProgress = remoteProgress
            }
        }
    }

    /// favorites 全量覆盖：章节进 favorites+favoriteMeta，每日点赞进 likedDaily。
    func applyFavorites(_ favs: [APIClient.Favorite]) {
        let chapterFavs = favs.filter { $0.kind == "chapter" }
        favorites = Set(chapterFavs.map(\.refId))
        var meta: [String: String] = [:]
        for fav in chapterFavs {
            if let bookId = fav.bookId, !bookId.isEmpty,
               let bookTitle = fav.bookTitle, !bookTitle.isEmpty,
               let chapterTitle = fav.chapterTitle, !chapterTitle.isEmpty {
                meta[fav.refId] = "\(bookTitle)|\(chapterTitle)|\(bookId)"
            }
        }
        favoriteMeta = meta
        likedDaily = favs.filter { $0.kind == "daily" }
    }

    // MARK: 打卡 / 好运

    private func key(for date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    var checkedInToday: Bool { checkinDays.contains(key(for: Date())) }

    func checkIn() {
        guard isLoggedIn else { return }
        checkinDays.insert(key(for: Date()))
        // 今天已打卡：今晚的断签提醒取消，改排明天。
        NotificationManager.shared.reschedule()
        syncCheckIn()
    }

    /// 打卡同步后端；失败不影响本地连卜展示（下次 syncRemote 以后端为准）。
    func syncCheckIn() {
        guard isLoggedIn else { return }
        Task { _ = try? await APIClient.shared.checkIn() }
    }

    /// 攒好运：未登录不记录（UI 层弹登录），登录后本地先 +1 再同步。
    func tapLuck() {
        guard isLoggedIn else { return }
        luck += 1
        syncLuckTap()
    }

    /// 攒好运同步后端，服务端值为准；连续点击响应乱序时不回退。
    func syncLuckTap() {
        guard isLoggedIn else { return }
        Task { @MainActor in
            if let value = try? await APIClient.shared.tapLuck(), value > luck {
                luck = value
            }
        }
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

    // MARK: 资料（昵称 / 头像）

    func refreshLoginState() { isLoggedIn = APIClient.shared.isLoggedIn }

    /// 保存昵称到账号（PATCH /me）；未登录不记录，返回 false。
    @MainActor
    func saveNickname(_ raw: String) async -> Bool {
        guard isLoggedIn else { return false }
        let name = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        guard !name.isEmpty else { return false }
        do {
            try await APIClient.shared.updateProfile(nickname: name)
            nickname = name
            profileSet = true
            return true
        } catch {
            return false
        }
    }

    /// 保存资料（昵称 + 头像一起 PATCH /me）；任一为 nil 表示不改。
    /// 昵称非空才算 profileSet。
    @MainActor
    func saveProfile(nickname rawNickname: String?, avatarUrl newAvatarUrl: String?) async -> Bool {
        guard isLoggedIn else { return false }
        let name = rawNickname.map {
            String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        }
        if let name, name.isEmpty { return false }
        do {
            try await APIClient.shared.updateProfile(nickname: name, avatarUrl: newAvatarUrl)
            if let name { nickname = name }
            if let newAvatarUrl { avatarUrl = newAvatarUrl }
            if !nickname.isEmpty { profileSet = true }
            return true
        } catch {
            return false
        }
    }

    /// 上传头像图片到账号，成功后本地 avatarUrl 更新为后端地址。
    @MainActor
    func uploadAvatar(imageData: Data, contentType: String) async -> Bool {
        guard isLoggedIn else { return false }
        do {
            let url = try await APIClient.shared.uploadAvatar(
                imageData: imageData, contentType: contentType)
            avatarUrl = url
            return true
        } catch {
            return false
        }
    }

    // MARK: 收藏 / 点赞（点赞即收藏）

    func toggleFavorite(_ id: String) {
        guard isLoggedIn else { return }
        let adding = !favorites.contains(id)
        if adding { favorites.insert(id) } else { favorites.remove(id) }
        Task {
            if adding { try? await APIClient.shared.addFavorite(kind: "chapter", refId: id) }
            else { try? await APIClient.shared.removeFavorite(kind: "chapter", refId: id) }
        }
    }

    /// 每日一卜点赞状态落到本地 likedDaily（Home 点赞成功后调用，
    /// 「我喜欢的」不用等下次 syncRemote 就能看到）。
    func applyDailyLike(id: String, text: String, source: String, liked: Bool) {
        guard isLoggedIn else { return }
        if liked {
            if !likedDaily.contains(where: { $0.refId == id }) {
                likedDaily.insert(
                    APIClient.Favorite(id: id, kind: "daily", refId: id,
                                       bookId: nil, bookTitle: nil, chapterTitle: nil,
                                       text: text, source: source),
                    at: 0)
            }
        } else {
            likedDaily.removeAll { $0.refId == id }
        }
    }

    /// 取消喜欢一条每日一卜（= 取消点赞，后端同步移出 favorites）。
    func unlikeDailyFavorite(_ refId: String) {
        guard isLoggedIn else { return }
        likedDaily.removeAll { $0.refId == refId }
        Task { try? await APIClient.shared.unlikeDaily(id: refId) }
    }

    // MARK: 退出（全清）

    /// 退出账号：清 session token + 全部本地账号数据，回到未登录态，
    /// 界面（@Published）立即刷新。包括好运、打卡、收藏与点赞、
    /// 计划进度、最近阅读、昵称、头像、邀请码、生日档案、后端统计。
    /// 不清设备偏好：通知提醒开关/时间、推送 token 缓存都保留。
    /// 账号里的数据重新登录后 syncRemote 全量拉回。
    func logout() {
        APIClient.shared.logout()
        birthSyncTask?.cancel()
        isLoggedIn = false
        remoteStats = nil
        luck = 0
        checkinDays = []
        favorites = []
        likedDaily = []
        favoriteMeta = [:]
        planProgress = [:]
        lastRead = [:]
        nickname = ""
        avatarUrl = ""
        inviteCode = ""
        profileSet = false
        birthProfileSynced = false
        showProfileSetup = false
        applyingRemoteProfile = true
        profile = BirthProfile()
        applyingRemoteProfile = false
        for key in Self.userDataKeys { defaults.removeObject(forKey: key) }
        // 换号登录后推送 token 要重新上报给新账号；打卡清空后断签提醒恢复今晚。
        NotificationManager.shared.resetPushReport()
        NotificationManager.shared.reschedule()
    }
}
