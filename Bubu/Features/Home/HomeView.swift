import SwiftUI
import UIKit

/// 今日页：照 YouVersion Home 骨架——
/// 「今日|朋友」页签 / 问候+连卜（未登录是登录按钮）/ 每日一卜大图卡 /
/// 引导静心卡 / 人设卡 / 继续计划卡。
/// build 8：未登录不显示连卜闪电、问候不带昵称；铃铛进通知中心
/// （未登录弹登录），放大镜进真搜索页（/search）；朋友页签是真好友
/// （邀请码加好友）；每日一卜只有一个爱心，点赞即喜欢。
/// 数字全部真数据，拉不到就隐藏，不造假。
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

    /// 点赞即喜欢：成功后 onChange 回调把状态落进 Store.likedDaily，
    /// 「我喜欢的」立刻能看到；失败回滚心形与计数。
    func toggleLike(onChange: ((Bool) -> Void)? = nil) {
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
        let nowLiked = liked
        Task { @MainActor in
            do {
                if nowLiked {
                    try await APIClient.shared.likeDaily(id: id)
                } else {
                    try await APIClient.shared.unlikeDaily(id: id)
                }
                onChange?(nowLiked)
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
    @State private var showCopiedToast = false  // 复制成功提示
    // 导航统一走 path + 单个 navigationDestination(for:)。
    // build 10/11 在同一视图上挂 4 个 navigationDestination(isPresented:)
    // 在 iOS 26 上互相冲突，三个入口点了不跳；path 是官方推荐写法。
    @State private var path = NavigationPath()
    enum Route: Hashable { case dailyChapter }
    // build 13（按用户截图）：连卜=底部半屏弹窗；通知/搜索=完整页面
    // （fullScreenCover 全屏呈现，视觉是页面带返回）。
    // build 14：build 13 实测三入口仍点不动。怀疑 ScrollView 上同时挂
    // .sheet(showLogin)+.sheet(showStreak)+.fullScreenCover(activePage)
    // 多个 presentation 修饰符互相冲突（SwiftUI 已知问题）。
    // 改为单一 .sheet(item:) 枚举统一管登录/连卜，挂在 NavigationStack 上；
    // 单一 .fullScreenCover(item:) 管通知/搜索，挂在 ScrollView 上；
    // alert 挂到内层 VStack。同一视图只留一个 presentation。
    @State private var activeSheet: HomeSheet?
    enum HomeSheet: String, Identifiable { case login, streak; var id: String { rawValue } }
    @State private var activePage: HomePage?
    enum HomePage: String, Identifiable { case notifications, search; var id: String { rawValue } }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 问候：未登录（或还没设昵称）只说「下午好」，登录后带真昵称。
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let word: String
        switch hour {
        case 5..<11: word = "早上好"
        case 11..<14: word = "中午好"
        case 14..<18: word = "下午好"
        default: word = "晚上好"
        }
        if store.isLoggedIn, !store.nickname.isEmpty {
            return "\(word)，\(store.nickname)"
        }
        return word
    }

    var body: some View {
        NavigationStack(path: $path) {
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
                        FriendsView(showLogin: Binding(
                            get: { activeSheet == .login },
                            set: { if $0 { activeSheet = .login } })).riseIn(2)
                    }
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 36)
                // alert 是 presentation，单独挂内层 VStack，
                // 不与 ScrollView 的 fullScreenCover、NavigationStack 的 sheet 同层。
                .alert("没同步上", isPresented: Binding(
                    get: { viewModel.likeError != nil },
                    set: { if !$0 { viewModel.likeError = nil } })) {
                    Button("知道了", role: .cancel) { viewModel.likeError = nil }
                } message: {
                    Text(viewModel.likeError ?? "")
                }
            }
            .background(DS.ColorToken.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .dailyChapter:
                    if let bookId = viewModel.dailyBookId,
                       let chapterId = viewModel.dailyChapterId {
                        ChapterView(bookId: bookId,
                                    bookTitle: viewModel.dailyBookTitle ?? viewModel.daily.source,
                                    chapterId: chapterId,
                                    chapterTitle: viewModel.dailyChapterTitle ?? "整篇")
                    }
                }
            }
            // ScrollView 层只挂这一个 presentation：通知/搜索全屏页面。
            .fullScreenCover(item: $activePage) { page in
                NavigationStack {
                    Group {
                        switch page {
                        case .notifications: NotificationCenterView()
                        case .search: SearchView()
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                activePage = nil
                            } label: {
                                HStack(spacing: 2) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 15, weight: .semibold))
                                    Text("今日").font(.system(size: 16))
                                }
                            }
                            .accessibilityLabel("返回今日")
                        }
                    }
                }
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
        }
        // NavigationStack 层只挂这一个 presentation：登录/连卜统一 sheet(item:)。
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .login:
                LoginView()
                    .environmentObject(store)
            case .streak:
                StreakDetailView()
                    .environmentObject(store)
                    .presentationDetents([.fraction(0.78), .large])
                    .presentationDragIndicator(.visible)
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

    // MARK: 问候 + 连卜/登录 + 铃铛 + 搜索

    private var greetingRow: some View {
        HStack(alignment: .center) {
            Text(greeting)
                .font(DS.FontToken.greeting)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer()
            if store.isLoggedIn {
                Button {
                    if !store.checkedInToday {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { store.checkIn() }
                    }
                    activeSheet = .streak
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
            } else {
                // 未登录右上不显示连卜闪电，显示登录按钮。
                Button {
                    activeSheet = .login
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

            // 铃铛：登录进通知中心，未登录弹登录。
            if store.isLoggedIn {
                Button { activePage = .notifications } label: {
                    bellIcon
                }
                .buttonStyle(PressableStyle())
                .padding(.leading, 4)
                .accessibilityLabel("通知中心")
            } else {
                Button {
                    activeSheet = .login
                } label: {
                    bellIcon
                }
                .buttonStyle(PressableStyle())
                .padding(.leading, 4)
                .accessibilityLabel("通知中心，登录后查看")
            }

            Button { activePage = .search } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 20))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 4)
            .accessibilityLabel("搜索")
        }
        .padding(.bottom, 2)
    }

    private var bellIcon: some View {
        Image(systemName: "bell")
            .font(.system(size: 20))
            .foregroundStyle(DS.ColorToken.textPrimary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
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

    /// 卡片底部：只有一个爱心点赞（点赞即喜欢，进「我喜欢的」），
    /// 没有其它入口；右横三点「更多」菜单（阅读整篇/分享/复制）。
    private var heroActions: some View {
        HStack(spacing: 0) {
            // 点赞数只显示后端真数；没拉到就只显示「点赞」，不显示假基数。
            // 未登录点赞先引导登录，不本地假装点上。
            Button {
                if store.isLoggedIn {
                    viewModel.toggleLike { liked in
                        if let id = viewModel.remoteDailyID {
                            store.applyDailyLike(id: id,
                                                 text: viewModel.daily.line,
                                                 source: viewModel.daily.source,
                                                 liked: liked)
                        }
                    }
                } else {
                    activeSheet = .login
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
            .accessibilityLabel(viewModel.liked ? "已喜欢，点此取消" : "喜欢每日一卜")

            Spacer()

            Menu {
                if viewModel.canReadFullChapter {
                    Button {
                        path.append(Route.dailyChapter)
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
        .buttonStyle(.plain)
        .accessibilityLabel("\(header)，\(title)，\(subtitle)")
    }
}

// MARK: - 通知中心（铃铛，GET /notifications）

/// 真通知列表：好友请求、合盘结果等后端通知。空状态诚实说没有，
/// 不编造动态；提醒开关在 NotificationSettingsView（设置里）。
struct NotificationCenterView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var items: [APIClient.NotificationItem] = []
    @State private var loaded = false
    @State private var failed = false
    @State private var showLogin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                if !store.isLoggedIn {
                    loginGuideCard.riseIn(0)
                } else if !loaded {
                    LoadingView(message: "通知加载中…").riseIn(0)
                } else if failed {
                    EmptyStateView(icon: "wifi.slash",
                                   title: "通知没拉到",
                                   message: "网络不通或服务器开小差，稍后再试。",
                                   actionTitle: "重试") {
                        loaded = false
                        Task { await load() }
                    }
                    .dsCard()
                    .riseIn(0)
                } else if items.isEmpty {
                    EmptyStateView(icon: "bell",
                                   title: "还没有通知",
                                   message: "好友请求、合盘结果到了会出现在这里。")
                        .dsCard()
                        .riseIn(0)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            notificationRow(item)
                            if index < items.count - 1 {
                                Divider()
                                    .overlay(DS.ColorToken.separator)
                                    .padding(.leading, 52)
                            }
                        }
                    }
                    .dsCard()
                    .riseIn(0)
                }

                NavigationLink {
                    NotificationSettingsView()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "bell.badge")
                            .font(.system(size: 16))
                            .frame(width: 38, height: 38)
                            .background(Color.primary.opacity(0.05), in: Circle())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("通知提醒设置")
                                .font(DS.FontToken.body)
                                .foregroundStyle(DS.ColorToken.textPrimary)
                            Text("每日一卜、计划、连卜断签提醒")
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
                .riseIn(1)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("通知")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) {
            LoginView().environmentObject(store)
        }
        .task { await load() }
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            if loggedIn {
                loaded = false
                Task { await load() }
            } else {
                items = []
                loaded = false
                failed = false
            }
        }
    }

    private var loginGuideCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            EmptyStateView(icon: "bell",
                           title: "登录后看通知",
                           message: "好友请求、合盘结果都跟着账号走。")
            Button {
                showLogin = true
            } label: {
                Text("登录")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(DS.ColorToken.brandRed, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("登录")
        }
        .dsCard()
    }

    private func notificationRow(_ item: APIClient.NotificationItem) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon(for: item.kind))
                .font(.system(size: 16))
                .frame(width: 38, height: 38)
                .background(Color.primary.opacity(0.05), in: Circle())
                .foregroundStyle(DS.ColorToken.textPrimary)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title.isEmpty ? "通知" : item.title)
                        .font(.system(size: 15, weight: item.read ? .regular : .semibold))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    if !item.read {
                        Circle()
                            .fill(DS.ColorToken.brandRed)
                            .frame(width: 7, height: 7)
                            .accessibilityLabel("未读")
                    }
                    Spacer(minLength: 0)
                    if let date = item.createdAt {
                        Text(Self.dateText(date))
                            .font(DS.FontToken.caption)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                }
                if !item.body.isEmpty {
                    Text(item.body)
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func icon(for kind: String) -> String {
        switch kind {
        case "friend_request", "friend_accepted", "friend": return "person.2"
        case "compat", "compatibility", "hepan": return "heart"
        case "daily": return "sun.max"
        case "plan": return "calendar"
        case "streak", "checkin": return "bolt"
        default: return "bell"
        }
    }

    private static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = Calendar.current.isDateInToday(date)
            ? "HH:mm" : "M月d日"
        return formatter.string(from: date)
    }

    private func load() async {
        guard store.isLoggedIn else { return }
        do {
            items = try await APIClient.shared.notifications()
            failed = false
        } catch {
            failed = items.isEmpty
        }
        loaded = true
    }
}

