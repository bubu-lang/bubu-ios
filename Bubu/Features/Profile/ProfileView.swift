import SwiftUI
import UIKit
import PhotosUI
import AuthenticationServices
import SafariServices

/// 我的页（build 8）：
/// - 未登录只显示登录卡 + 喜欢/记录合并登录引导 + 设置里的设备项
///   （通知提醒、版本），不显示统计数字、假昵称、生日档案、昵称行。
/// - 登录后：真头像/昵称（可编辑资料）、真统计、「我喜欢的」
///   （每日一卜点赞 + 章节喜欢，数据源 /favorites）、占卜记录、退出全清。
struct ProfileView: View {
    @EnvironmentObject private var store: BubuStore
    @ObservedObject private var notifications = NotificationManager.shared
    @State private var showLogin = false
    @State private var showLogoutConfirm = false
    /// 隐私政策 / 用户协议网页（Safari 内嵌，未登录也能看）。
    @State private var legalPage: LegalPage?
    /// 注销账号两次确认 + 结果提示（build 9）。
    @State private var showDeleteAccountConfirm1 = false
    @State private var aiConsentRefresh = false
    @State private var showDeleteAccountConfirm2 = false
    @State private var deletingAccount = false
    @State private var deleteAccountDone = false
    @State private var deleteAccountError: String?
    @State private var readings: [APIClient.ReadingRecord] = []
    @State private var readingsLoaded = false
    @State private var readingsFailed = false
    /// 「我喜欢的」全量（/favorites：daily 点赞 + chapter 喜欢）。
    @State private var likedItems: [APIClient.Favorite] = []
    @State private var likedLoaded = false
    @State private var likedFailed = false

    private var displayLuck: Int {
        // 登录后 store.luck 已被 /me 全量覆盖，就是真值。
        store.luck
    }

    private var displayLikesCount: Int {
        if likedLoaded { return likedItems.count }
        if let remote = store.remoteStats { return remote.favorites }
        return store.favorites.count + store.likedDaily.count
    }

    private func loadReadings() async {
        guard store.isLoggedIn else {
            readings = []
            readingsLoaded = false
            readingsFailed = false
            return
        }
        do {
            readings = try await APIClient.shared.readings()
            readingsFailed = false
        } catch {
            readingsFailed = readings.isEmpty
        }
        readingsLoaded = true
    }

    private func loadLikes() async {
        guard store.isLoggedIn else {
            likedItems = []
            likedLoaded = false
            likedFailed = false
            return
        }
        do {
            let favs = try await APIClient.shared.favorites()
            likedItems = favs
            store.applyFavorites(favs)
            likedFailed = false
        } catch {
            likedFailed = likedItems.isEmpty
        }
        likedLoaded = true
    }

