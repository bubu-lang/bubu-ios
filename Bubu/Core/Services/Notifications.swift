import Foundation
import UIKit
import UserNotifications

/// 通知中心：本地提醒排期 + 远程推送 deviceToken 上报。
///
/// 本地提醒三类（设置页开关 + 时间，UserDefaults 持久化）：
/// - 每日一卜：每天定点重复；
/// - 计划提醒：每天定点重复（文案通用，不绑定具体计划进度）；
/// - 连卜断签：晚间定点，但只排「还没打卡」的那一天——
///   今天已打卡或已过提醒时间就排明天，打卡后重排自动跳过今天。
/// 提醒偏好是设备偏好，退出账号不清（见 Store.logout）。
///
/// 远程推送：AppDelegate 注册 APNs 拿到 deviceToken 后缓存到本地；
/// 登录后调后端 POST /push/register {token, platform:"ios"} 上报，
/// 未登录先缓存，登录后由 Store.syncRemote 触发上报。
/// 注意：TestFlight / App Store 包走 APNs production 环境，
/// Xcode 直装的 Debug 包走 sandbox，后端发送时需按环境区分。
///
/// 线程约定：所有公开方法只在主线程调用（SwiftUI / AppDelegate / Store 均在主线程）；
/// 系统回调内部切回主线程再改 @Published 状态。
final class NotificationManager: NSObject, ObservableObject {
    static let shared = NotificationManager()

    enum Kind: String, CaseIterable {
        case daily    // 每日一卜早上提醒
        case plan     // 计划提醒
        case streak   // 连卜断签晚间提醒

        var identifier: String { "bubu.notif.\(rawValue)" }
        var title: String {
            switch self {
            case .daily: return "每日一卜"
            case .plan: return "计划提醒"
            case .streak: return "连卜提醒"
            }
        }
        var body: String {
            switch self {
            case .daily: return "新的一句到了，点开看看今天的卜。"
            case .plan: return "留几分钟给今天的计划，读一页也算。"
            case .streak: return "今天还没卜，点一下，别让连卜断了。"
            }
        }
        /// 默认提醒时间（时, 分）。
        var defaultTime: (hour: Int, minute: Int) {
            switch self {
            case .daily: return (8, 0)
            case .plan: return (19, 30)
            case .streak: return (21, 0)
            }
        }
    }

    @Published private(set) var dailyEnabled: Bool
    @Published private(set) var planEnabled: Bool
    @Published private(set) var streakEnabled: Bool
    @Published private(set) var dailyTime: Date
    @Published private(set) var planTime: Date
    @Published private(set) var streakTime: Date
    /// 系统通知权限状态，设置页据此提示去系统设置打开。
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private let defaults = UserDefaults.standard
    /// 已成功上报给当前账号的 token；退出账号时清掉，换号重新上报。
    private var reportedToken: String?

    private override init() {
        dailyEnabled = defaults.bool(forKey: Self.enabledKey(.daily))
        planEnabled = defaults.bool(forKey: Self.enabledKey(.plan))
        streakEnabled = defaults.bool(forKey: Self.enabledKey(.streak))
        dailyTime = Self.loadTime(.daily)
        planTime = Self.loadTime(.plan)
        streakTime = Self.loadTime(.streak)
        super.init()
    }

    // MARK: 持久化键

    private static func enabledKey(_ kind: Kind) -> String { "notif.\(kind.rawValue).enabled" }
    private static func minutesKey(_ kind: Kind) -> String { "notif.\(kind.rawValue).minutes" }
    private static let deviceTokenKey = "push.deviceToken"

    private static func loadTime(_ kind: Kind) -> Date {
        let minutes = UserDefaults.standard.object(forKey: minutesKey(kind)) as? Int
            ?? (kind.defaultTime.hour * 60 + kind.defaultTime.minute)
        return date(hour: minutes / 60, minute: minutes % 60)
    }

