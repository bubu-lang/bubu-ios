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

    private let defaults = UserDefaults.standard

    init() {
        luck = defaults.integer(forKey: "luck")
        checkinDays = Set(defaults.stringArray(forKey: "checkins") ?? [])
        favorites = Set(defaults.stringArray(forKey: "favorites") ?? [])
        nickname = defaults.string(forKey: "nickname") ?? "卜友"
        if let data = defaults.data(forKey: "profile"),
           let decoded = try? JSONDecoder().decode(BirthProfile.self, from: data) {
            profile = decoded
        } else {
            profile = BirthProfile()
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

    func logout() {
        APIClient.shared.logout()
        isLoggedIn = false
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

    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
    }
}
