import SwiftUI
import UIKit

/// 今日页：照 YouVersion Home 骨架——
/// 「今日|朋友」页签 / 问候+连卜 / 每日一卜大图卡 / 引导静心卡 / 人设卡 / 继续计划卡。
/// 数字全部真数据：点赞数只显示后端 likeCount（拉不到只显示心），
/// 计划接 /plans + 本地真实进度，静心音频数接 /media；拉不到就隐藏，不造假。
@MainActor
final class HomeViewModel: ObservableObject {
    @Published var liked = false
    @Published var heartScale: CGFloat = 1
    /// 先本地兜底，后端每日一卜拉到后替换；拉不到不白屏。
    @Published var daily = Calc.dailyLine()
    @Published var remoteDailyID: String?
    /// 每日一卜所在书/章节（后端 /daily 返回）；nil 时「更多」里不显示阅读整篇。
    @Published var dailyBookId: String?
    @Published var dailyChapterId: String?
    @Published var dailyBookTitle: String?
    @Published var dailyChapterTitle: String?
    /// 后端真实点赞数；nil = 没拉到，界面隐藏数字。
    @Published var remoteLikeCount: Int?
    /// 后端计划（/plans）；空 = 没拉到/暂无，界面用本地计划兜底。
    @Published var remotePlans: [APIClient.RemotePlan] = []
    /// 静心音频条数（/media meditation audio）；nil/0 = 不显示徽标。
    @Published var meditationAudioCount: Int?
    let persona = SeedData.personaOfDay()

    func load() async {
        if let verse = try? await APIClient.shared.daily() {
            daily = (line: verse.text, source: verse.source)
            remoteDailyID = verse.id
            remoteLikeCount = verse.likeCount
            liked = verse.liked ?? false
            dailyBookId = verse.bookId
            dailyChapterId = verse.chapterId
            dailyBookTitle = verse.bookTitle
            dailyChapterTitle = verse.chapterTitle
        }
        if let plans = try? await APIClient.shared.plans(), !plans.isEmpty {
            remotePlans = plans
        }
        if let media = try? await APIClient.shared.media(category: "meditation",
                                                          kind: "audio") {
            meditationAudioCount = media.count
        }
    }

    @Published var likeError: String?

    func toggleLike() {
        guard let id = remoteDailyID, APIClient.shared.isLoggedIn else { return }
        let wasLiked = liked
        let oldCount = remoteLikeCount
        liked.toggle()
        if let count = remoteLikeCount {
            remoteLikeCount = max(0, count + (liked ? 1 : -1))
        }
        heartScale = 1.45
        withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) {
            heartScale = 1
        }
        Task { @MainActor in
            do {
                if liked {
                    try await APIClient.shared.likeDaily(id: id)
                } else {
                    try await APIClient.shared.unlikeDaily(id: id)
                }
            } catch {
                liked = wasLiked
                remoteLikeCount = oldCount
                likeError = "点赞没同步上，再试一次。"
            }
        }
    }

    /// 退出账号后清掉与账号相关的本地状态（点赞），回未登录态。
    func resetUserState() {
        liked = false
    }

    /// 「阅读整篇」目标是否齐全（后端给了书/章 id 才显示入口，不造假跳转）。
    var canReadFullChapter: Bool {
        !(dailyBookId ?? "").isEmpty && !(dailyChapterId ?? "").isEmpty
    }

    static func countText(_ n: Int) -> String {
        n >= 10_000
            ? String(format: "%.1f万", Double(n) / 10_000)
            : "\(n)"
    }
}