    /// 注销账号（DELETE /me）：成功后复用 logout 本地全清回未登录；
    /// 失败留在登录态并如实提示，不假装已注销。
    private func deleteAccount() {
        guard !deletingAccount else { return }
        deletingAccount = true
        Task { @MainActor in
            defer { deletingAccount = false }
            do {
                try await APIClient.shared.deleteAccount()
                store.logout()
                deleteAccountDone = true
            } catch {
                deleteAccountError = (error as? LocalizedError)?.errorDescription
                    ?? "注销没成功，联网后再试。"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text("我的")
                        .font(DS.FontToken.pageTitle)
                        .riseIn(0)

                    if store.isLoggedIn {
                        headerCard.riseIn(1)
                        statsCard(proxy: proxy).riseIn(2)
                        likesCard.riseIn(3).id("profileLikes")
                        readingsCard.riseIn(4).id("profileReadings")
                        settingsCard.riseIn(5)
                        privacyCard.riseIn(6)
                    } else {
                        loginCard.riseIn(1)
                        loginGuideCard.riseIn(2)
                        deviceSettingsCard.riseIn(3)
                    }

                    Text("咕咕噜噜仅供娱乐与自我探索，不构成医疗、法律或投资建议。")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .padding(.top, 4)
                        .riseIn(6)
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .toolbar(.hidden, for: .navigationBar)
            }
            .sheet(isPresented: $showLogin) {
                LoginView()
                    .environmentObject(store)
            }
            .sheet(item: $legalPage) { page in
                SafariView(url: page.url)
                    .ignoresSafeArea()
            }
            .confirmationDialog("注销账号？", isPresented: $showDeleteAccountConfirm1,
                                titleVisibility: .visible) {
                Button("继续注销", role: .destructive) {
                    // 等第一个弹窗收起再弹第二个，避免叠弹被吞。
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        showDeleteAccountConfirm2 = true
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("注销后账号和全部数据（连卜、好运、喜欢、占卜记录、计划进度、生日档案、好友）都会被删除，不可恢复。")
            }
            .alert("真的注销吗？", isPresented: $showDeleteAccountConfirm2) {
                Button("确认注销", role: .destructive) {
                    deleteAccount()
                }
                Button("再想想", role: .cancel) {}
            } message: {
                Text("这是最后一次确认。注销后无法找回这个账号和里面的数据。")
            }
            .alert("账号已注销", isPresented: $deleteAccountDone) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("账号和数据已删除，本机也已清空。")
            }
            .alert("注销没成功", isPresented: Binding(
                get: { deleteAccountError != nil },
                set: { if !$0 { deleteAccountError = nil } }
            )) {
                Button("知道了", role: .cancel) { deleteAccountError = nil }
            } message: {
                Text(deleteAccountError ?? "")
            }
            .confirmationDialog("退出账号？", isPresented: $showLogoutConfirm,
                                titleVisibility: .visible) {
                Button("确认退出", role: .destructive) {
                    store.logout()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("退出后本机上的连卜、好运、喜欢、记录、计划进度、生日档案会清空；数据都在账号里，重新登录就拉回来。")
            }
            .task {
                store.syncRemote()
                await loadReadings()
                await loadLikes()
            }
            .onChange(of: store.isLoggedIn) { _, loggedIn in
                if loggedIn {
                    store.syncRemote()
                    Task {
                        await loadReadings()
                        await loadLikes()
                    }
                } else {
                    // 退出后记录/喜欢立即清空，界面回未登录态
                    //（其余数据 Store.logout 已清）。
                    readings = []
                    readingsLoaded = false
                    readingsFailed = false
                    likedItems = []
                    likedLoaded = false
                    likedFailed = false
                }
            }
        }
    }

    // MARK: 未登录

    /// 登录卡：头像占位 + 登录按钮。不显示假昵称/统计。
    private var loginCard: some View {
        HStack(spacing: 16) {
            Image(systemName: "person.fill")
                .font(.system(size: 26))
                .frame(width: 64, height: 64)
                .background(Color.primary.opacity(0.06), in: Circle())
                .foregroundStyle(DS.ColorToken.textSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("登录咕咕噜噜")
                    .font(.system(size: 20, weight: .bold))
                Text("连卜、好运、喜欢和记录跟着账号走")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button {
                showLogin = true
            } label: {
                Text("登录")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 20)
                    .frame(height: 38)
                    .background(DS.ColorToken.brandRed, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("登录")
        }
        .dsCard()
    }

    /// 喜欢与占卜记录合并一个登录引导，不重复放按钮（登录按钮在上面登录卡）。
    private var loginGuideCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            guideRow(icon: "heart", title: "我喜欢的",
                     message: "点过爱心的每日一卜和章节，登录后收在这里。")
            rowDivider
            guideRow(icon: "sparkles", title: "占卜记录",
                     message: "每一次占卜的解读，登录后跟着账号走。")
        }
        .dsCard()
    }

    private func guideRow(icon: String, title: String, message: String) -> some View {
        HStack(spacing: 14) {
            settingIcon(icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(DS.FontToken.body)
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text(message)
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "lock")
                .font(.system(size: 13))
                .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(message)")
    }

    /// 未登录设置只留设备项：通知提醒、版本。
    private var deviceSettingsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "设置")
                .padding(.bottom, 2)
            NavigationLink {
                NotificationSettingsView()
            } label: {
                settingRow(icon: "bell", title: "通知提醒",
                           value: notifications.enabledCount == 0
                               ? "未开启" : "已开 \(notifications.enabledCount) 项")
            }
            .buttonStyle(.plain)
            rowDivider
            feedbackAndLegalRows
            rowDivider
            settingRow(icon: "info.circle", title: "版本", value: versionText,
                       showChevron: false)
        }
        .dsCard()
    }

    /// 意见反馈 + 隐私政策 + 用户协议：未登录/已登录设置共用，
    /// 协议走 Safari 内嵌打开后端网页，未登录也能看。
    private var feedbackAndLegalRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink {
                FeedbackView()
            } label: {
                settingRow(icon: "envelope", title: "意见反馈",
                           value: "告诉我们哪里不好用")
            }
            .buttonStyle(.plain)
            rowDivider
            Button {
                legalPage = LegalPage(title: "隐私政策",
                                      url: URL(string: "https://snaptiksave.pro/privacy")!)
            } label: {
                settingRow(icon: "hand.raised", title: "隐私政策", value: "")
            }
            .buttonStyle(PressableStyle())
            rowDivider
            Button {
                legalPage = LegalPage(title: "用户协议",
                                      url: URL(string: "https://snaptiksave.pro/terms")!)
            } label: {
                settingRow(icon: "doc.text", title: "用户协议", value: "")
            }
            .buttonStyle(PressableStyle())
            rowDivider
            Button {
                legalPage = LegalPage(title: "帮助与支持",
                                      url: URL(string: "https://snaptiksave.pro/support")!)
            } label: {
                settingRow(icon: "questionmark.circle", title: "帮助与支持", value: "")
            }
            .buttonStyle(PressableStyle())
            rowDivider
            NavigationLink {
                CreditsView()
            } label: {
                settingRow(icon: "heart.text.square", title: "关于与致谢",
                           value: "素材署名与许可")
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 已登录头部与统计

    private var headerCard: some View {
        HStack(spacing: 16) {
            NavigationLink {
                EditProfileView(mode: .edit)
            } label: {
                HStack(spacing: 16) {
                    AvatarView(avatarUrl: store.avatarUrl,
                               nickname: store.nickname, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.nickname.isEmpty ? "设置昵称" : store.nickname)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .lineLimit(1)
                        Text(store.checkedInToday ? "今天已卜，明天见" : "今天还没卜")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.nickname.isEmpty
                                ? "编辑资料，设置昵称"
                                : "编辑资料，\(store.nickname)")
            Spacer(minLength: 0)
            if !store.checkedInToday {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        store.checkIn()
                    }
                } label: {
                    Text("卜一下")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .background(DS.ColorToken.brandRed, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("打卡")
            }
        }
        .dsCard()
        .accessibilityElement(children: .contain)
    }

    private func statsCard(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 0) {
            Button {
                if !store.checkedInToday {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        store.checkIn()
                    }
                }
            } label: {
                stat(value: "\(store.streak)", label: "连卜天数", icon: "bolt.fill")
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(store.checkedInToday
                                ? "连卜 \(store.streak) 天，今天已卜"
                                : "连卜 \(store.streak) 天，点一下打卡")
            statDivider
            NavigationLink {
                LuckView()
            } label: {
                stat(value: "\(displayLuck)", label: "好运值", icon: "fish")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("好运值 \(displayLuck)，点此攒好运")
            statDivider
            Button {
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo("profileLikes", anchor: .top)
                }
            } label: {
                stat(value: "\(displayLikesCount)", label: "我喜欢的", icon: "heart.fill")
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("我喜欢的 \(displayLikesCount) 条，点此查看")
        }
        .dsCard(padding: 18)
    }

    private func stat(value: String, label: String, icon: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ColorToken.brandRed)
                Text(value)
                    .font(.system(size: 22, weight: .bold))
                    .contentTransition(.numericText())
            }
            Text(label)
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value)")
    }

    private var statDivider: some View {
        Rectangle()
            .fill(DS.ColorToken.separator)
            .frame(width: 1, height: 36)
    }

    // MARK: 我喜欢的（/favorites：每日点赞 + 章节喜欢）

    private var likesCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "我喜欢的")
                .padding(.bottom, 2)
            if !likedLoaded {
                LoadingView(message: "喜欢加载中…")
            } else if likedFailed {
                EmptyStateView(icon: "wifi.slash",
                               title: "喜欢没拉到",
                               message: "网络不通或服务器开小差，稍后再试。",
                               actionTitle: "重试") {
                    likedLoaded = false
                    Task { await loadLikes() }
                }
            } else if likedItems.isEmpty {
                EmptyStateView(icon: "heart",
                               title: "还没有喜欢的",
                               message: "给每日一卜或读到的章节点个爱心，会收在这里。")
            } else {
                ForEach(Array(likedItems.enumerated()), id: \.element.id) { index, item in
                    likeRow(item)
                    if index < likedItems.count - 1 {
                        Divider()
                            .overlay(DS.ColorToken.separator)
                            .padding(.leading, 50)
                    }
                }
            }
        }
        .dsCard()
    }

    @ViewBuilder
    private func likeRow(_ item: APIClient.Favorite) -> some View {
        HStack(spacing: 4) {
            if item.kind == "daily" {
                HStack(spacing: 14) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15))
                        .frame(width: 36, height: 48)
                        .background(DS.ColorToken.brandRed.opacity(0.1),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(DS.ColorToken.brandRed)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.text?.isEmpty == false ? item.text! : "每日一卜")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if let source = item.source, !source.isEmpty {
                            Text(source)
                                .font(DS.FontToken.caption)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("喜欢的每日一卜：\(item.text ?? "")")
            } else {
                NavigationLink {
                    chapterDestination(item)
                } label: {
                    HStack(spacing: 14) {
                        BookCoverView(title: item.bookTitle ?? "喜欢的章节",
                                      coverID: item.bookId ?? item.refId,
                                      width: 36, height: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(item.bookTitle ?? "喜欢的章节") · \(item.chapterTitle ?? item.refId)")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.ColorToken.textPrimary)
                                .lineLimit(1)
                            Text("章节")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("喜欢的章节：\(item.bookTitle ?? "")，\(item.chapterTitle ?? "")")
            }
            Button {
                unlike(item)
            } label: {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(DS.ColorToken.brandRed)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("取消喜欢")
        }
    }

    /// 章节喜欢点进阅读：有 bookId 按 id 直达 ChapterView；
    /// 缺书目信息（旧数据）给简单详情，不编造内容。
    @ViewBuilder
    private func chapterDestination(_ item: APIClient.Favorite) -> some View {
        if let bookId = item.bookId, !bookId.isEmpty {
            ChapterView(bookId: bookId,
                        bookTitle: item.bookTitle ?? "喜欢的章节",
                        chapterId: item.refId,
                        chapterTitle: item.chapterTitle ?? "章节")
        } else if let seed = seedPair(for: item.refId) {
            ChapterView(book: seed.0, chapter: seed.1)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.bookTitle ?? "喜欢的章节")
                            .font(DS.FontToken.title)
                        Text(item.chapterTitle ?? item.refId)
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Text("这条喜欢缺少书目信息，可能是旧版本留下的。点爱心取消喜欢，或联网重新登录后再试。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .dsCard()
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 8)
            }
            .background(DS.ColorToken.background)
            .navigationTitle("我喜欢的")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func seedPair(for chapterId: String) -> (Book, Chapter)? {
        for book in SeedData.books {
            if let chapter = book.chapters.first(where: { $0.id == chapterId }) {
                return (book, chapter)
            }
        }
        return nil
    }

    /// 取消喜欢：daily 取消点赞，chapter 取消喜欢；列表立即移除。
    private func unlike(_ item: APIClient.Favorite) {
        withAnimation(.easeInOut(duration: 0.25)) {
            likedItems.removeAll { $0.id == item.id }
        }
        if item.kind == "daily" {
            store.unlikeDailyFavorite(item.refId)
        } else {
            if store.favorites.contains(item.refId) {
                store.toggleFavorite(item.refId)
            }
            store.favoriteMeta.removeValue(forKey: item.refId)
        }
    }

    // MARK: 占卜记录（/readings）

    private var readingsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "占卜记录")
                .padding(.bottom, 2)
            if !readingsLoaded {
                LoadingView(message: "记录加载中…")
            } else if readingsFailed {
                EmptyStateView(icon: "wifi.slash",
                               title: "记录没拉到",
                               message: "网络不通或服务器开小差，稍后再试。",
                               actionTitle: "重试") {
                    readingsLoaded = false
                    Task { await loadReadings() }
                }
            } else if readings.isEmpty {
                EmptyStateView(icon: "sparkles",
                               title: "还没占卜记录",
                               message: "去占卜页卜一下，记录会收在这里。")
            } else {
                ForEach(Array(readings.enumerated()), id: \.element.id) { index, record in
                    NavigationLink {
                        ReadingRecordDetailView(record: record)
                    } label: {
                        HStack(spacing: 14) {
                            Text(String(schoolName(record.school).prefix(1)))
                                .font(.system(size: 15, weight: .semibold, design: .serif))
                                .frame(width: 38, height: 38)
                                .background(Color.primary.opacity(0.05), in: Circle())
                                .foregroundStyle(DS.ColorToken.textPrimary)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(schoolName(record.school))
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(DS.ColorToken.textPrimary)
                                    Text(readingDateText(record.createdAt))
                                        .font(DS.FontToken.caption)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                }
                                if let interpretation = record.interpretation,
                                   !interpretation.isEmpty {
                                    Text(AIMarkdown.plainText(interpretation))
                                        .font(DS.FontToken.caption)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(schoolName(record.school))占卜记录，\(readingDateText(record.createdAt))")
                    if index < readings.count - 1 {
                        Divider()
                            .overlay(DS.ColorToken.separator)
                            .padding(.leading, 52)
                    }
                }
            }
        }
        .dsCard()
    }

    private func schoolName(_ schoolId: String) -> String {
        SeedData.schools.first { $0.id == schoolId }?.name ?? schoolId
    }

    /// createdAt 为 epoch（秒；若是毫秒自动换算）。
    private func readingDateText(_ createdAt: Int) -> String {
        let seconds = createdAt > 10_000_000_000
            ? Double(createdAt) / 1000 : Double(createdAt)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: seconds))
    }

    // MARK: 隐私（已登录）

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "隐私")
                .padding(.bottom, 2)
            HStack(spacing: 14) {
                settingIcon("sparkles")
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 数据授权")
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text("生成解读时把出生信息和提问发送给 DeepSeek")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: Binding(
                    get: { AIConsent.granted },
                    set: { AIConsent.granted = $0; aiConsentRefresh.toggle() }))
                    .labelsHidden()
                    .tint(DS.ColorToken.brandRed)
                    .accessibilityLabel("AI 数据授权")
            }
            .padding(.vertical, 11)
            .id(aiConsentRefresh)
        }
        .dsCard()
    }

    // MARK: 设置（已登录）

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "设置")
                .padding(.bottom, 2)

            NavigationLink {
                EditProfileView(mode: .edit)
            } label: {
                settingRow(icon: "person", title: "编辑资料",
                           value: store.nickname.isEmpty ? "设置昵称和头像" : store.nickname)
            }
            .buttonStyle(.plain)
            rowDivider

            NavigationLink {
                BirthProfilePage()
            } label: {
                settingRow(icon: "calendar", title: "生日档案",
                           value: "\(store.profile.useLunar ? "农历" : "阳历") \(store.profile.year)-\(store.profile.month)-\(store.profile.day)")
            }
            .buttonStyle(.plain)
            rowDivider

            NavigationLink {
                NotificationSettingsView()
            } label: {
                settingRow(icon: "bell", title: "通知提醒",
                           value: notifications.enabledCount == 0
                               ? "未开启" : "已开 \(notifications.enabledCount) 项")
            }
            .buttonStyle(.plain)
            rowDivider

            NavigationLink {
                BlockedUsersView()
            } label: {
                settingRow(icon: "person.slash", title: "已拉黑",
                           value: "查看和解除拉黑")
            }
            .buttonStyle(.plain)
            rowDivider

            feedbackAndLegalRows
            rowDivider

            Button {
                showDeleteAccountConfirm1 = true
            } label: {
                settingRow(icon: "trash", title: "注销账号",
                           value: deletingAccount ? "注销中…" : "删除账号和全部数据",
                           destructive: true)
            }
            .buttonStyle(PressableStyle())
            .disabled(deletingAccount)
            rowDivider

            Button {
                showLogoutConfirm = true
            } label: {
                settingRow(icon: "rectangle.portrait.and.arrow.right", title: "退出账号",
                           value: "退出后本机数据清空",
                           destructive: true)
            }
            .buttonStyle(PressableStyle())
            rowDivider

            settingRow(icon: "info.circle", title: "版本", value: versionText,
                       showChevron: false)
        }
        .dsCard()
    }

    private var rowDivider: some View {
        Divider()
            .overlay(DS.ColorToken.separator)
            .padding(.leading, 52)
    }

    private func settingIcon(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 16))
            .frame(width: 38, height: 38)
            .background(Color.primary.opacity(0.05), in: Circle())
            .foregroundStyle(DS.ColorToken.textPrimary)
    }

    /// 版本号读 Bundle（MARKETING_VERSION / CURRENT_PROJECT_VERSION），不写死。
    private var versionText: String { APIClient.appVersion }

    private func settingRow(icon: String, title: String, value: String,
                            showChevron: Bool = true,
                            destructive: Bool = false) -> some View {
        HStack(spacing: 14) {
            settingIcon(icon)
            Text(title)
                .font(DS.FontToken.body)
                .foregroundStyle(destructive ? .red : DS.ColorToken.textPrimary)
            Spacer(minLength: 0)
            Text(value)
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .lineLimit(1)
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
            }
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(value)")
    }
}

