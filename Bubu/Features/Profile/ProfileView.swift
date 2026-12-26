import SwiftUI
import AuthenticationServices

/// 我的页：头像昵称 / 连卜·好运值·收藏统计 / 收藏列表 / 生日档案 / 设置。
struct ProfileView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var showLogin = false

    private var favoriteChapters: [(Book, Chapter)] {
        SeedData.books.flatMap { book in
            book.chapters.filter { store.favorites.contains($0.id) }.map { (book, $0) }
        }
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
                    settingsCard.riseIn(4)

                    Text("卜卜仅供娱乐与自我探索，不构成医疗、法律或投资建议。")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .padding(.top, 4)
                        .riseIn(5)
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
        HStack(spacing: 0) {
            stat(value: "\(store.streak)", label: "连卜天数", icon: "bolt.fill")
            statDivider
            stat(value: "\(store.luck)", label: "好运值", icon: "fish")
            statDivider
            stat(value: "\(store.favorites.count)", label: "收藏", icon: "bookmark.fill")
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

    private var favoritesCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "收藏")
                .padding(.bottom, 2)
            if favoriteChapters.isEmpty {
                EmptyStateView(icon: "bookmark",
                               title: "还没收藏",
                               message: "读经典时点收藏，会收在这里。")
            } else {
                ForEach(Array(favoriteChapters.enumerated()), id: \.offset) { index, pair in
                    let book = pair.0
                    let chapter = pair.1
                    NavigationLink {
                        ChapterView(book: book, chapter: chapter)
                    } label: {
                        HStack(spacing: 14) {
                            BookCoverView(book: book, width: 36, height: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(book.title) · \(chapter.title)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(DS.ColorToken.textPrimary)
                                Text(chapter.original)
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(DS.ColorToken.textSecondary)
                                    .lineLimit(1)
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
                    if index < favoriteChapters.count - 1 {
                        Divider()
                            .overlay(DS.ColorToken.separator)
                            .padding(.leading, 50)
                    }
                }
            }
        }
        .dsCard()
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
            settingRow(icon: "info.circle", title: "版本", value: "1.0.0 (4)")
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
