import SwiftUI
import UIKit

/// 卜卜 App 入口。五页：今日 / 经典 / 计划 / 发现 / 我的。
@main
struct BubuApp: App {
    @StateObject private var store = BubuStore()

    init() {
        // Tab 栏：选中黑、未选灰，图标约 22pt、字 10pt。
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .systemBackground
        appearance.shadowColor = UIColor.black.withAlphaComponent(0.06)

        let normal = appearance.stackedLayoutAppearance.normal
        normal.iconColor = UIColor(red: 0.62, green: 0.62, blue: 0.64, alpha: 1)
        normal.titleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 10),
            .foregroundColor: UIColor(red: 0.62, green: 0.62, blue: 0.64, alpha: 1),
        ]
        let selected = appearance.stackedLayoutAppearance.selected
        selected.iconColor = .label
        selected.titleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: UIColor.label,
        ]
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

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