// MARK: - 隐私政策 / 用户协议（Safari 内嵌）与意见反馈（build 9）

/// 协议网页：后端 /privacy、/terms，未登录也能打开。
private struct LegalPage: Identifiable {
    let title: String
    let url: URL
    var id: String { url.absoluteString }
}

private struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController,
                                context: Context) {}
}

/// 意见反馈（POST /feedback）：未登录也能交，联系方式可选。
struct FeedbackView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var content = ""
    @State private var contact = ""
    @State private var sending = false
    @State private var sent = false
    @State private var errorMessage: String?

    private var trimmedContent: String {
        content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var canSend: Bool { !sending && !trimmedContent.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                if sent {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(DS.ColorToken.brandRed)
                        Text("收到了，谢谢你")
                            .font(DS.FontToken.title)
                        Text("我们会认真看。留了联系方式的话，可能会回你。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Button {
                            dismiss()
                        } label: {
                            Text("返回")
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 22)
                                .frame(height: 40)
                                .background(Color.primary, in: Capsule())
                                .foregroundStyle(DS.ColorToken.onAccent)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("返回")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .dsCard()
                    .riseIn(0)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "想说什么")
                        TextEditor(text: $content)
                            .font(DS.FontToken.body)
                            .frame(minHeight: 140)
                            .padding(8)
                            .background(Color.primary.opacity(0.04),
                                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                             style: .continuous))
                            .accessibilityLabel("反馈内容")
                        Text("哪里不好用、想要什么功能、哪里算错了，都可以说。")
                            .font(DS.FontToken.caption)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    .dsCard()
                    .riseIn(0)

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "联系方式（可选）")
                        TextField("邮箱或微信，不留也行", text: $contact)
                            .font(DS.FontToken.body)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(Color.primary.opacity(0.04),
                                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                             style: .continuous))
                            .accessibilityLabel("联系方式，可选")
                    }
                    .dsCard()
                    .riseIn(1)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(DS.FontToken.sub)
                            .foregroundStyle(.red)
                            .accessibilityLabel("提示：\(errorMessage)")
                    }

                    Button {
                        send()
                    } label: {
                        HStack(spacing: 8) {
                            if sending { ProgressView().tint(DS.ColorToken.onAccent) }
                            Text("提交反馈")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(canSend ? Color.primary : Color.primary.opacity(0.25),
                                    in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(!canSend)
                    .riseIn(2)
                    .accessibilityLabel("提交反馈")
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("意见反馈")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func send() {
        guard canSend else { return }
        sending = true
        errorMessage = nil
        let trimmedContact = contact.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { @MainActor in
            defer { sending = false }
            do {
                try await APIClient.shared.submitFeedback(
                    content: trimmedContent,
                    contact: trimmedContact.isEmpty ? nil : trimmedContact)
                sent = true
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? "没提交上，联网后再试。"
            }
        }
    }
}

// MARK: - 头像（真图 / 预设 / 昵称首字）

/// 预设头像：avatarUrl 存 "preset:<id>"，8 个可选，PATCH /me 同步账号。
struct PresetAvatar: Identifiable {
    let id: String
    let emoji: String
    let color: Color

    static let all: [PresetAvatar] = [
        PresetAvatar(id: "1", emoji: "🦊", color: Color(red: 0.98, green: 0.55, blue: 0.25)),
        PresetAvatar(id: "2", emoji: "🐼", color: Color(red: 0.45, green: 0.55, blue: 0.50)),
        PresetAvatar(id: "3", emoji: "🐰", color: Color(red: 0.95, green: 0.65, blue: 0.75)),
        PresetAvatar(id: "4", emoji: "🦉", color: Color(red: 0.55, green: 0.45, blue: 0.80)),
        PresetAvatar(id: "5", emoji: "🐢", color: Color(red: 0.35, green: 0.70, blue: 0.45)),
        PresetAvatar(id: "6", emoji: "🦌", color: Color(red: 0.80, green: 0.60, blue: 0.35)),
        PresetAvatar(id: "7", emoji: "🐳", color: Color(red: 0.30, green: 0.60, blue: 0.90)),
        PresetAvatar(id: "8", emoji: "🦋", color: Color(red: 0.75, green: 0.50, blue: 0.90)),
    ]

    var avatarUrlValue: String { "preset:\(id)" }

    static func from(avatarUrl: String) -> PresetAvatar? {
        guard avatarUrl.hasPrefix("preset:") else { return nil }
        let id = String(avatarUrl.dropFirst("preset:".count))
        return all.first { $0.id == id }
    }
}

/// 头像展示：https 真图（AsyncImage）/ 预设 emoji / 昵称首字 / 「卜」占位。
struct AvatarView: View {
    let avatarUrl: String
    let nickname: String
    var size: CGFloat = 64

    var body: some View {
        Group {
            if let preset = PresetAvatar.from(avatarUrl: avatarUrl) {
                Text(preset.emoji)
                    .font(.system(size: size * 0.52))
                    .frame(width: size, height: size)
                    .background(preset.color.opacity(0.25), in: Circle())
            } else if let url = URL(string: avatarUrl.hasPrefix("http") ? avatarUrl : "https://snaptiksave.pro" + avatarUrl), avatarUrl.hasPrefix("http") || avatarUrl.hasPrefix("/") {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        fallback
                    }
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
                .contentShape(Circle())
            } else {
                fallback
            }
        }
        .accessibilityHidden(true)
    }

    private var fallback: some View {
        Text(nickname.isEmpty ? "卜" : String(nickname.prefix(1)))
            .font(.system(size: size * 0.42, weight: .bold, design: .serif))
            .frame(width: size, height: size)
            .background(Color.primary, in: Circle())
            .foregroundStyle(DS.ColorToken.onAccent)
    }
}

// MARK: - 生日档案页

/// 生日档案入口页，用 B 组 BirthdayPickerView（农历/阳历滚轮）；
/// 改动经 Store 防抖 PUT 到账号，状态行如实显示。
struct BirthProfilePage: View {
    @EnvironmentObject private var store: BubuStore
    @State private var saving = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                Text("中国流派默认农历，紫微按农历、八字按节气。生日档案存账号，换手机也在。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .riseIn(0)
                BirthdayPickerView(profile: $store.profile).riseIn(1)
                HStack(spacing: 8) {
                    Image(systemName: store.birthProfileSynced
                          ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath")
                        .foregroundStyle(store.birthProfileSynced
                                         ? DS.ColorToken.brandRed
                                         : DS.ColorToken.textSecondary)
                    Text(store.birthProfileSynced ? "已同步到账号" : "改动会自动同步到账号")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Spacer(minLength: 0)
                    Button {
                        saving = true
                        message = nil
                        Task { @MainActor in
                            let ok = await store.saveBirthProfile()
                            saving = false
                            message = ok ? "生日档案已存到账号。" : "没同步上，联网后再试。"
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if saving { ProgressView() }
                            Text("保存")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(saving)
                    .accessibilityLabel("保存生日档案到账号")
                }
                .dsCard()
                .riseIn(2)
                if let message {
                    Text(message)
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .accessibilityLabel("提示：\(message)")
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("生日档案")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 编辑资料 / 首次登录资料引导

/// 编辑资料页：选图上传（PhotosPicker -> POST /me/avatar）、
/// 选预设头像（8 个）、昵称、生日档案入口，保存 PATCH /me。
/// mode=.setup 是首次登录引导：可跳过，但昵称必填才算完成
/// （profileSet）；生日走生日档案页入口（B 组 BirthdayPickerView）。
struct EditProfileView: View {
    enum Mode { case edit, setup }

    let mode: Mode
    @EnvironmentObject private var store: BubuStore
    @Environment(\.dismiss) private var dismiss
    @State private var nicknameDraft = ""
    /// 待保存的头像值（https 地址或 preset:<id>）；nil = 没改。
    @State private var pendingAvatarUrl: String?
    @State private var pickedImage: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var saving = false
    @State private var message: String?

    private var trimmedNickname: String {
        nicknameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var canSave: Bool {
        !saving && !trimmedNickname.isEmpty
    }
    private var previewAvatarUrl: String {
        pendingAvatarUrl ?? store.avatarUrl
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                if mode == .setup {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("设置你的资料")
                            .font(.system(size: 24, weight: .bold, design: .serif))
                        Text("昵称必填，头像和生日可以之后再补。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    .riseIn(0)
                }

                avatarCard.riseIn(1)
                nicknameCard.riseIn(2)

                NavigationLink {
                    BirthProfilePage()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "calendar")
                            .font(.system(size: 16))
                            .frame(width: 38, height: 38)
                            .background(Color.primary.opacity(0.05), in: Circle())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("生日档案")
                                .font(DS.FontToken.body)
                                .foregroundStyle(DS.ColorToken.textPrimary)
                            Text("\(store.profile.useLunar ? "农历" : "阳历") \(store.profile.year)-\(store.profile.month)-\(store.profile.day)，存账号")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .dsCard()
                .riseIn(3)
                .accessibilityLabel("生日档案")

                if let message {
                    Text(message)
                        .font(DS.FontToken.sub)
                        .foregroundStyle(.red)
                        .accessibilityLabel("提示：\(message)")
                }

                Button {
                    save()
                } label: {
                    HStack(spacing: 8) {
                        if saving { ProgressView().tint(DS.ColorToken.onAccent) }
                        Text(mode == .setup ? "完成" : "保存")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(canSave ? Color.primary : Color.primary.opacity(0.25),
                                in: Capsule())
                    .foregroundStyle(DS.ColorToken.onAccent)
                }
                .buttonStyle(PressableStyle())
                .disabled(!canSave)
                .riseIn(4)
                .accessibilityLabel(mode == .setup ? "完成资料设置" : "保存资料")

                if mode == .setup {
                    Button {
                        store.showProfileSetup = false
                        dismiss()
                    } label: {
                        Text("先跳过")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("跳过资料设置")
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 12)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(mode == .setup ? "设置资料" : "编辑资料")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if nicknameDraft.isEmpty { nicknameDraft = store.nickname }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    pickedImage = image
                    pendingAvatarUrl = nil
                    message = nil
                } else {
                    message = "这张图读不出来，换一张试试。"
                }
            }
        }
    }

    private var avatarCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "头像")
            HStack(spacing: 16) {
                if let pickedImage {
                    Image(uiImage: pickedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(Circle())
                        .contentShape(Circle())
                        .accessibilityHidden(true)
                } else {
                    AvatarView(avatarUrl: previewAvatarUrl,
                               nickname: trimmedNickname, size: 72)
                }
                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Text("从相册选图")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 18)
                            .frame(height: 38)
                            .background(Color.primary.opacity(0.05), in: Capsule())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                    }
                    .accessibilityLabel("从相册选头像图")
                    Text("或选一个预设头像")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                Spacer(minLength: 0)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12),
                                     count: 4),
                      spacing: 12) {
                ForEach(PresetAvatar.all) { preset in
                    Button {
                        pickedImage = nil
                        pickerItem = nil
                        pendingAvatarUrl = preset.avatarUrlValue
                    } label: {
                        Text(preset.emoji)
                            .font(.system(size: 30))
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .background(preset.color.opacity(0.25), in: Circle())
                            .overlay(
                                Circle().stroke(
                                    previewAvatarUrl == preset.avatarUrlValue
                                        && pickedImage == nil
                                        ? DS.ColorToken.brandRed : Color.clear,
                                    lineWidth: 2.5))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("预设头像\(preset.emoji)")
                    .accessibilityAddTraits(
                        previewAvatarUrl == preset.avatarUrlValue && pickedImage == nil
                            ? [.isSelected] : [])
                }
            }
        }
        .dsCard()
    }

    private var nicknameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "昵称")
            TextField("给自己起个昵称", text: $nicknameDraft)
                .font(DS.FontToken.body)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                 style: .continuous))
                .accessibilityLabel("昵称")
            if trimmedNickname.isEmpty {
                Text("昵称必填，填了才算资料设置完成。")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
        .dsCard()
    }

    private func save() {
        guard canSave else { return }
        saving = true
        message = nil
        Task { @MainActor in
            defer { saving = false }
            // 选了新图先上传拿 avatarUrl，再和昵称一起 PATCH。
            var avatarToSave = pendingAvatarUrl
            if let pickedImage {
                guard let data = Self.avatarJPEGData(pickedImage) else {
                    message = "这张图处理不了，换一张试试。"
                    return
                }
                do {
                    avatarToSave = try await APIClient.shared.uploadAvatar(
                        imageData: data, contentType: "image/jpeg")
                } catch {
                    message = (error as? LocalizedError)?.errorDescription
                        ?? "头像没传上去，再试一次。"
                    return
                }
            }
            let ok = await store.saveProfile(nickname: trimmedNickname,
                                             avatarUrl: avatarToSave)
            if ok {
                store.showProfileSetup = false
                dismiss()
            } else {
                message = "资料没存上，联网后再试。"
            }
        }
    }

    /// 头像图压到最长边 512 的 JPEG，上传不占流量。
    private static func avatarJPEGData(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 512
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.85)
    }
}

