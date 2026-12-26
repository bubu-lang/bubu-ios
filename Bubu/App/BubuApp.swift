import SwiftUI
import UIKit

/// 卜卜 App 入口。五页：今日 / 经典 / 计划 / 发现 / 我的。
@main
struct BubuApp: App {
    @StateObject private var store = BubuStore()

    // 不自定义 Tab 栏外观：iOS 26 自动给透明胶囊（Liquid Glass），
    // 旧系统是系统默认栏。自定义 opaque appearance 会把胶囊压没。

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
            PracticeView()
                .tabItem { Label(String(localized: "tab.plans"), systemImage: "calendar") }
            DivinationView()
                .tabItem { Label(String(localized: "tab.discover"), systemImage: "magnifyingglass") }
            ProfileView()
                .tabItem { Label(String(localized: "tab.profile"), systemImage: "person") }
        }
        .tint(Color.primary)
    }
}
