import SwiftUI
import AuthenticationServices

/// 我的页：头像昵称 / 连卜·好运值·收藏统计 / 收藏列表 / 占卜记录 / 生日档案 / 设置。
/// 统计登录后以后端 /me 为准合并本地（store.syncRemote）；收藏用
/// store.favorites + favoriteMeta 真显示；占卜记录接 /readings。
struct ProfileView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var showLogin = false
    @State private var readings: [APIClient.ReadingRecord] = []
    @State private var readingsLoaded = false
    @State private var readingsFailed = false

    /// 一条收藏的展示信息：优先 favoriteMeta（"书名|章名|bookId"），
    /// 其次本地种子书目兜底；都没有就只显示 id，不编造书名章名。
    struct FavoriteEntry: Identifiable {
        let id: String          // chapterId
        let bookTitle: String
        let chapterTitle: String
        let bookId: String?
        let seedBook: Book?
        let seedChapter: Chapter?
    }

    private func seedPair(for chapterId: String) -> (Book, Chapter)? {
        for book in SeedData.books {
            if let chapter = book.chapters.first(where: { $0.id == chapterId }) {
                return (book, chapter)
            }
        }
        return nil
    }

    private var favoriteEntries: [FavoriteEntry] {
        store.favorites.sorted().map { chapterId in
            let seedPair = seedPair(for: chapterId)
            if let meta = store.favoriteMeta[chapterId] {
                let parts = meta.split(separator: "|", omittingEmptySubsequences: false)
                    .map(String.init)
                if parts.count >= 3 {
                    return FavoriteEntry(id: chapterId,
                                         bookTitle: parts[0],
                                         chapterTitle: parts[1],
                                         bookId: parts[2],
                                         seedBook: seedPair?.0,
                                         seedChapter: seedPair?.1)
                }
            }
            if let seedPair {
                return FavoriteEntry(id: chapterId,
                                     bookTitle: seedPair.0.title,
                                     chapterTitle: seedPair.1.title,
                                     bookId: seedPair.0.id,
                                     seedBook: seedPair.0,
                                     seedChapter: seedPair.1)
            }
            return FavoriteEntry(id: chapterId, bookTitle: "收藏章节",
                                 chapterTitle: chapterId, bookId: nil,
                                 seedBook: nil, seedChapter: nil)
        }
    }

    // 统计：登录时以后端为准合并本地；未登录只用本地真数据。
    private var displayLuck: Int {
        guard store.isLoggedIn, let remote = store.remoteStats else { return store.luck }
        return max(store.luck, remote.luck)
    }

    private var displayFavoritesCount: Int {
        guard store.isLoggedIn, let remote = store.remoteStats else {
            return store.favorites.count
        }
        return max(store.favorites.count, remote.favorites)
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text("我的")
                        .font(DS.FontToken.pageTitle)
                        .riseIn(0)

                    headerCard.riseIn(1)
                    statsCard.riseIn(2)
                    favoritesCard.riseIn(3)
                    readingsCard.riseIn(4)
                    settingsCard.riseIn(5)

                    Text("卜卜仅供娱乐与自我探索，不构成医疗、法律或投资建议。")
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
            .sheet(isPresented: $showLogin) {
                LoginView()
                    .environmentObject(store)
            }
            .task {
                store.syncRemote()
                await loadReadings()
            }
            .onChange(of: store.isLoggedIn) { _, loggedIn in
                if loggedIn {
                    store.syncRemote()
                    Task { await loadReadings() }
                } else {
                    readings = []
                    readingsLoaded = false
                }
            }
        }
    }

    private var headerCard: some View {
        HStack(spacing: 16) {
            Text("卜")
                .font(.system(size: 26, weight: .bold, design: .serif))
                .frame(width: 64, height: 64)
                .background(Color.primary, in: Circle())
                .foregroundStyle(DS.ColorToken.onAccent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(store.nickname == "卜友" ? "Lang" : store.nickname)
                    .font(.system(size: 20, weight: .bold))
                Text(store.checkedInToday ? "今天已卜，明天见" : "今天还没卜")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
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

    private var statsCard: some View {
        // 连卜：syncRemote 已把后端打卡日期合并进本地，streak 即合并结果。
        HStack(spacing: 0) {
            stat(value: "\(store.streak)", label: "连卜天数", icon: "bolt.fill")
            statDivider
            stat(value: "\(displayLuck)", label: "好运值", icon: "fish")
            statDivider
            stat(value: "\(displayFavoritesCount)", label: "收藏", icon: "bookmark.fill")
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

    /// 未登录引导行：收藏/记录区共用。
    private func loginPrompt(_ message: String) -> some View {
        HStack(spacing: 12) {
            Text(message)
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                showLogin = true
            } label: {
                Text("登录")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(DS.ColorToken.brandRed, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("登录")
        }
        .padding(.vertical, 10)
    }

    private var favoritesCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "收藏")
                .padding(.bottom, 2)
            if !store.isLoggedIn {
                loginPrompt("登录后收藏跟着账号走，换手机也不丢。")
                if !favoriteEntries.isEmpty {
                    Divider().overlay(DS.ColorToken.separator)
                }
            }
            if favoriteEntries.isEmpty {
                EmptyStateView(icon: "bookmark",
                               title: "还没收藏",
                               message: "读经典时点收藏，会收在这里。")
            } else {
                ForEach(Array(favoriteEntries.enumerated()), id: \.element.id) { index, entry in
                    NavigationLink {
                        favoriteDestination(entry)
                    } label: {
                        HStack(spacing: 14) {
                            BookCoverView(title: entry.bookTitle,
                                          coverID: entry.bookId ?? entry.id,
                                          width: 36, height: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(entry.bookTitle) · \(entry.chapterTitle)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(DS.ColorToken.textPrimary)
                                    .lineLimit(1)
                                if let original = entry.seedChapter?.original,
                                   !original.isEmpty {
                                    Text(original)
                                        .font(DS.FontToken.caption)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                        .lineLimit(1)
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
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("收藏：\(entry.bookTitle)，\(entry.chapterTitle)")
                    if index < favoriteEntries.count - 1 {
                        Divider()
                            .overlay(DS.ColorToken.separator)
                            .padding(.leading, 50)
                    }
                }
            }
        }
        .dsCard()
    }

    /// 收藏点进阅读页：有种子原文直接读；只有 meta 时按 bookId/chapterId
    /// 直达 ChapterView（阅读页按 id 拉后端原文）；
    /// 两样都没有时给简单详情，不编造内容。
    @ViewBuilder
    private func favoriteDestination(_ entry: FavoriteEntry) -> some View {
        if let seedBook = entry.seedBook, let seedChapter = entry.seedChapter {
            ChapterView(book: seedBook, chapter: seedChapter)
        } else if let bookId = entry.bookId, !bookId.isEmpty {
            // 按 id 直达远程章节，阅读页自己拉后端原文。
            ChapterView(bookId: bookId, bookTitle: entry.bookTitle,
                        chapterId: entry.id, chapterTitle: entry.chapterTitle)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.bookTitle)
                            .font(DS.FontToken.title)
                        Text(entry.chapterTitle)
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Text("这条收藏暂时读不到原文，联网后再试。")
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
            .navigationTitle("收藏")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: 占卜记录（/readings）

    private var readingsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "占卜记录")
                .padding(.bottom, 2)
            if !store.isLoggedIn {
                loginPrompt("登录后占卜记录跟着账号走。")
            } else if !readingsLoaded {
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
                                    Text(interpretation)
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
                    .buttonStyle(PressableStyle())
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

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "设置")
                .padding(.bottom, 2)

            NavigationLink {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                        Text("中国流派默认农历，紫微按农历、八字按节气。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        BirthInputView(profile: $store.profile)
                    }
                    .padding(.horizontal, DS.Spacing.page)
                    .padding(.top, 8)
                }
                .background(DS.ColorToken.background)
                .navigationTitle("生日档案")
                .navigationBarTitleDisplayMode(.inline)
            } label: {
                settingRow(icon: "calendar", title: "生日档案",
                           value: "\(store.profile.useLunar ? "农历" : "阳历") \(store.profile.year)-\(store.profile.month)-\(store.profile.day)")
            }
            .buttonStyle(PressableStyle())

            rowDivider

            HStack(spacing: 14) {
                settingIcon("person")
                Text("昵称").font(DS.FontToken.body)
                Spacer()
                TextField("昵称", text: $store.nickname)
                    .font(DS.FontToken.body)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 120)
                    .accessibilityLabel("昵称")
            }
            .padding(.vertical, 11)

            rowDivider

            settingRow(icon: "bell", title: "每日提醒", value: "早上 8:00")
            rowDivider
            Button {
                if store.isLoggedIn {
                    store.logout()
                } else {
                    showLogin = true
                }
            } label: {
                settingRow(icon: "person.crop.circle", title: "账号",
                           value: store.isLoggedIn ? "已登录 · 点此退出" : "登录")
            }
            .buttonStyle(PressableStyle())
            rowDivider
            settingRow(icon: "info.circle", title: "版本", value: "1.0.0 (5)")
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

    private func settingRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 14) {
            settingIcon(icon)
            Text(title)
                .font(DS.FontToken.body)
                .foregroundStyle(DS.ColorToken.textPrimary)
            Spacer(minLength: 0)
            Text(value)
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(value)")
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
                        Text(interpretation)
                            .font(DS.FontToken.body)
                            .lineSpacing(6)
                            .fixedSize(horizontal: false, vertical: true)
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
/// 注意：Sign in with Apple 需要 App ID 开启该 capability + entitlements，
/// 后端 /auth/apple 验签待补；前端流程已接通。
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
                        Text("登录卜卜")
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
                store.syncCheckIn()
                store.syncRemote()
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
                    try await APIClient.shared.loginWithApple(identityToken: token)
                    store.refreshLoginState()
                    store.syncCheckIn()
                    store.syncRemote()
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