/// 通知提醒设置：每日一卜 / 计划 / 连卜断签三类本地提醒，
/// 开关时申请系统权限，改时间立即重排（NotificationManager）。
/// 主页铃铛和「我的 > 设置 > 通知提醒」都进这里。
struct NotificationSettingsView: View {
    @ObservedObject private var notifications = NotificationManager.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                Text("提醒只在这台手机上排，退出账号也不会关。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .riseIn(0)

                if notifications.authorizationStatus == .denied {
                    deniedCard.riseIn(1)
                }

                VStack(alignment: .leading, spacing: 0) {
                    reminderRow(kind: .daily, icon: "sun.max",
                                title: "每日一卜",
                                subtitle: "每天早上提醒看新的一句")
                    rowDivider
                    reminderRow(kind: .plan, icon: "calendar",
                                title: "计划提醒",
                                subtitle: "每天提醒留几分钟给计划")
                    rowDivider
                    reminderRow(kind: .streak, icon: "bolt",
                                title: "连卜断签提醒",
                                subtitle: "晚间还没打卡时提醒，已打卡不打扰")
                }
                .dsCard()
                .riseIn(2)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("通知提醒")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            notifications.refreshAuthorizationStatus()
        }
    }

    private var deniedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("通知权限被关了")
                .font(DS.FontToken.title)
            Text("系统不让咕咕噜噜发提醒，开关打开也不会响。去系统设置里把通知打开。")
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("去系统设置")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 18)
                    .frame(height: 38)
                    .background(Color.primary, in: Capsule())
                    .foregroundStyle(DS.ColorToken.onAccent)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("去系统设置打开通知权限")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard()
    }

    private var rowDivider: some View {
        Divider()
            .overlay(DS.ColorToken.separator)
            .padding(.leading, 52)
    }

    private func reminderRow(kind: NotificationManager.Kind, icon: String,
                             title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .foregroundStyle(DS.ColorToken.textPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text(subtitle)
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                Spacer(minLength: 0)
                Toggle(title, isOn: Binding(
                    get: { notifications.isEnabled(kind) },
                    set: { notifications.setEnabled(kind, $0) }))
                    .labelsHidden()
                    .tint(DS.ColorToken.brandRed)
                    .accessibilityLabel("\(title)开关")
            }
            .padding(.vertical, 11)

            if notifications.isEnabled(kind) {
                HStack(spacing: 14) {
                    Spacer().frame(width: 38)
                    Text("提醒时间")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Spacer(minLength: 0)
                    DatePicker("提醒时间", selection: Binding(
                        get: { notifications.time(kind) },
                        set: { notifications.setTime(kind, $0) }),
                               displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .accessibilityLabel("\(title)提醒时间")
                }
                .padding(.bottom, 11)
            }
        }
    }
}

