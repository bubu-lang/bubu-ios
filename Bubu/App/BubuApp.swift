import SwiftUI

/// 卜卜 App 入口。MVVM 分层：App / Features / Core / DesignSystem。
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
                .tabItem { Label(String(localized: "tab.home"), systemImage: "sun.max") }
            DivinationView()
                .tabItem { Label(String(localized: "tab.divination"), systemImage: "sparkles") }
            PracticeView()
                .tabItem { Label(String(localized: "tab.practice"), systemImage: "figure.mind.and.body") }
            ReadingView()
                .tabItem { Label(String(localized: "tab.reading"), systemImage: "book") }
            ProfileView()
                .tabItem { Label(String(localized: "tab.profile"), systemImage: "person") }
        }
        .tint(DS.ColorToken.accent)
    }
}