// MARK: - 搜索（放大镜，GET /search?q=）

/// 真搜索页：搜书 / 计划 / 流派，点结果进对应详情
/// （书进阅读的书详情、计划进计划详情、流派进占卜详情，
/// 都在今日页的 NavigationStack 里 push，返回键回搜索）。
/// 空输入时给发现页入口，发现不丢。
struct SearchView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var query = ""
    @State private var results: APIClient.SearchResults?
    @State private var searching = false
    @State private var failed = false
    @State private var searchTask: Task<Void, Never>?

    private var keyword: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                SearchField(text: $query, prompt: "搜书、计划、流派")
                    .riseIn(0)

                if keyword.isEmpty {
                    discoverEntry.riseIn(1)
                    Text("试试搜「道德经」「八段锦」「塔罗」。")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .riseIn(2)
                } else if searching, results == nil {
                    LoadingView(message: "搜索中…").riseIn(1)
                } else if failed {
                    EmptyStateView(icon: "wifi.slash",
                                   title: "搜索没成功",
                                   message: "网络不通或服务器开小差，稍后再试。",
                                   actionTitle: "重试") {
                        runSearch(keyword)
                    }
                    .dsCard()
                    .riseIn(1)
                } else if let results {
                    if results.isEmpty {
                        EmptyStateView(icon: "magnifyingglass",
                                       title: "没搜到「\(keyword)」",
                                       message: "换个词试试，书名、计划名、流派名都能搜。")
                            .dsCard()
                            .riseIn(1)
                    } else {
                        if !results.books.isEmpty {
                            booksSection(results.books).riseIn(1)
                        }
                        if !results.plans.isEmpty {
                            plansSection(results.plans).riseIn(2)
                        }
                        if !results.schools.isEmpty {
                            schoolsSection(results.schools).riseIn(3)
                        }
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: query) { _, _ in
            searchTask?.cancel()
            let text = keyword
            guard !text.isEmpty else {
                results = nil
                failed = false
                searching = false
                return
            }
            searchTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                runSearch(text)
            }
        }
    }

    private func runSearch(_ text: String) {
        searching = true
        failed = false
        Task { @MainActor in
            defer { searching = false }
            do {
                let found = try await APIClient.shared.search(text)
                // 输入已变就丢弃旧结果，不闪错位列表。
                if keyword == text { results = found }
            } catch {
                if keyword == text { failed = true }
            }
        }
    }

    private var discoverEntry: some View {
        NavigationLink {
            DiscoverView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "safari")
                    .font(.system(size: 16))
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .foregroundStyle(DS.ColorToken.textPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("发现")
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text("按状态找、热门计划、今日擂台")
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
        .accessibilityLabel("发现")
    }

    private func booksSection(_ books: [APIClient.SearchBook]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "书").padding(.bottom, 2)
            ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                NavigationLink {
                    BookDetailView(book: book.remoteBook)
                } label: {
                    HStack(spacing: 14) {
                        BookCoverView(title: book.title, coverID: book.id,
                                      width: 36, height: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(book.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.ColorToken.textPrimary)
                                .lineLimit(1)
                            if let author = book.author, !author.isEmpty {
                                Text(author)
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(DS.ColorToken.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        chevron
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("书：\(book.title)")
                if index < books.count - 1 { rowDivider }
            }
        }
        .dsCard()
    }

    private func plansSection(_ plans: [APIClient.SearchPlan]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "计划").padding(.bottom, 2)
            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                NavigationLink {
                    PlanDetailView(plan: Plan(remote: plan.remotePlan))
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "calendar")
                            .font(.system(size: 16))
                            .frame(width: 38, height: 38)
                            .background(Color.primary.opacity(0.05), in: Circle())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.ColorToken.textPrimary)
                                .lineLimit(1)
                            if !planDetail(plan).isEmpty {
                                Text(planDetail(plan))
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(DS.ColorToken.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        chevron
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("计划：\(plan.title)")
                if index < plans.count - 1 { rowDivider }
            }
        }
        .dsCard()
    }

    private func planDetail(_ plan: APIClient.SearchPlan) -> String {
        [plan.days.map { "\($0) 天" }, plan.subtitle]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func schoolsSection(_ schools: [APIClient.SearchSchool]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "流派").padding(.bottom, 2)
            ForEach(Array(schools.enumerated()), id: \.element.id) { index, item in
                NavigationLink {
                    SchoolDetailView(school: item.school)
                } label: {
                    HStack(spacing: 14) {
                        Text(String(item.school.name.prefix(1)))
                            .font(.system(size: 15, weight: .semibold, design: .serif))
                            .frame(width: 38, height: 38)
                            .background(Color.primary.opacity(0.05), in: Circle())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.school.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.ColorToken.textPrimary)
                                .lineLimit(1)
                            if !item.school.tagline.isEmpty {
                                Text(item.school.tagline)
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(DS.ColorToken.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        chevron
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("流派：\(item.school.name)")
                if index < schools.count - 1 { rowDivider }
            }
        }
        .dsCard()
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
    }

    private var rowDivider: some View {
        Divider()
            .overlay(DS.ColorToken.separator)
            .padding(.leading, 52)
    }
}

// MARK: - 朋友页签（GET/POST/DELETE /friends）

/// 真好友：未登录登录引导；登录后好友列表 + 我的邀请码（复制/分享）
/// + 输入邀请码加好友 + 待处理请求接受/拒绝 + 合盘记录入口。
/// 没有好友时显示邀请卡，不编造动态。
struct FriendsView: View {
    @EnvironmentObject private var store: BubuStore
    @Binding var showLogin: Bool
    @State private var friends: [APIClient.Friend] = []
    @State private var loaded = false
    @State private var failed = false
    @State private var inviteInput = ""
    @State private var message: String?
    @State private var busy = false
    @State private var copiedCode = false
    /// 举报 / 拉黑目标（长按行或行尾「···」菜单，build 9）。
    @State private var reportTarget: APIClient.Friend?
    @State private var blockTarget: APIClient.Friend?

    private var accepted: [APIClient.Friend] { friends.filter(\.isAccepted) }
    private var incoming: [APIClient.Friend] {
        friends.filter { $0.isPending && $0.isIncoming }
    }
    private var outgoing: [APIClient.Friend] {
        friends.filter { $0.isPending && !$0.isIncoming }
    }
    private var friendRows: [APIClient.Friend] { accepted + outgoing }

    var body: some View {
        Group {
            if !store.isLoggedIn {
                loginGuide
            } else {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    if !incoming.isEmpty {
                        incomingCard
                    }
                    if accepted.isEmpty && outgoing.isEmpty && incoming.isEmpty {
                        inviteEmptyCard
                    } else if !accepted.isEmpty || !outgoing.isEmpty {
                        friendsCard
                    }
                    inviteCodeCard
                    addFriendCard
                    compatEntry
                    blockedEntry
                    if failed {
                        Text("好友列表没拉到，网络恢复后下拉重试。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(.red)
                    }
                    if let message {
                        Text(message)
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                            .accessibilityLabel("提示：\(message)")
                    }
                }
            }
        }
        .task { await load() }
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            if loggedIn {
                loaded = false
                Task { await load() }
            } else {
                friends = []
                loaded = false
                failed = false
                message = nil
            }
        }
        .sheet(item: $reportTarget) { friend in
            ReportUserView(friend: friend) {
                message = "已举报\(displayName(friend))，我们会处理。"
            }
        }
        .confirmationDialog(
            "拉黑\(blockTarget.map { displayName($0) } ?? "")？",
            isPresented: Binding(
                get: { blockTarget != nil },
                set: { if !$0 { blockTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("拉黑", role: .destructive) {
                if let blockTarget { block(blockTarget) }
                blockTarget = nil
            }
            Button("取消", role: .cancel) { blockTarget = nil }
        } message: {
            Text("拉黑后对方会从你的好友列表里移除。之后可以在「已拉黑」里解除。")
        }
    }

    private var loginGuide: some View {
        VStack(alignment: .leading, spacing: 12) {
            EmptyStateView(icon: "person.2",
                           title: "登录后加好友",
                           message: "好友、邀请码、合盘记录都跟着账号走。")
            Button {
                showLogin = true
            } label: {
                Text("登录")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(DS.ColorToken.brandRed, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("登录")
        }
        .dsCard()
    }

    private var inviteEmptyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            EmptyStateView(icon: "person.2",
                           title: "还没有好友",
                           message: "把邀请码发给朋友，或者输入朋友的邀请码加好友。")
            if !loaded {
                LoadingView(message: "好友加载中…")
            }
        }
        .dsCard()
    }

    private var incomingCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "好友请求").padding(.bottom, 2)
            ForEach(Array(incoming.enumerated()), id: \.element.id) { index, friend in
                HStack(spacing: 14) {
                    AvatarView(avatarUrl: friend.avatarUrl ?? "",
                               nickname: friend.nickname ?? "", size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName(friend))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .lineLimit(1)
                        Text("想加你为好友")
                            .font(DS.FontToken.caption)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        respond(friend, accept: true)
                    } label: {
                        Text("接受")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .background(DS.ColorToken.brandRed, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(busy)
                    .accessibilityLabel("接受\(displayName(friend))的好友请求")
                    Button {
                        respond(friend, accept: false)
                    } label: {
                        Text("拒绝")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .background(Color.primary.opacity(0.05), in: Capsule())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(busy)
                    .accessibilityLabel("拒绝\(displayName(friend))的好友请求")
                    friendActionsMenu(friend)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .contextMenu { friendActions(friend) }
                if index < incoming.count - 1 { rowDivider }
            }
        }
        .dsCard()
    }

    private var friendsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "我的好友").padding(.bottom, 2)
            ForEach(Array(friendRows.enumerated()), id: \.element.id) { index, friend in
                HStack(spacing: 14) {
                    AvatarView(avatarUrl: friend.avatarUrl ?? "",
                               nickname: friend.nickname ?? "", size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName(friend))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .lineLimit(1)
                        Text(friend.isAccepted ? "好友" : "请求已发送，等对方接受")
                            .font(DS.FontToken.caption)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    Spacer(minLength: 0)
                    if friend.isAccepted {
                        NavigationLink {
                            CompatRecordsView()
                        } label: {
                            Text("合盘")
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 16)
                                .frame(height: 34)
                                .background(Color.primary.opacity(0.05), in: Capsule())
                                .foregroundStyle(DS.ColorToken.textPrimary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("与\(displayName(friend))合盘记录")
                    }
                    friendActionsMenu(friend)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .contextMenu { friendActions(friend) }
                if index < friendRows.count - 1 { rowDivider }
            }
        }
        .dsCard()
    }

    private var inviteCodeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "我的邀请码")
            if store.inviteCode.isEmpty {
                Text("邀请码还没拉到，联网后重新进入这一页。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            } else {
                HStack(spacing: 12) {
                    Text(store.inviteCode)
                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button {
                        UIPasteboard.general.string = store.inviteCode
                        copiedCode = true
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_600_000_000)
                            copiedCode = false
                        }
                    } label: {
                        Text(copiedCode ? "已复制" : "复制")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .background(Color.primary.opacity(0.05), in: Capsule())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("复制邀请码")
                    ShareLink(item: "来卜卜一起每日一卜，我的邀请码是 \(store.inviteCode)，在朋友页输入就能加我。") {
                        Text("分享")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .background(Color.primary, in: Capsule())
                            .foregroundStyle(DS.ColorToken.onAccent)
                    }
                    .accessibilityLabel("分享邀请码")
                }
                Text("朋友在卜卜朋友页输入邀请码，就能加你为好友。")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
        .dsCard()
    }

    private var addFriendCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "加好友")
            HStack(spacing: 10) {
                TextField("输入朋友的邀请码", text: $inviteInput)
                    .font(DS.FontToken.body)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.primary.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                     style: .continuous))
                    .accessibilityLabel("朋友的邀请码")
                Button {
                    addFriend()
                } label: {
                    Text("添加")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 20)
                        .frame(height: 44)
                        .background(DS.ColorToken.brandRed, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressableStyle())
                .disabled(busy || inviteInput.trimmingCharacters(
                    in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("用邀请码加好友")
            }
        }
        .dsCard()
    }

    private var compatEntry: some View {
        NavigationLink {
            CompatRecordsView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "heart")
                    .font(.system(size: 16))
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .foregroundStyle(DS.ColorToken.textPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("合盘记录")
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text("和朋友的合盘都收在这里")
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
        .accessibilityLabel("合盘记录")
    }

    private var blockedEntry: some View {
        NavigationLink {
            BlockedUsersView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "person.slash")
                    .font(.system(size: 16))
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .foregroundStyle(DS.ColorToken.textPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("已拉黑")
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text("查看拉黑的人，可以解除")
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
        .accessibilityLabel("已拉黑")
    }

    /// 举报 / 拉黑：长按行（contextMenu）和行尾「···」共用同一组动作。
    @ViewBuilder
    private func friendActions(_ friend: APIClient.Friend) -> some View {
        Button {
            reportTarget = friend
        } label: {
            Label("举报", systemImage: "exclamationmark.bubble")
        }
        Button(role: .destructive) {
            blockTarget = friend
        } label: {
            Label("拉黑", systemImage: "person.slash")
        }
    }

    private func friendActionsMenu(_ friend: APIClient.Friend) -> some View {
        Menu {
            friendActions(friend)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DS.ColorToken.textSecondary)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("\(displayName(friend))的更多操作，举报或拉黑")
    }

    private var rowDivider: some View {
        Divider()
            .overlay(DS.ColorToken.separator)
            .padding(.leading, 58)
    }

    private func displayName(_ friend: APIClient.Friend) -> String {
        let name = friend.nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "卜卜用户" : name
    }

    private func load() async {
        guard store.isLoggedIn else { return }
        if store.inviteCode.isEmpty { store.syncRemote() }
        do {
            friends = try await APIClient.shared.friends()
            failed = false
        } catch {
            failed = friends.isEmpty
        }
        loaded = true
    }

    private func addFriend() {
        let code = inviteInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, !busy else { return }
        busy = true
        message = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                try await APIClient.shared.addFriend(inviteCode: code)
                inviteInput = ""
                message = "请求已发送，等对方接受。"
                await load()
            } catch {
                message = (error as? LocalizedError)?.errorDescription
                    ?? "没加上，检查邀请码再试。"
            }
        }
    }

    private func respond(_ friend: APIClient.Friend, accept: Bool) {
        guard !busy else { return }
        busy = true
        message = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                if accept {
                    try await APIClient.shared.acceptFriend(id: friend.userId)
                    message = "已和\(displayName(friend))成为好友。"
                } else {
                    try await APIClient.shared.removeFriend(id: friend.userId)
                    message = "已拒绝\(displayName(friend))的请求。"
                }
                await load()
            } catch {
                message = (error as? LocalizedError)?.errorDescription
                    ?? "没处理上，再试一次。"
            }
        }
    }

    /// 拉黑（POST /users/:id/block）：成功后从好友列表移除，
    /// 可在「已拉黑」里解除；失败如实提示，人还留在列表里。
    private func block(_ friend: APIClient.Friend) {
        guard !busy else { return }
        busy = true
        message = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                try await APIClient.shared.blockUser(id: friend.userId)
                withAnimation(.easeInOut(duration: 0.25)) {
                    friends.removeAll { $0.userId == friend.userId }
                }
                message = "已拉黑\(displayName(friend))，可在「已拉黑」里解除。"
                await load()
            } catch {
                message = (error as? LocalizedError)?.errorDescription
                    ?? "拉黑没成功，再试一次。"
            }
        }
    }
}

