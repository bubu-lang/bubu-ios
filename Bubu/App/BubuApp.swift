import SwiftUI
import UIKit
import UserNotifications

/// 卜卜 App 入口。底栏五页：今日 / 经典 / 占卜（正中间）/ 计划 / 我的。
/// 用系统 TabView（iOS 26 自动透明胶囊底边栏），不自定义外观；
/// 发现页不占底栏，从今日页右上角放大镜进入。
@main
struct BubuApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = BubuStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

/// 远程推送注册 + 本地通知代理。
/// 启动即注册 APNs（拿 token 不需要用户授权，授权只管能不能弹横幅）；
/// token 缓存后登录时上报后端，见 NotificationManager。
/// TestFlight / App Store 包的 aps-environment 会被 Xcode 按 distribution
/// profile 改成 production；entitlements 文件里写 development 是惯例，
/// 前提是 App ID 已开启 Push Notifications capability。
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions:
                        [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = NotificationManager.shared
        application.registerForRemoteNotifications()
        // 按当前偏好重排本地提醒（断签提醒是单次排期，靠每次启动刷新到下一天）。
        NotificationManager.shared.reschedule()
        NotificationManager.shared.refreshAuthorizationStatus()
        return true
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        NotificationManager.shared.didRegisterForRemoteNotifications(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // 模拟器或 App ID 未开推送能力时会走这里；本地通知不受影响，静默即可。
    }
}

struct RootView: View {
    @EnvironmentObject private var store: BubuStore

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label(String(localized: "tab.today"), systemImage: "house") }
            ReadingView()
                .tabItem { Label(String(localized: "tab.classics"), systemImage: "book") }
            DivinationView()
                .tabItem { Label(String(localized: "tab.divination"), systemImage: "sparkles") }
            PracticeView()
                .tabItem { Label(String(localized: "tab.plans"), systemImage: "calendar") }
            ProfileView()
                .tabItem { Label(String(localized: "tab.profile"), systemImage: "person") }
        }
        .tint(Color.primary)
        // 首次登录且资料未设置（profileSet=false）：弹资料引导，可跳过。
        .sheet(isPresented: $store.showProfileSetup) {
            NavigationStack {
                EditProfileView(mode: .setup)
            }
            .environmentObject(store)
        }
    }
}