    /// 今天某个时分对应的 Date（DatePicker 只用时分部分）。
    private static func date(hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date())
            ?? Date()
    }

    // MARK: 读写偏好（设置页调用）

    func isEnabled(_ kind: Kind) -> Bool {
        switch kind {
        case .daily: return dailyEnabled
        case .plan: return planEnabled
        case .streak: return streakEnabled
        }
    }

    func time(_ kind: Kind) -> Date {
        switch kind {
        case .daily: return dailyTime
        case .plan: return planTime
        case .streak: return streakTime
        }
    }

    /// 开关提醒。打开时先申请系统权限；被拒则开关退回关闭，
    /// 设置页会显示「去系统设置打开」提示（authorizationStatus == .denied）。
    func setEnabled(_ kind: Kind, _ on: Bool) {
        applyEnabled(kind, on)
        guard on else {
            reschedule()
            return
        }
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted {
                        // 权限拿到后顺便注册远程推送，token 登录后上报。
                        UIApplication.shared.registerForRemoteNotifications()
                    } else {
                        self.applyEnabled(kind, false)
                    }
                    self.refreshAuthorizationStatus()
                    self.reschedule()
                }
            }
    }

    private func applyEnabled(_ kind: Kind, _ on: Bool) {
        switch kind {
        case .daily: dailyEnabled = on
        case .plan: planEnabled = on
        case .streak: streakEnabled = on
        }
        defaults.set(on, forKey: Self.enabledKey(kind))
    }

    /// 改提醒时间：持久化 + 立即重排。
    func setTime(_ kind: Kind, _ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let normalized = Self.date(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        switch kind {
        case .daily: dailyTime = normalized
        case .plan: planTime = normalized
        case .streak: streakTime = normalized
        }
        defaults.set((parts.hour ?? 0) * 60 + (parts.minute ?? 0),
                     forKey: Self.minutesKey(kind))
        reschedule()
    }

    var enabledCount: Int {
        Kind.allCases.filter { isEnabled($0) }.count
    }

    // MARK: 权限状态

    func refreshAuthorizationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.authorizationStatus = settings.authorizationStatus
            }
        }
    }

    // MARK: 本地通知排期

    /// 按当前偏好重排三类提醒。调用时机：App 启动、开关/改时间、
    /// 打卡后（跳过今晚断签提醒）、退出账号后（打卡清空，今晚提醒恢复）。
    func reschedule() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(
            withIdentifiers: Kind.allCases.map(\.identifier))

        for kind in Kind.allCases where isEnabled(kind) {
            let content = UNMutableNotificationContent()
            content.title = kind.title
            content.body = kind.body
            content.sound = .default

            let trigger: UNNotificationTrigger
            switch kind {
            case .daily, .plan:
                // 每天定点重复。
                var parts = Calendar.current.dateComponents([.hour, .minute], from: time(kind))
                parts.second = 0
                trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
            case .streak:
                // 只排下一个「还没打卡」的晚间：今天未打卡且没到点排今天，否则排明天。
                trigger = UNCalendarNotificationTrigger(
                    dateMatching: streakTriggerComponents(), repeats: false)
            }

            let request = UNNotificationRequest(identifier: kind.identifier,
                                                content: content, trigger: trigger)
            center.add(request)
        }
    }

    private func streakTriggerComponents() -> DateComponents {
        let calendar = Calendar.current
        let parts = calendar.dateComponents([.hour, .minute], from: streakTime)
        let todayAtTime = calendar.date(bySettingHour: parts.hour ?? 21,
                                        minute: parts.minute ?? 0,
                                        second: 0, of: Date()) ?? Date()
        let target: Date
        if !checkedInToday, todayAtTime > Date() {
            target = todayAtTime
        } else {
            target = calendar.date(byAdding: .day, value: 1, to: todayAtTime) ?? todayAtTime
        }
        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: target)
    }

    /// 今天是否已打卡：直接读 Store 持久化的 checkins（yyyy-MM-dd 数组），
    /// 避免 NotificationManager 反向依赖 Store。
    private var checkedInToday: Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        return (defaults.stringArray(forKey: "checkins") ?? []).contains(today)
    }

    // MARK: 远程推送 token

    /// AppDelegate 拿到 APNs deviceToken 后调用：缓存 + 登录态下上报。
    func didRegisterForRemoteNotifications(deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        defaults.set(token, forKey: Self.deviceTokenKey)
        reportPushTokenIfNeeded()
    }

    /// 登录后上报 token（未登录/无 token/已上报过同一 token 时跳过）。
    /// 上报失败不标记，下次 syncRemote 会重试。
    func reportPushTokenIfNeeded() {
        guard APIClient.shared.isLoggedIn,
              let token = defaults.string(forKey: Self.deviceTokenKey),
              !token.isEmpty,
              reportedToken != token else { return }
        Task { @MainActor in
            do {
                try await APIClient.shared.registerPush(token: token)
                reportedToken = token
            } catch {
                // 静默失败：本地通知不受影响，下次同步再报。
            }
        }
    }

    /// 退出账号：清上报标记，换号登录后同一设备 token 重新上报给新账号。
    /// token 本身是设备级缓存，保留不清。
    func resetPushReport() {
        reportedToken = nil
    }
}

// MARK: - 前台展示

extension NotificationManager: UNUserNotificationCenterDelegate {
    /// App 在前台时也弹出提醒横幅。
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler:
                                    @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// 点通知只打开 App（默认行为），不做深链跳转。
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}