// MARK: - 举报 / 已拉黑（build 9）

/// 举报一位用户：选原因（可补充说明，拼进 reason）后提交
/// POST /users/:id/report。成功回调给朋友页显示提示。
struct ReportUserView: View {
    let friend: APIClient.Friend
    var onReported: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var detail = ""
    @State private var sending = false
    @State private var errorMessage: String?

    private let reasons = ["骚扰辱骂", "垃圾广告", "冒充他人", "不当内容", "其他"]

    private var displayName: String {
        let name = friend.nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "卜卜用户" : name
    }
    private var canSend: Bool { !sending && !reason.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    HStack(spacing: 14) {
                        AvatarView(avatarUrl: friend.avatarUrl ?? "",
                                   nickname: friend.nickname ?? "", size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("举报\(displayName)")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(DS.ColorToken.textPrimary)
                            Text("选一个原因，我们会核查处理。")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .dsCard()
                    .riseIn(0)

                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader(title: "举报原因").padding(.bottom, 2)
                        ForEach(Array(reasons.enumerated()), id: \.offset) { index, option in
                            Button {
                                reason = option
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: reason == option
                                          ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 18))
                                        .foregroundStyle(reason == option
                                                         ? DS.ColorToken.brandRed
                                                         : DS.ColorToken.textSecondary)
                                    Text(option)
                                        .font(DS.FontToken.body)
                                        .foregroundStyle(DS.ColorToken.textPrimary)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel("举报原因：\(option)")
                            .accessibilityAddTraits(reason == option ? [.isSelected] : [])
                            if index < reasons.count - 1 {
                                Divider()
                                    .overlay(DS.ColorToken.separator)
                                    .padding(.leading, 30)
                            }
                        }
                    }
                    .dsCard()
                    .riseIn(1)

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "补充说明（可选）")
                        TextField("具体发生了什么", text: $detail, axis: .vertical)
                            .font(DS.FontToken.body)
                            .lineLimit(3...6)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.primary.opacity(0.04),
                                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                             style: .continuous))
                            .accessibilityLabel("补充说明，可选")
                    }
                    .dsCard()
                    .riseIn(2)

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
                            if sending { ProgressView().tint(.white) }
                            Text("提交举报")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(canSend ? DS.ColorToken.brandRed
                                            : DS.ColorToken.brandRed.opacity(0.35),
                                    in: Capsule())
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(!canSend)
                    .riseIn(3)
                    .accessibilityLabel("提交举报")
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 8)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .navigationTitle("举报")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func send() {
        guard canSend else { return }
        sending = true
        errorMessage = nil
        let trimmedDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullReason = trimmedDetail.isEmpty ? reason : "\(reason)：\(trimmedDetail)"
        Task { @MainActor in
            defer { sending = false }
            do {
                try await APIClient.shared.reportUser(id: friend.userId,
                                                      reason: fullReason)
                onReported()
                dismiss()
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? "举报没提交上，联网后再试。"
            }
        }
    }
}