/// 占卜记录详情：流派 + 时间 + 解读全文。
struct ReadingRecordDetailView: View {
    let record: APIClient.ReadingRecord

    private var schoolName: String {
        SeedData.schools.first { $0.id == record.school }?.name ?? record.school
    }

    private var dateText: String {
        let seconds = record.createdAt > 10_000_000_000
            ? Double(record.createdAt) / 1000 : Double(record.createdAt)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: seconds))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(schoolName)
                        .font(.system(size: 22, weight: .bold, design: .serif))
                    Text(dateText)
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .riseIn(0)

                VStack(alignment: .leading, spacing: 8) {
                    Text("解读")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    if let interpretation = record.interpretation,
                       !interpretation.isEmpty {
                        AITextView(text: interpretation)
                        AIDisclaimerFooter(text: interpretation)
                    } else {
                        Text("这次没留下解读文字。")
                            .font(DS.FontToken.body)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()
                .riseIn(1)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("占卜记录")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 登录页：邮箱验证码 + Apple 登录。token 存 Keychain（APIClient）。
/// Sign in with Apple 的 entitlement 已写进 Bubu.entitlements；
/// 上 TestFlight 前需在开发者后台给 App ID 开启该 capability（和推送一起），
/// 否则手动签名 profile 不含该 entitlement，archive 会失败。
struct LoginView: View {
    @EnvironmentObject private var store: BubuStore
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var isLoading = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("登录咕咕噜噜")
                            .font(.system(size: 26, weight: .bold, design: .serif))
                        Text("登录后连卜、好运、占卜记录跟着账号走。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    .riseIn(0)

                    VStack(alignment: .leading, spacing: 12) {
                        TextField("邮箱", text: $email)
                            .font(DS.FontToken.body)
                            .keyboardType(.emailAddress)
                            .textContentType(.emailAddress)
                            .autocapitalization(.none)
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(Color.primary.opacity(0.04),
                                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                             style: .continuous))
                            .accessibilityLabel("邮箱")
                        if codeSent {
                            TextField("6 位验证码", text: $code)
                                .font(DS.FontToken.body)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .background(Color.primary.opacity(0.04),
                                            in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                                 style: .continuous))
                                .accessibilityLabel("验证码")
                        }
                        Button {
                            codeSent ? verify() : sendCode()
                        } label: {
                            HStack(spacing: 8) {
                                if isLoading { ProgressView().tint(DS.ColorToken.onAccent) }
                                Text(codeSent ? "登录" : "发送验证码")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color.primary, in: Capsule())
                            .foregroundStyle(DS.ColorToken.onAccent)
                        }
                        .buttonStyle(PressableStyle())
                        .disabled(isLoading || email.isEmpty || (codeSent && code.isEmpty))
                    }
                    .dsCard()
                    .riseIn(1)

                    SignInWithAppleButton(.signIn) { request in
                        request.requestedScopes = [.fullName, .email]
                    } onCompletion: { result in
                        handleApple(result)
                    }
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 50)
                    .clipShape(Capsule())
                    .riseIn(2)

                    if let message {
                        Text(message)
                            .font(DS.FontToken.sub)
                            .foregroundStyle(.red)
                            .accessibilityLabel("提示：\(message)")
                    }
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .navigationTitle("登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func sendCode() {
        isLoading = true
        message = nil
        Task { @MainActor in
            defer { isLoading = false }
            do {
                try await APIClient.shared.sendEmailCode(email: email)
                codeSent = true
                message = nil
            } catch {
                message = (error as? LocalizedError)?.errorDescription ?? "验证码没发出去，稍后再试。"
            }
        }
    }

    private func verify() {
        isLoading = true
        message = nil
        Task { @MainActor in
            defer { isLoading = false }
            do {
                try await APIClient.shared.verifyEmail(email: email, code: code)
                store.refreshLoginState()
                // 全量拉账号数据覆盖本地；profileSet=false 时弹资料引导。
                store.syncRemote(afterLogin: true)
                dismiss()
            } catch {
                message = (error as? LocalizedError)?.errorDescription ?? "验证码不对或过期了。"
            }
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken,
                  let token = String(data: data, encoding: .utf8) else {
                message = "Apple 登录没拿到凭证，再试一次。"
                return
            }
            isLoading = true
            Task { @MainActor in
                defer { isLoading = false }
                do {
                    let code = credential.authorizationCode
                        .flatMap { String(data: $0, encoding: .utf8) }
                    try await APIClient.shared.loginWithApple(
                        identityToken: token, authorizationCode: code)
                    store.refreshLoginState()
                    store.syncRemote(afterLogin: true)
                    dismiss()
                } catch {
                    message = (error as? LocalizedError)?.errorDescription ?? "Apple 登录失败，稍后再试。"
                }
            }
        case .failure:
            message = "Apple 登录取消或失败。"
        }
    }
}


