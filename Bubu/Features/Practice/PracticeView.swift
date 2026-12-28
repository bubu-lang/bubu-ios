import SwiftUI
import AVKit
import AVFoundation
import UIKit

/// 计划页：练功 + 读书都做成 YouVersion 式计划——
/// 封面图、进度条、天数；下面保留 12 门功课跟练。
/// 计划列表拉后端 /plans 真数据（每日课 lessons），拉不到用本地 PlanData 兜底；
/// 进度一律走 BubuStore.planDone 真进度，不造假。未登录不显示进度、
/// 打勾弹登录不记录；练功计时/看视频可未登录。
struct Plan: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let days: Int
    /// 兼容旧签名保留；真实进度在 BubuStore.planDone，不要用这个字段展示。
    let doneDays: Int
    let image: String
    let daily: String
    /// 后端每日课（本地兜底计划为空，详情页会再拉一次补齐）。
    var lessons: [APIClient.PlanDay] = []

    func lesson(forDay day: Int) -> APIClient.PlanDay? {
        lessons.first { $0.day == day }
    }
}

extension Plan {
    /// 后端计划转本地展示模型：封面/副标题优先沿用本地同 id 的，其余按类目兜底。
    init(remote: APIClient.RemotePlan) {
        let local = PlanData.plans.first { $0.id == remote.id }
        let lessons = remote.lessons.sorted { $0.day < $1.day }
        let subtitle = remote.subtitle ?? local?.subtitle ?? remote.category
        self.id = remote.id
        self.title = remote.title
        self.subtitle = subtitle
        self.days = remote.days > 0 ? remote.days : max(lessons.count, 1)
        self.doneDays = 0
        self.image = local?.image ?? Self.coverImage(category: remote.category)
        self.daily = lessons.first?.title ?? local?.daily ?? subtitle
        self.lessons = lessons
    }

    private static func coverImage(category: String) -> String {
        let c = category.lowercased()
        if c.contains("sleep") || c.contains("睡") { return "daily-marble" }
        if c.contains("read") || c.contains("book") || c.contains("经") || c.contains("读") {
            return "daily-marble"
        }
        if c.contains("qigong") || c.contains("practice") || c.contains("功") || c.contains("练") {
            return "qigong"
        }
        return "mountain"
    }
}

enum PlanData {
    /// 本地兜底（与后端 6 个计划同 id）；doneDays 一律 0，进度走 store。
    static let plans: [Plan] = [
        Plan(id: "jingxin21", title: "21天静心", subtitle: "每天一段经典 + 3 分钟呼吸",
             days: 21, doneDays: 0, image: "qigong", daily: "心经一段 + 呼吸 3 分钟"),
        Plan(id: "baduanjin7", title: "7天八段锦", subtitle: "每天一式，跟练计时",
             days: 7, doneDays: 0, image: "mountain", daily: "两手托天理三焦"),
        Plan(id: "sleep7", title: "7天睡个好觉", subtitle: "睡前放松 + 心经",
             days: 7, doneDays: 0, image: "daily-marble", daily: "身体扫描 10 分钟"),
        Plan(id: "zhuanyun7", title: "7天好状态", subtitle: "每日一卜 + 一件小事",
             days: 7, doneDays: 0, image: "mountain", daily: "卜一下，做一件小事"),
        Plan(id: "daodejing21", title: "21天道德经", subtitle: "每天四章，读完五千言",
             days: 21, doneDays: 0, image: "daily-marble", daily: "第一至四章"),
        Plan(id: "zhanzhuang21", title: "21天站桩", subtitle: "每天站 10 分钟，站出内劲",
             days: 21, doneDays: 0, image: "qigong", daily: "浑圆桩 10 分钟"),
    ]
}