/// 已拉黑列表（GET /blocks）：可解除拉黑（DELETE /users/:id/block）。
/// 朋友页和「我的 > 设置」共用。
struct BlockedUsersView: View {
    @State private var blocked: [APIClient.BlockedUser] = []
    @State private var loaded = false
    @State private var failed = false
    @State private var busyId: String?
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                Text("拉黑的人不会出现在你的好友列表里。解除拉黑后，可以重新用邀请码加好友。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .riseIn(0)

                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "已拉黑").padding(.bottom, 2)
                    if !loaded {
                        LoadingView(message: "拉黑列表加载中…")
                    } else if failed {
                        EmptyStateView(icon: "wifi.slash",
                                       title: "列表没拉到",
                                       message: "网络不通或服务器开小差，稍后再试。",
                                       actionTitle: "重试") {
                            loaded = false
                            Task { await load() }
                        }
                    } else if blocked.isEmpty {
                        EmptyStateView(icon: "person.slash",
                                       title: "没有拉黑的人",
                                       message: "在朋友列表长按一个人，可以举报或拉黑。")
                    } else {
                        ForEach(Array(blocked.enumerated()), id: \.element.id) { index, user in
                            HStack(spacing: 14) {
                                AvatarView(avatarUrl: user.avatarUrl ?? "",
                                           nickname: user.nickname ?? "", size: 44)
                                Text(displayName(user))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(DS.ColorToken.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Button {
                                    unblock(user)
                                } label: {
                                    HStack(spacing: 6) {
                                        if busyId == user.userId {
                                            ProgressView()
                                        }
                                        Text("解除拉黑")
                                            .font(.system(size: 13, weight: .semibold))
                                    }
                                    .padding(.horizontal, 16)
                                    .frame(height: 34)
                                    .background(Color.primary.opacity(0.05), in: Capsule())
                                    .foregroundStyle(DS.ColorToken.textPrimary)
                                }
                                .buttonStyle(PressableStyle())
                                .disabled(busyId != nil)
                                .accessibilityLabel("解除拉黑\(displayName(user))")
                            }
                            .padding(.vertical, 10)
                            if index < blocked.count - 1 {
                                Divider()
                                    .overlay(DS.ColorToken.separator)
                                    .padding(.leading, 58)
                            }
                        }
                    }
                }
                .dsCard()
                .riseIn(1)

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
        .navigationTitle("已拉黑")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func displayName(_ user: APIClient.BlockedUser) -> String {
        let name = user.nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "卜卜用户" : name
    }

