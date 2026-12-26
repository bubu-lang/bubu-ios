import SwiftUI

/// 卜卜 App 入口。底栏五页：今日 / 经典 / 占卜（正中间）/ 计划 / 我的。
/// 用系统 TabView（iOS 26 自动透明胶囊底边栏），不自定义外观；
/// 发现页不占底栏，从今日页右上角放大镜进入。
@main
struct BubuApp: App {
    @StateObject private var store = BubuStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

struct RootView: View {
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
    }
}