struct HomeView: View {
    @EnvironmentObject private var store: BubuStore
    @StateObject private var viewModel = HomeViewModel()
    @State private var tab = 0            // 0 今日 / 1 朋友
    @State private var breathing = false  // 每日一卜卡图片呼吸缩放
    @State private var showDailyChapter = false  // 「更多 > 阅读整篇」跳转
    @State private var showLogin = false        // 未登录点赞时引导登录
    @State private var showCopiedToast = false  // 复制成功提示
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let word: String
        switch hour {
        case 5..<11: word = "早上好"
        case 11..<14: word = "中午好"
        case 14..<18: word = "下午好"
        default: word = "晚上好"
        }
        return "\(word)，\(store.nickname)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    topTabs.riseIn(0)
                    greetingRow.riseIn(1)
                    if tab == 0 {
                        dailyHeroCard.riseIn(2)
                        guidedCard.riseIn(3)
                        personaCard.riseIn(4)
                        planCard.riseIn(5)
                    } else {
                        friendsCard.riseIn(2)
                    }
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showDailyChapter) {
                if let bookId = viewModel.dailyBookId,
                   let chapterId = viewModel.dailyChapterId {
                    ChapterView(bookId: bookId,
                                bookTitle: viewModel.dailyBookTitle ?? viewModel.daily.source,
                                chapterId: chapterId,
                                chapterTitle: viewModel.dailyChapterTitle ?? "整篇")
                }
            }
            .sheet(isPresented: $showLogin) {
                LoginView()
                    .environmentObject(store)
            }
            .overlay(alignment: .bottom) {
                if showCopiedToast {
                    Text("已复制")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityLabel("已复制到剪贴板")
                }
            }
            .task {
                store.syncRemote()
                await viewModel.load()
            }
            .onChange(of: store.isLoggedIn) { _, loggedIn in
                if loggedIn {
                    Task { await viewModel.load() }
                } else {
                    viewModel.resetUserState()
                }
            }
            .alert("没同步上", isPresented: Binding(
                get: { viewModel.likeError != nil },
                set: { if !$0 { viewModel.likeError = nil } })) {
                Button("知道了", role: .cancel) { viewModel.likeError = nil }
            } message: {
                Text(viewModel.likeError ?? "")
            }
        }
    }

    /// 每日一卜分享/复制文本。
    private var dailyShareText: String {
        "【卜卜·每日一卜】\(viewModel.daily.line) —— \(viewModel.daily.source)"
    }

    private func copyDaily() {
        UIPasteboard.general.string = dailyShareText
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            showCopiedToast = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            withAnimation(.easeOut(duration: 0.25)) {
                showCopiedToast = false
            }
        }
    }

    // MARK: 顶部页签「今日 | 朋友」

    private var topTabs: some View {
        HStack(spacing: 22) {
            ForEach(Array(["今日", "朋友"].enumerated()), id: \.offset) { index, title in
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { tab = index }
                } label: {
                    VStack(spacing: 5) {
                        Text(title)
                            .font(.system(size: 17, weight: tab == index ? .bold : .regular))
                            .foregroundStyle(tab == index
                                             ? DS.ColorToken.textPrimary
                                             : DS.ColorToken.textSecondary)
                        Capsule()
                            .fill(tab == index ? DS.ColorToken.brandRed : Color.clear)
                            .frame(width: 34, height: 3)
                    }
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(tab == index ? [.isSelected] : [])
            }
            Spacer()
        }
    }

    // MARK: 问候 + 连卜 + 铃铛

    private var greetingRow: some View {
        HStack(alignment: .center) {
            Text(greeting)
                .font(DS.FontToken.greeting)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer()
            Button {
                if !store.checkedInToday {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { store.checkIn() }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(store.checkedInToday
                                         ? DS.ColorToken.brandRed
                                         : DS.ColorToken.textSecondary)
                    Text("\(store.streak)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(store.checkedInToday
                                ? "连卜 \(store.streak) 天，今天已卜"
                                : "连卜 \(store.streak) 天，点一下打卡")

            NavigationLink {
                NotificationSettingsView()
            } label: {
                Image(systemName: "bell")
                    .font(.system(size: 20))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 4)
            .accessibilityLabel("通知提醒设置")

            NavigationLink {
                DiscoverView()
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 20))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 4)
            .accessibilityLabel("发现")
        }
        .padding(.bottom, 2)
    }

    // MARK: 每日一卜卡（高度约为卡宽 0.7，比 build5 的 1.05 矮约 1/3）

    private var dailyHeroCard: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                Image("daily-marble")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.width * 0.7)
                    .scaleEffect(breathing ? 1.06 : 1.0)
                    .clipped()

                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.28), location: 0),
                        .init(color: .clear, location: 0.38),
                        .init(color: .black.opacity(0.48), location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom)

                VStack(alignment: .leading, spacing: 0) {
                    Text("每日一卜")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(viewModel.daily.source)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.top, 2)

                    Spacer()

                    Text(viewModel.daily.line)
                        .font(.system(size: 24, weight: .semibold, design: .serif))
                        .foregroundStyle(.white)
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer()

                    heroActions
                }
                .padding(18)
            }
            .frame(height: geo.size.width * 0.7)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 4)
        }
        .aspectRatio(1 / 0.7, contentMode: .fit)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// 卡片底部：左点赞（真接口），右横三点「更多」菜单（阅读整篇/分享/复制）。
    private var heroActions: some View {
        HStack(spacing: 0) {
            // 点赞数只显示后端真数；没拉到就只显示「点赞」，不显示假基数。
            // 未登录点赞先引导登录，不本地假装点上。
            Button {
                if store.isLoggedIn {
                    viewModel.toggleLike()
                } else {
                    showLogin = true
                }
            } label: {
                heroActionLabel(
                    icon: viewModel.liked ? "heart.fill" : "heart",
                    text: viewModel.remoteLikeCount.map {
                        HomeViewModel.countText($0)
                    } ?? "点赞",
                    tint: viewModel.liked ? DS.ColorToken.brandRed : .white,
                    scale: viewModel.heartScale)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(viewModel.liked ? "已点赞" : "点赞每日一卜")

            Spacer()

            Menu {
                if viewModel.canReadFullChapter {
                    Button {
                        showDailyChapter = true
                    } label: {
                        Label("阅读整篇", systemImage: "book")
                    }
                }
                ShareLink(item: dailyShareText) {
                    Label("分享", systemImage: "square.and.arrow.up")
                }
                Button {
                    copyDaily()
                } label: {
                    Label("复制", systemImage: "doc.on.doc")
                }
            } label: {
                heroActionLabel(icon: "ellipsis", text: "更多", tint: .white, scale: 1)
            }
            .accessibilityLabel("更多：阅读整篇、分享、复制")
        }
    }

    private func heroActionLabel(icon: String, text: String, tint: Color, scale: CGFloat) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 19))
                .foregroundStyle(tint)
                .scaleEffect(scale)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    // MARK: 引导静心卡（左文右图）

    private var guidedCard: some View {
        let course = SeedData.courses.first { $0.id == "meditation" } ?? SeedData.courses[0]
        return NavigationLink {
            CourseDetailView(course: course)
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    // 真条数才显示徽标；拉不到/为 0 就不显示，不再写死假数字。
                    if let count = viewModel.meditationAudioCount, count > 0 {
                        HStack(spacing: 5) {
                            Image(systemName: "waveform")
                                .font(.system(size: 11))
                            Text("\(count) 条音频")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.05), in: Capsule())
                    }

                    Text("引导静心")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text("培养一种安顿自己的节奏")
                        .font(DS.FontToken.title)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill").font(.system(size: 10))
                        Text("\(course.name) · \(course.minutes) 分钟").font(DS.FontToken.sub)
                    }
                    .foregroundStyle(DS.ColorToken.textSecondary)
                }
                Spacer(minLength: 0)
                Image("qigong")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 86, height: 86)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .dsCard()
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("引导静心，培养一种安顿自己的节奏，\(course.name)\(course.minutes)分钟")
    }

    // MARK: 今日人设卡

    private var personaCard: some View {
        ShareLink(item: "【卜卜】我今天是\(viewModel.persona.title)：\(viewModel.persona.line)") {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("今日人设")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(viewModel.persona.title)
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text(viewModel.persona.line)
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.primary.opacity(0.05), in: Circle())
            }
            .dsCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("分享今日人设卡，\(viewModel.persona.title)")
    }

    // MARK: 继续计划卡（/plans 第一个 + 真进度；拉不到本地计划兜底，进度同样是真的）

    private var planCard: some View {
        Group {
            if let remote = viewModel.remotePlans.first(where: {
                let done = store.planDone($0.id).count
                return done > 0 && done < $0.days
            }) ?? viewModel.remotePlans.first(where: {
                store.planDone($0.id).count < $0.days
            }) ?? viewModel.remotePlans.first {
                let done = store.planDone(remote.id)
                planCardBody(
                    header: done.isEmpty ? "开始计划" : "继续计划",
                    title: remote.title,
                    subtitle: planSubtitle(days: remote.days, done: done,
                                           nextLesson: nextLessonTitle(remote, done: done),
                                           fallback: remote.subtitle),
                    fraction: remote.days > 0
                        ? Double(done.count) / Double(remote.days) : 0,
                    plan: Plan(remote: remote))
            } else if let local = PlanData.plans.first(where: {
                let done = store.planDone($0.id).count
                return done > 0 && done < $0.days
            }) ?? PlanData.plans.first {
                let done = store.planDone(local.id)
                planCardBody(
                    header: done.isEmpty ? "开始计划" : "继续计划",
                    title: local.title,
                    subtitle: planSubtitle(days: local.days, done: done,
                                           nextLesson: nil, fallback: local.subtitle),
                    fraction: local.days > 0
                        ? Double(done.count) / Double(local.days) : 0,
                    plan: local)
            }
        }
    }

    private func planSubtitle(days: Int, done: Set<Int>,
                              nextLesson: String?, fallback: String?) -> String {
        if done.isEmpty {
            if let fallback, !fallback.isEmpty {
                return "共 \(days) 天 · \(fallback)"
            }
            return "共 \(days) 天，从第 1 天开始"
        }
        if done.count >= days {
            return "已完成 \(done.count) / \(days) 天，圆满了"
        }
        if let nextLesson, !nextLesson.isEmpty {
            return "已完成 \(done.count) / \(days) 天 · 下一课：\(nextLesson)"
        }
        return "已完成 \(done.count) / \(days) 天"
    }

    private func nextLessonTitle(_ plan: APIClient.RemotePlan, done: Set<Int>) -> String? {
        guard plan.days > 0 else { return nil }
        let nextDay = (1...plan.days).first { !done.contains($0) }
        guard let nextDay else { return nil }
        return plan.lessons.first { $0.day == nextDay }?.title
    }

    private func planCardBody(header: String, title: String, subtitle: String,
                              fraction: Double, plan: Plan) -> some View {
        NavigationLink {
            PlanDetailView(plan: plan)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(header)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                Text(title)
                    .font(DS.FontToken.title)
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text(subtitle)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                ProgressBar(fraction: fraction)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsCard()
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(header)，\(title)，\(subtitle)")
    }

    // MARK: 朋友页签（真实空状态，不编造动态）

    private var friendsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "朋友动态")
            EmptyStateView(icon: "person.2",
                           title: "还没有朋友动态",
                           message: "朋友动态还没上线，先邀请朋友一起来卜。")
            ShareLink(item: "来卜卜一起每日一卜。") {
                Text("邀请朋友")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color.primary, in: Capsule())
                    .foregroundStyle(DS.ColorToken.onAccent)
            }
            .accessibilityLabel("邀请朋友一起卜")
        }
        .dsCard()
    }
}