    private func load() async {
        do {
            blocked = try await APIClient.shared.blocks()
            failed = false
        } catch {
            failed = blocked.isEmpty
        }
        loaded = true
    }

    private func unblock(_ user: APIClient.BlockedUser) {
        guard busyId == nil else { return }
        busyId = user.userId
        message = nil
        Task { @MainActor in
            defer { busyId = nil }
            do {
                try await APIClient.shared.unblockUser(id: user.userId)
                withAnimation(.easeInOut(duration: 0.25)) {
                    blocked.removeAll { $0.userId == user.userId }
                }
                message = "已解除拉黑\(displayName(user))。"
            } catch {
                message = (error as? LocalizedError)?.errorDescription
                    ?? "没解除上，再试一次。"
            }
        }
    }
}

// MARK: - 合盘记录（GET /compat-records）

struct CompatRecordsView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var records: [APIClient.CompatRecord] = []
    @State private var loaded = false
    @State private var failed = false
    @State private var showLogin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                if !store.isLoggedIn {
                    VStack(alignment: .leading, spacing: 12) {
                        EmptyStateView(icon: "heart",
                                       title: "登录后看合盘记录",
                                       message: "合盘记录跟着账号走。")
                        Button {
                            showLogin = true
                        } label: {
                            Text("登录")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(DS.ColorToken.brandRed, in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("登录")
                    }
                    .dsCard()
                    .riseIn(0)
                } else if !loaded {
                    LoadingView(message: "合盘记录加载中…").riseIn(0)
                } else if failed {
                    EmptyStateView(icon: "wifi.slash",
                                   title: "合盘记录没拉到",
                                   message: "网络不通或服务器开小差，稍后再试。",
                                   actionTitle: "重试") {
                        loaded = false
                        Task { await load() }
                    }
                    .dsCard()
                    .riseIn(0)
                } else if records.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EmptyStateView(icon: "heart",
                                       title: "还没有合盘记录",
                                       message: "去占卜页的合盘填两个人的生日，卜完会收在这里。")
                        if let hepan = SeedData.schools.first(where: { $0.id == "hepan" }) {
                            NavigationLink {
                                SchoolDetailView(school: hepan)
                            } label: {
                                Text("去合盘")
                                    .font(.system(size: 14, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(Color.primary, in: Capsule())
                                    .foregroundStyle(DS.ColorToken.onAccent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("去合盘")
                        }
                    }
                    .dsCard()
                    .riseIn(0)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(record.partnerName?.isEmpty == false
                                         ? "与\(record.partnerName!)合盘" : "合盘")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(DS.ColorToken.textPrimary)
                                    Spacer(minLength: 0)
                                    if let date = record.createdAt {
                                        Text(Self.dateText(date))
                                            .font(DS.FontToken.caption)
                                            .foregroundStyle(DS.ColorToken.textSecondary)
                                    }
                                }
                                if let interpretation = record.interpretation,
                                   !interpretation.isEmpty {
                                    Text(interpretation)
                                        .font(DS.FontToken.sub)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                        .lineLimit(3)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(.vertical, 10)
                            if index < records.count - 1 {
                                Divider().overlay(DS.ColorToken.separator)
                            }
                        }
                    }
                    .dsCard()
                    .riseIn(0)
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("合盘记录")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) {
            LoginView().environmentObject(store)
        }
        .task { await load() }
    }

    private static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private func load() async {
        guard store.isLoggedIn else { return }
        do {
            records = try await APIClient.shared.compatRecords()
            failed = false
        } catch {
            failed = records.isEmpty
        }
        loaded = true
    }
}