// MARK: - 关于与致谢（CC 素材署名，审核修复 build 21）

/// 练功等媒体中 CC BY / CC BY-SA 素材的署名清单，未登录也可查看。
/// 数据来源：bubu-content/media 与 media-extra 的授权清单（逐项核实）。
struct CreditsView: View {
    private struct Credit: Identifiable {
        let name: String
        let author: String
        let license: String
        let source: String
        var id: String { source + name }
    }

    private let credits: [Credit] = [
        Credit(name: "BaDuanJin 1（八段锦第一式真人图，系列1-8）", author: "Alexander Callegari + 相同方式共享（SA）", license: "CC BY-SA 3.0 de", source: "https://commons.wikimedia.org/wiki/File:BaDuanJin_1.jpg"),
        Credit(name: "Illustrations of Yi Jin Jing（易筋经图谱）", author: "Sidharthshanon + SA", license: "CC BY-SA 4.0", source: "https://commons.wikimedia.org/wiki/File:Illustrations_of_Yi_Jin_Jing.jpg"),
        Credit(name: "DichCanKinh-Yi Jin Jing", author: "Newone + SA", license: "CC BY-SA 3.0", source: "https://commons.wikimedia.org/wiki/File:DichCanKinh-Yi_Jin_Jing.jpg"),
        Credit(name: "Tai Chi Young and Old", author: "Peter Harrison", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Tai_Chi_Young_and_Old.jpg"),
        Credit(name: "Nitzan Oren practicing Zhan Zhuang（站桩真人图）", author: "Jonathan.bluestein", license: "CC BY 3.0", source: "https://commons.wikimedia.org/wiki/File:Nitzan_Oren_practicing_Zhan_Zhuang.jpg"),
        Credit(name: "Young woman practicing yoga by Victor Tongdee", author: "Victor Tondee", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Young_woman_practicing_yoga_by_Victor_Tongdee.jpg"),
        Credit(name: "Yoga for Beginners 18min（教学视频 ogv）", author: "Nobody60 + SA", license: "CC BY-SA 3.0", source: "https://commons.wikimedia.org/wiki/File:Yoga_for_Beginners_(18_min.).ogv"),
        Credit(name: "Pranayama in goa", author: "Pinkpanther0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Pranayama_in_goa.jpg"),
        Credit(name: "Meditation for Beginners（视频 ogv）", author: "Nobody60 + SA", license: "CC BY-SA 3.0", source: "https://commons.wikimedia.org/wiki/File:Meditation_for_Beginners.ogv"),
        Credit(name: "Binaural Cuencos de Cuarzo（水晶钵音频 ogg）", author: "Lufke + SA", license: "CC BY-SA 4.0", source: "https://commons.wikimedia.org/wiki/File:Binaural_Cuencos_de_Cuarzo.ogg"),
        Credit(name: "Oceanwavescrushing（海浪声 ogg）", author: "Luftrum", license: "CC BY 3.0", source: "https://commons.wikimedia.org/wiki/File:Oceanwavescrushing.ogg"),
        Credit(name: "Morning yoga - Mattias F", author: "Mattias Frenne", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Morning_yoga_-_Flickr_-_Mattias_F.jpg"),
        Credit(name: "Yoga in the morning", author: "Apoorva Jinka", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Yoga_in_the_morning_(7663105006).jpg"),
        Credit(name: "1 Crystal Singing Bowl Root Note C Amy Sikarskie Energy Healing", author: "Amy Sikarskie / archive.org / CC BY 3.0", license: "CC BY 3.0", source: "https://archive.org/details/1CrystalSingingBowlRootNoteCAmySikarskieEnergyHealing"),
        Credit(name: "54440 Herserange, France - Rain symphony - II - Largo ma non troppo", author: "不要求署名（CC0/PD/PD Mark，建议保留来源；PD Mark 为上传者声明）", license: "CC BY 3.0", source: "https://archive.org/details/aporee_42754_48747"),
        Credit(name: "6110 Montigny-le-Tilleul, Belgique - Birds in the forest", author: "Vincent Duseigne / archive.org / CC BY 3.0", license: "CC BY 3.0", source: "https://archive.org/details/aporee_40371_46105"),
        Credit(name: "Brylie Christopher Oxley - Distant Wind Chimes", author: "Brylie Christopher Oxley / archive.org / CC BY 4.0", license: "CC BY 4.0", source: "https://archive.org/details/BrylieChristopherOxley-DistantWindchimes"),
        Credit(name: "Sound recording of a hand-forged Nepalese Full Moon singing bowl (346.3 Hz, F4).wav", author: "JAMBATI eu / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Sound_recording_of_a_hand-forged_Nepalese_Full_Moon_singing_bowl_(346.3_Hz,_F4).wav"),
        Credit(name: "The sound of a singing bowl.wav", author: "Valera N. Trubin / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:The_sound_of_a_singing_bowl.wav"),
        Credit(name: "Tropical Thunderstorm", author: "Calcuttan / archive.org / CC BY 4.0", license: "CC BY 4.0", source: "https://archive.org/details/soundica-fs-180618-tropical-thunderstorm"),
        Credit(name: "Yonghe,New Taipei City - Thunderstorm", author: "Wu,Tsan-Cheng / archive.org / CC BY 3.0", license: "CC BY 3.0", source: "https://archive.org/details/aporee_17361_34515"),
        Credit(name: "Chinese woodcut; Daoyin exercises, Brocade of the Dragon, 5 Wellcome L0038925.jpg", author: "Wellcome Collection / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Chinese_woodcut;_Daoyin_exercises,_Brocade_of_the_Dragon,_5_Wellcome_L0038925.jpg"),
        Credit(name: "Chinese woodcut; Daoyin exercises, Brocade of the Tiger, 1 Wellcome L0038933.jpg", author: "Wellcome Collection / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Chinese_woodcut;_Daoyin_exercises,_Brocade_of_the_Tiger,_1_Wellcome_L0038933.jpg"),
        Credit(name: "Yoga instructor practising Pranayama.jpg", author: "Pinkpanther0 / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Yoga_instructor_practising_Pranayama.jpg"),
        Credit(name: "Cave Temple 3, Badami.JPG", author: "Dey.sandip / Wikimedia Commons / CC BY 3.0", license: "CC BY 3.0", source: "https://commons.wikimedia.org/wiki/File:Cave_Temple_3,_Badami.JPG"),
        Credit(name: "Huangshan, China (YELLOW MOUNTAIN-LANDSCAPE) (2409745699).jpg", author: "Chi King / Wikimedia Commons / CC BY 2.0", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Huangshan,_China_(YELLOW_MOUNTAIN-LANDSCAPE)_(2409745699).jpg"),
        Credit(name: "Huangshan, China (YELLOW MOUNTAIN-LANDSCAPE) II (1060806421).jpg", author: "Chi King / Wikimedia Commons / CC BY 2.0", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Huangshan,_China_(YELLOW_MOUNTAIN-LANDSCAPE)_II_(1060806421).jpg"),
        Credit(name: "Japanese Incense.jpg", author: "Jun OHWADA / Wikimedia Commons / CC BY 2.0", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Japanese_Incense.jpg"),
        Credit(name: "Sensoji- Bathing Smoke.jpg", author: "Dick Thomas Johnson / Wikimedia Commons / CC BY 2.0", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Sensoji-_Bathing_Smoke.jpg"),
        Credit(name: "Statue of zen master Taisen Deshimaru in the zen garden of the Ryumon ji temple in Weiterswiller (France).jpg", author: "Atreides83 / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Statue_of_zen_master_Taisen_Deshimaru_in_the_zen_garden_of_the_Ryumon_ji_temple_in_Weiterswiller_(France).jpg"),
        Credit(name: "Huangshan, China (YELLOW MOUNTAIN-LANDSCAPE) VIII (1061671042).jpg", author: "Chi King / Wikimedia Commons / CC BY 2.0", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Huangshan,_China_(YELLOW_MOUNTAIN-LANDSCAPE)_VIII_(1061671042).jpg"),
        Credit(name: "C16 Chinese woodcut; Daoyin technique Wellcome L0039766.jpg", author: "Wellcome Collection / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:C16_Chinese_woodcut;_Daoyin_technique_Wellcome_L0039766.jpg"),
        Credit(name: "Duke Johnson stretching for one more yard vs Arkansas State.jpg", author: "Allen Lubitz / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Duke_Johnson_stretching_for_one_more_yard_vs_Arkansas_State.jpg"),
        Credit(name: "Peking, Tai Chi i morgontimmarna.jpg", author: "Foto: Lars Mongs, Arxfoto / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Peking,_Tai_Chi_i_morgontimmarna.jpg"),
        Credit(name: "Chinese woodcut, Famous medical figures; Portrait of Hua Tuo Wellcome L0039320.jpg", author: "Gan Bozong (Tang period, 618-907) / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Chinese_woodcut,_Famous_medical_figures;_Portrait_of_Hua_Tuo_Wellcome_L0039320.jpg"),
        Credit(name: "Chinese woodcut; Daoyin exercises, Brocade of the Tiger, 3 Wellcome L0038935.jpg", author: "Wellcome Collection / Wikimedia Commons / CC BY 4.0", license: "CC BY 4.0", source: "https://commons.wikimedia.org/wiki/File:Chinese_woodcut;_Daoyin_exercises,_Brocade_of_the_Tiger,_3_Wellcome_L0038935.jpg"),
        Credit(name: "Yoga prayer by the Sea.jpg", author: "Abhisek Sarda / Wikimedia Commons / CC BY 2.0", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Yoga_prayer_by_the_Sea.jpg"),
        Credit(name: "Third Age Yoga with Andy Gilats - Episode 2", author: "见备注", license: "CC BY 3.0", source: "https://archive.org/details/Third_Age_Yoga_with_Andy_Gilats_-_Episode_2"),
        Credit(name: "Chi-Kung.jpg", author: "Mike James from Reston, VA, USA / Wikimedia Commons / CC BY 2.0", license: "CC BY 2.0", source: "https://commons.wikimedia.org/wiki/File:Chi-Kung.jpg"),
    ]

    var body: some View {
        List {
            Section {
                Text("咕咕噜噜的练功图片、视频与音频中，部分素材来自 Wikimedia Commons、archive.org 等开放授权来源，按 Creative Commons 许可使用，署名如下。标注 CC BY-SA 的素材以相同方式共享。经典原文多为公版古籍，塔罗牌面为 1910 年公版牌面，其余牌面为自绘。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Section("素材署名") {
                ForEach(credits) { credit in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(credit.name)
                            .font(DS.FontToken.body)
                            .foregroundStyle(DS.ColorToken.textPrimary)
                        Text("作者：\(credit.author) · \(credit.license)")
                            .font(DS.FontToken.caption)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        if let url = URL(string: credit.source) {
                            Link(credit.source, destination: url)
                                .font(DS.FontToken.caption)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("关于与致谢")
        .navigationBarTitleDisplayMode(.inline)
    }
}
