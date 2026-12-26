import SwiftUI

/// 计划页：练功 + 读书都做成 YouVersion 式计划——
/// 封面图、进度条、天数、朋友同行；下面保留 12 门功课跟练。
struct Plan: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let days: Int
    let doneDays: Int
    let image: String
    let daily: String
}

enum PlanData {
    static let plans: [Plan] = [
        Plan(id: "jingxin21", title: "21天静心", subtitle: "每天一段经典 + 3 分钟呼吸",
             days: 21, doneDays: 8, image: "qigong", daily: "心经一段 + 呼吸 3 分钟"),
        Plan(id: "baduanjin7", title: "7天八段锦", subtitle: "每天一式，跟练计时",
             days: 7, doneDays: 0, image: "mountain", daily: "两手托天理三焦"),
        Plan(id: "sleep7", title: "7天睡个好觉", subtitle: "睡前放松 + 心经",
             days: 7, doneDays: 0, image: "daily-marble", daily: "身体扫描 10 分钟"),
        Plan(id: "zhuanyun7", title: "7天转运", subtitle: "每日一卜 + 一件小事",
             days: 7, doneDays: 0, image: "mountain", daily: "卜一下，做一件小事"),
        Plan(id: "daodejing21", title: "21天道德经", subtitle: "每天四章，读完五千言",
             days: 21, doneDays: 0, image: "daily-marble", daily: "第一至四章"),
        Plan(id: "zhanzhuang21", title: "21天站桩", subtitle: "每天站 10 分钟，站出内劲",
             days: 21, doneDays: 0, image: "qigong", daily: "浑圆桩 10 分钟"),
    ]
}

struct PracticeView: View {
    private let categories = ["中国功法", "瑜伽", "呼吸冥想"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text("计划")
                        .font(DS.FontToken.pageTitle)
                        .riseIn(0)

                    if let active = PlanData.plans.first {
                        activePlanCard(active).riseIn(1)
                    }

                    SectionHeader(title: "全部计划")
                        .padding(.top, 8)
                        .riseIn(2)

                    ForEach(Array(PlanData.plans.dropFirst().enumerated()), id: \.element.id) { index, plan in
                        NavigationLink {
                            PlanDetailView(plan: plan)
                        } label: {
                            planRow(plan)
                        }
                        .buttonStyle(PressableStyle())
                        .riseIn(3 + index)
                    }

                    SectionHeader(title: "练功跟练")
                        .padding(.top, 10)
                        .riseIn(9)

                    ForEach(Array(categories.enumerated()), id: \.offset) { catIndex, category in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(category)
                                .font(DS.FontToken.sub)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                                .padding(.bottom, 2)
                            ForEach(Array(SeedData.courses.filter { $0.category == category }
                                .enumerated()), id: \.element.id) { index, course in
                                NavigationLink {
                                    CourseDetailView(course: course)
                                } label: {
                                    courseRow(course)
                                }
                                .buttonStyle(PressableStyle())
                                if index < SeedData.courses.filter({ $0.category == category }).count - 1 {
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
        }
    }

    private func activePlanCard(_ plan: Plan) -> some View {
        NavigationLink {
            PlanDetailView(plan: plan)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(plan.image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .clipped()
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(plan.title)
                            .font(DS.FontToken.cardTitle)
                            .foregroundStyle(DS.ColorToken.textPrimary)
                        Spacer()
                        AvatarStack(extra: 2)
                    }
                    Text("第 \(plan.doneDays) / \(plan.days) 天 · 今天：\(plan.daily)")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    ProgressBar(fraction: Double(plan.doneDays) / Double(plan.days))
                        .padding(.top, 3)
                }
                .padding(16)
            }
            .background(DS.ColorToken.card,
                        in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 2)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(plan.title)，第 \(plan.doneDays) 天，共 \(plan.days) 天")
    }

    private func planRow(_ plan: Plan) -> some View {
        HStack(spacing: 16) {
            Image(plan.image)
                .resizable()
                .scaledToFill()
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(plan.title)
                    .font(DS.FontToken.title)
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text(plan.subtitle)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text("\(plan.days) 天")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    AvatarStack(names: ["郎", "小"])
                }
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
    @State private var done: Set<Int>

    init(plan: Plan) {
        self.plan = plan
        _done = State(initialValue: plan.doneDays > 0 ? Set(1...plan.doneDays) : [])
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
                    .riseIn(0)

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(plan.title).font(DS.FontToken.cardTitle)
                        Spacer()
                        AvatarStack(extra: 2)
                    }
                    Text(plan.subtitle)
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text("已完成 \(done.count) / \(plan.days) 天")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    ProgressBar(fraction: Double(done.count) / Double(plan.days))
                        .padding(.top, 3)
                }
                .dsCard()
                .riseIn(1)

                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "每日")
                        .padding(.bottom, 4)
                    ForEach(1...plan.days, id: \.self) { day in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                if done.contains(day) { done.remove(day) } else { done.insert(day) }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: done.contains(day)
                                      ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20))
                                    .foregroundStyle(done.contains(day)
                                                     ? DS.ColorToken.brandRed
                                                     : DS.ColorToken.textSecondary.opacity(0.5))
                                Text("第 \(day) 天")
                                    .font(DS.FontToken.body)
                                    .foregroundStyle(DS.ColorToken.textPrimary)
                                Spacer()
                                Text(plan.daily)
                                    .font(DS.FontToken.sub)
                                    .foregroundStyle(DS.ColorToken.textSecondary)
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("第 \(day) 天，\(done.contains(day) ? "已完成" : "未完成")")
                        if day < plan.days {
                            Divider()
                                .overlay(DS.ColorToken.separator)
                                .padding(.leading, 32)
                        }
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
    }
}

// MARK: - 跟练（原练功功能保留）

@MainActor
final class PracticeViewModel: ObservableObject {
    @Published var secondsLeft: Int = 0
    @Published var isRunning = false
    @Published var currentStep = 0
    private var timer: Timer?

    func start(course: Course) {
        secondsLeft = course.minutes * 60
        currentStep = 0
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
                    self.stop()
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

    var timeText: String {
        String(format: "%02d:%02d", secondsLeft / 60, secondsLeft % 60)
    }
}

struct CourseDetailView: View {
    let course: Course
    @StateObject private var viewModel = PracticeViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                Image("qigong")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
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

                VStack(spacing: 16) {
                    Text(viewModel.secondsLeft == 0 && !viewModel.isRunning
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
                            Text(viewModel.isRunning ? "暂停" : "开始跟练")
                                .font(.system(size: 15, weight: .semibold))
                                .padding(.horizontal, 28)
                                .frame(height: 46)
                                .background(Color.primary, in: Capsule())
                                .foregroundStyle(DS.ColorToken.onAccent)
                        }
                        .buttonStyle(PressableStyle())
                        Button {
                            viewModel.stop()
                        } label: {
                            Text("结束")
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
                .riseIn(2)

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
                .riseIn(3)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(course.name)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { viewModel.stop() }
    }
}