/// 连卜弹窗（底部半屏，参考续航窗）：大标题、连卜/累计卡、本周日历、分享。
/// 真数据：Store.checkinDays 来自后端 /me checkinDates；最佳连卜由打卡日算。
struct StreakDetailView: View {
    @EnvironmentObject private var store: BubuStore

    private var bestStreak: Int {
        let days = store.checkinDays.sorted()
        var best = 0, run = 0
        var prev: Date?
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        for key in days {
            guard let date = f.date(from: key) else { continue }
            if let prev, Calendar.current.date(byAdding: .day, value: 1, to: prev) == date {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            prev = date
        }
        return max(best, store.streak)
    }

    private var thisYearCount: Int {
        let year = Calendar.current.component(.year, from: Date())
        return store.checkinDays.filter { $0.hasPrefix("\(year)-") }.count
    }

    /// 本周周日到周六。
    private var weekDays: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1=周日
        let sunday = cal.date(byAdding: .day, value: -(weekday - 1), to: today)!
        return (0..<7).map { cal.date(byAdding: .day, value: $0, to: sunday)! }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Spacer()
                    ShareLink(item: "【卜卜】我已连卜 \(store.streak) 天，累计 \(store.checkinDays.count) 天。") {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17))
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(Color.primary.opacity(0.06), in: Circle())
                    }
                    .accessibilityLabel("分享连卜")
                }

                Text("连卜，帮你养成\n每天卜一下的习惯。")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    statCard(title: "连卜天数", value: store.streak,
                             icon: "bolt.fill", footer: "最佳：\(bestStreak)")
                    statCard(title: "累计天数", value: store.checkinDays.count,
                             icon: "calendar", footer: "今年：\(thisYearCount) 天")
                }

                Text(store.checkedInToday
                     ? "今天已卜，明天见。"
                     : "今天还没卜，点下面打卡。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)

                if !store.checkedInToday {
                    Button("今日打卡") { store.checkIn() }
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(DS.ColorToken.brandRed,
                                    in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.white)
                }

                weekCalendar
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(DS.ColorToken.background)
    }

    private func statCard(title: String, value: Int, icon: String, footer: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(DS.ColorToken.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(value)")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(DS.ColorToken.brandRed)
            }
            Text(footer)
                .font(.system(size: 13))
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.primary.opacity(0.04),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(DS.ColorToken.separator, lineWidth: 1)
        )
    }

    private var weekCalendar: some View {
        let cal = Calendar.current
        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(["周日", "周一", "周二", "周三", "周四", "周五", "周六"], id: \.self) { name in
                    Text(name)
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 0) {
                ForEach(weekDays, id: \.self) { day in
                    let isToday = cal.isDateInToday(day)
                    let done = store.checkinDays.contains(Self.key(day))
                    Text("\(cal.component(.day, from: day))")
                        .font(.system(size: 15, weight: isToday ? .bold : .regular))
                        .foregroundStyle(isToday ? .white
                                         : done ? DS.ColorToken.brandRed
                                         : DS.ColorToken.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(isToday ? DS.ColorToken.brandRed : Color.clear,
                                    in: Circle())
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("\(cal.component(.day, from: day))日\(isToday ? "，今天" : "")\(done ? "，已打卡" : "")")
                }
            }
        }
    }

    static func key(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: d)
    }
}