struct PracticeView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var plans: [Plan] = PlanData.plans
    @State private var loadedRemote = false
    private let categories = ["中国功法", "瑜伽", "呼吸冥想"]
    private var coursesByCategory: [(category: String, courses: [Course])] {
        categories.map { category in
            (category, SeedData.courses.filter { $0.category == category })
        }
    }

    /// 展示用已完成天：未登录一律空（不显示本地旧进度/假进度）。
    private func visibleDone(_ planId: String) -> Set<Int> {
        store.isLoggedIn ? store.planDone(planId) : []
    }

    /// 正在进行中的计划优先做大卡，没有就用第一个。
    private var activePlan: Plan? {
        plans.first {
            let done = visibleDone($0.id).count
            return done > 0 && done < $0.days
        } ?? plans.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text("计划")
                        .font(DS.FontToken.pageTitle)
                        .riseIn(0)

                    if let active = activePlan {
                        activePlanCard(active).riseIn(1)
                    }

                    SectionHeader(title: "全部计划")
                        .padding(.top, 8)
                        .riseIn(2)

                    ForEach(Array(plans.filter { $0.id != activePlan?.id }.enumerated()),
                            id: \.element.id) { index, plan in
                        NavigationLink {
                            PlanDetailView(plan: plan)
                        } label: {
                            planRow(plan)
                        }
                        .buttonStyle(.plain)
                        .riseIn(3 + index)
                    }

                    SectionHeader(title: "练功跟练")
                        .padding(.top, 10)
                        .riseIn(9)

                    ForEach(Array(coursesByCategory.enumerated()), id: \.offset) { catIndex, group in
                        let category = group.category
                        VStack(alignment: .leading, spacing: 0) {
                            Text(category)
                                .font(DS.FontToken.sub)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                                .padding(.bottom, 2)
                            ForEach(Array(group.courses.enumerated()), id: \.element.id) { index, course in
                                NavigationLink {
                                    CourseDetailView(course: course)
                                } label: {
                                    courseRow(course)
                                }
                                .buttonStyle(.plain)
                                if index < group.courses.count - 1 {
                                    Divider()
                                        .overlay(DS.ColorToken.separator)
                                        .padding(.leading, 52)
                                }
                            }
                        }
                        .dsCard()
                        .riseIn(10 + catIndex)
                    }
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .toolbar(.hidden, for: .navigationBar)
            .task { await loadPlans() }
        }
    }

    @MainActor
    private func loadPlans() async {
        guard !loadedRemote else { return }
        guard let remote = try? await APIClient.shared.plans(), !remote.isEmpty else {
            return // 拉不到保持本地兜底，下次进入再试
        }
        plans = remote.map(Plan.init(remote:))
        loadedRemote = true
    }

    private func activePlanCard(_ plan: Plan) -> some View {
        let done = visibleDone(plan.id)
        let nextDay = (1...max(plan.days, 1)).first { !done.contains($0) }
        let todayTitle = nextDay.flatMap { plan.lesson(forDay: $0)?.title } ?? plan.daily
        return NavigationLink {
            PlanDetailView(plan: plan)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(plan.image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .contentShape(Rectangle()) // 竖图溢出命中区不得盖住上方卡片
                VStack(alignment: .leading, spacing: 7) {
                    Text(plan.title)
                        .font(DS.FontToken.cardTitle)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text(!store.isLoggedIn
                         ? "共 \(plan.days) 天 · 今天：\(todayTitle) · 登录后记录进度"
                         : done.isEmpty
                            ? "共 \(plan.days) 天 · 今天：\(todayTitle)"
                            : "已完成 \(done.count) / \(plan.days) 天 · 今天：\(todayTitle)")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .lineLimit(1)
                    if store.isLoggedIn {
                        ProgressBar(fraction: plan.days > 0
                                    ? Double(done.count) / Double(plan.days) : 0)
                            .padding(.top, 3)
                    }
                }
                .padding(16)
            }
            .background(DS.ColorToken.card,
                        in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.isLoggedIn
                            ? "\(plan.title)，已完成 \(done.count) 天，共 \(plan.days) 天"
                            : "\(plan.title)，共 \(plan.days) 天，登录后记录进度")
    }

    private func planRow(_ plan: Plan) -> some View {
        let doneCount = visibleDone(plan.id).count
        return HStack(spacing: 16) {
            Image(plan.image)
                .resizable()
                .scaledToFill()
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                .contentShape(Rectangle())
            VStack(alignment: .leading, spacing: 4) {
                Text(plan.title)
                    .font(DS.FontToken.title)
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text(plan.subtitle)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(1)
                Text(doneCount > 0 ? "已完成 \(doneCount) / \(plan.days) 天" : "\(plan.days) 天")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
        }
        .dsCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(plan.title)，\(plan.days) 天，\(plan.subtitle)")
    }

    private func courseRow(_ course: Course) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "figure.mind.and.body")
                .font(.system(size: 17))
                .frame(width: 38, height: 38)
                .background(Color.primary.opacity(0.05), in: Circle())
                .foregroundStyle(DS.ColorToken.textPrimary)
            VStack(alignment: .leading, spacing: 2) {
                Text(course.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text(course.intro)
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("\(course.minutes)分钟")
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(course.name)，\(course.minutes)分钟，\(course.intro)")
    }
}

struct PlanDetailView: View {
    let plan: Plan
    @EnvironmentObject private var store: BubuStore
    /// 从发现页等入口进来时 plan 可能没带 lessons，进详情再拉一次补齐。
    @State private var fetchedLessons: [APIClient.PlanDay] = []
    @State private var showLogin = false

    /// 未登录不显示进度（本地旧记录不外露），打勾弹登录。
    private var done: Set<Int> { store.isLoggedIn ? store.planDone(plan.id) : [] }
    private var lessons: [APIClient.PlanDay] {
        plan.lessons.isEmpty ? fetchedLessons : plan.lessons
    }
    private var totalDays: Int {
        max(plan.days, lessons.map(\.day).max() ?? 0)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                Image(plan.image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 190)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                    .allowsHitTesting(false) // 装饰头图，溢出命中区不得盖住导航栏
                    .riseIn(0)

                VStack(alignment: .leading, spacing: 7) {
                    Text(plan.title).font(DS.FontToken.cardTitle)
                    Text(plan.subtitle)
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    if store.isLoggedIn {
                        Text("已完成 \(done.count) / \(totalDays) 天")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        ProgressBar(fraction: totalDays > 0
                                    ? Double(done.count) / Double(totalDays) : 0)
                            .padding(.top, 3)
                    } else {
                        Button {
                            showLogin = true
                        } label: {
                            Text("共 \(totalDays) 天 · 登录后打勾记录进度")
                                .font(DS.FontToken.sub)
                                .foregroundStyle(DS.ColorToken.brandRed)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("登录后打勾记录进度")
                    }
                }
                .dsCard()
                .riseIn(1)

                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "每日")
                        .padding(.bottom, 4)
                    if totalDays > 0 {
                        ForEach(1...totalDays, id: \.self) { day in
                            let lesson = lessons.first { $0.day == day }
                            Button {
                                guard store.isLoggedIn else {
                                    showLogin = true
                                    return
                                }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                                    store.togglePlanDay(plan.id, day)
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: done.contains(day)
                                          ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 20))
                                        .foregroundStyle(done.contains(day)
                                                         ? DS.ColorToken.brandRed
                                                         : DS.ColorToken.textSecondary.opacity(0.5))
                                        .symbolEffect(.bounce, value: done.contains(day))
                                        .padding(.top, 1)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(lesson.map { "第 \(day) 天 · \($0.title)" }
                                             ?? "第 \(day) 天")
                                            .font(DS.FontToken.body)
                                            .foregroundStyle(DS.ColorToken.textPrimary)
                                            .multilineTextAlignment(.leading)
                                        if let lesson, !lesson.body.isEmpty {
                                            Text(lesson.body)
                                                .font(DS.FontToken.sub)
                                                .foregroundStyle(DS.ColorToken.textSecondary)
                                                .multilineTextAlignment(.leading)
                                                .fixedSize(horizontal: false, vertical: true)
                                        } else if lesson == nil {
                                            Text(plan.daily)
                                                .font(DS.FontToken.sub)
                                                .foregroundStyle(DS.ColorToken.textSecondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel("第 \(day) 天\(lesson.map { "，\($0.title)" } ?? "")，\(done.contains(day) ? "已完成" : "未完成")")
                            if day < totalDays {
                                Divider()
                                    .overlay(DS.ColorToken.separator)
                                    .padding(.leading, 32)
                            }
                        }
                    } else {
                        Text("这个计划还没有每日内容。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                            .padding(.vertical, 11)
                    }
                }
                .dsCard()
                .riseIn(2)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(plan.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) {
            LoginView().environmentObject(store)
        }
        .task { await loadLessonsIfNeeded() }
    }

    @MainActor
    private func loadLessonsIfNeeded() async {
        guard plan.lessons.isEmpty, fetchedLessons.isEmpty else { return }
        guard let remote = try? await APIClient.shared.plans(),
              let match = remote.first(where: { $0.id == plan.id }) else { return }
        fetchedLessons = match.lessons.sorted { $0.day < $1.day }
    }
}

// MARK: - 跟练（原练功功能保留）

@MainActor
final class PracticeViewModel: ObservableObject {
    @Published var secondsLeft: Int = 0
    @Published var isRunning = false
    @Published var currentStep = 0
    @Published var finished = false
    private var timer: Timer?

    func start(course: Course) {
        secondsLeft = course.minutes * 60
        currentStep = 0
        finished = false
        isRunning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                if self.secondsLeft > 0 {
                    self.secondsLeft -= 1
                    let elapsed = course.minutes * 60 - self.secondsLeft
                    let perStep = max(1, course.minutes * 60 / max(1, course.steps.count))
                    self.currentStep = min(course.steps.count - 1, elapsed / perStep)
                } else {
                    self.finished = true
                    self.stop()
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
        }
    }

    func pause() { isRunning = false }
    func resume() { isRunning = true }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        stop()
        secondsLeft = 0
        currentStep = 0
        finished = false
    }

    var timeText: String {
        String(format: "%02d:%02d", secondsLeft / 60, secondsLeft % 60)
    }
}

/// 课程 id -> 后端媒体类目（/media?category=）。
private func mediaCategory(forCourseId id: String) -> String {
    switch id {
    case "taiji": return "taichi"
    case "breath478": return "breathing"
    case "sleep-sound": return "sleep"
    default:
        if id.hasPrefix("yoga") { return "yoga" }
        return id // baduanjin / wuqinxi / yijinjing / zhanzhuang / paibaxu / meditation
    }
}

struct CourseDetailView: View {
    let course: Course
    var initialMediaId: String? = nil
    @StateObject private var viewModel = PracticeViewModel()
    @State private var media: [APIClient.MediaItem] = []
    @State private var mediaLoaded = false
    @State private var mediaFailed = false
    @State private var audioPlayer: AVPlayer?
    @State private var playingAudioId: String?
    @State private var audioPlaying = false

    private var orderedMedia: [APIClient.MediaItem] {
        guard let initialMediaId else { return media }
        return media.sorted {
            ($0.id == initialMediaId ? 0 : 1) < ($1.id == initialMediaId ? 0 : 1)
        }
    }
    private var videos: [APIClient.MediaItem] { orderedMedia.filter { $0.kind == "video" } }
    private var audios: [APIClient.MediaItem] { orderedMedia.filter { $0.kind == "audio" } }
    private var images: [APIClient.MediaItem] { orderedMedia.filter { $0.kind == "image" } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                Image("qigong")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                    .allowsHitTesting(false) // 装饰头图，溢出命中区不得盖住导航栏
                    .riseIn(0)

                VStack(alignment: .leading, spacing: 5) {
                    Text(course.name).font(DS.FontToken.pageTitle)
                    Text("\(course.category) · \(course.minutes) 分钟")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(course.intro)
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .riseIn(1)

                Text("安全提示：本练习为传统健身文化参考，不构成医疗建议或治疗方案。孕妇、心脑血管及慢性病患者、急性损伤期人群请在医生指导下进行；如感不适，请立即停止。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .dsCard()
                    .riseIn(2)

                mediaSection.riseIn(2)

                VStack(spacing: 16) {
                    Text(viewModel.finished
                         ? "练完了"
                         : viewModel.secondsLeft == 0 && !viewModel.isRunning
                            ? String(format: "%02d:00", course.minutes)
                            : viewModel.timeText)
                        .font(.system(size: 56, weight: .light, design: .monospaced))
                        .accessibilityLabel("剩余时间 \(viewModel.timeText)")
                    HStack(spacing: 12) {
                        Button {
                            if viewModel.secondsLeft == 0 {
                                viewModel.start(course: course)
                            } else if viewModel.isRunning {
                                viewModel.pause()
                            } else {
                                viewModel.resume()
                            }
                        } label: {
                            Text(viewModel.isRunning ? "暂停"
                                 : viewModel.finished ? "再练一次"
                                 : viewModel.secondsLeft > 0 ? "继续跟练" : "开始跟练")
                                .font(.system(size: 15, weight: .semibold))
                                .padding(.horizontal, 28)
                                .frame(height: 46)
                                .background(Color.primary, in: Capsule())
                                .foregroundStyle(DS.ColorToken.onAccent)
                        }
                        .buttonStyle(PressableStyle())
                        Button {
                            viewModel.reset()
                        } label: {
                            Text("重置")
                                .font(.system(size: 15, weight: .semibold))
                                .padding(.horizontal, 22)
                                .frame(height: 46)
                                .background(DS.ColorToken.card, in: Capsule())
                                .overlay(Capsule().stroke(DS.ColorToken.separator, lineWidth: 1))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .frame(maxWidth: .infinity)
                .dsCard(padding: 20)
                .riseIn(3)

                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "动作步骤")
                        .padding(.bottom, 4)
                    ForEach(Array(course.steps.enumerated()), id: \.offset) { index, step in
                        let active = index == viewModel.currentStep && viewModel.isRunning
                        HStack(spacing: 14) {
                            Text("\(index + 1)")
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .foregroundStyle(active ? .white : DS.ColorToken.textSecondary)
                                .frame(width: 26, height: 26)
                                .background(active ? DS.ColorToken.brandRed
                                                   : Color.primary.opacity(0.05),
                                            in: Circle())
                            Text(step)
                                .font(.system(size: 15, weight: active ? .bold : .regular))
                            Spacer()
                        }
                        .padding(.vertical, 9)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("第\(index + 1)步，\(step)")
                        if index < course.steps.count - 1 {
                            Divider()
                                .overlay(DS.ColorToken.separator)
                                .padding(.leading, 40)
                        }
                    }
                }
                .dsCard()
                .riseIn(4)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(course.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadMedia() }
        .onDisappear {
            viewModel.stop()
            audioPlayer?.pause()
            audioPlaying = false
        }
    }

    // MARK: 跟练媒体

    @MainActor
    private func loadMedia() async {
        guard !mediaLoaded || mediaFailed else { return }
        mediaLoaded = false
        do {
            media = try await APIClient.shared.media(
                category: mediaCategory(forCourseId: course.id))
            mediaFailed = false
        } catch {
            media = []
            mediaFailed = true
        }
        mediaLoaded = true
    }

    @ViewBuilder
    private var mediaSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "跟练媒体")
            if !mediaLoaded {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在加载跟练媒体…")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()
            } else if media.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(mediaFailed ? "跟练媒体加载失败" : "暂无跟练媒体")
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text(mediaFailed
                         ? "网络不顺，点下面重试。"
                         : "这门功课的视频和音频还在整理中，先按下面步骤跟练。")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    if mediaFailed {
                        Button("重试") {
                            Task { await loadMedia() }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .frame(minHeight: 44)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()
            } else {
                ForEach(videos) { item in
                    MediaVideoCard(item: item)
                }
                if !audios.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(audios.enumerated()), id: \.element.id) { index, item in
                            audioRow(item)
                            if index < audios.count - 1 {
                                Divider()
                                    .overlay(DS.ColorToken.separator)
                                    .padding(.leading, 52)
                            }
                        }
                    }
                    .dsCard()
                }
                if !images.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(images) { item in
                                imageCard(item)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollClipDisabled()
                }
            }
        }
    }

    private func attributionText(_ item: APIClient.MediaItem) -> String? {
        let parts = [item.license, item.attribution]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func audioRow(_ item: APIClient.MediaItem) -> some View {
        let isCurrent = playingAudioId == item.id
        return HStack(spacing: 14) {
            Button {
                toggleAudio(item)
            } label: {
                Image(systemName: isCurrent && audioPlaying
                      ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(DS.ColorToken.brandRed)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(isCurrent && audioPlaying
                                ? "暂停 \(item.name)" : "播放 \(item.name)")
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let credit = attributionText(item) {
                    Text(credit)
                        .font(.system(size: 11))
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func imageCard(_ item: APIClient.MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            AsyncImage(url: URL(string: item.url), transaction: Transaction(animation: .easeInOut(duration: 0.2))) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    Image(systemName: "photo")
                        .font(.system(size: 22))
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                default:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: 160, height: 120)
            .background(DS.ColorToken.surface)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
            .contentShape(Rectangle())
            Text(item.name)
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let credit = attributionText(item) {
                Text(credit)
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(width: 160, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.name)
    }

    private func toggleAudio(_ item: APIClient.MediaItem) {
        if playingAudioId == item.id, let player = audioPlayer {
            if audioPlaying {
                player.pause()
                audioPlaying = false
            } else {
                if let current = player.currentItem, current.duration.isNumeric,
                   player.currentTime() >= current.duration {
                    player.seek(to: .zero)
                }
                player.play()
                audioPlaying = true
            }
            return
        }
        guard let url = URL(string: item.url) else { return }
        audioPlayer?.pause()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        let player = AVPlayer(url: url)
        audioPlayer = player
        playingAudioId = item.id
        player.play()
        audioPlaying = true
    }
}

/// 跟练视频卡：AVKit VideoPlayer 流播 mp4，离开页面自动暂停。
private struct MediaVideoCard: View {
    let item: APIClient.MediaItem
    @State private var player: AVPlayer?

    init(item: APIClient.MediaItem) {
        self.item = item
        _player = State(initialValue: URL(string: item.url).map { AVPlayer(url: $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let player {
                VideoPlayer(player: player)
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.small,
                                                style: .continuous))
            } else {
                Text("视频地址无效")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
                    .background(DS.ColorToken.surface,
                                in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                     style: .continuous))
            }
            Text(item.name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DS.ColorToken.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let credit = creditText {
                Text(credit)
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .dsCard()
        .onDisappear { player?.pause() }
    }

    private var creditText: String? {
        let parts = [item.license, item.attribution]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
