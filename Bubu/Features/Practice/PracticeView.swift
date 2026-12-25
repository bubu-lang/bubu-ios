import SwiftUI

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

struct PracticeView: View {
    private let categories = ["中国功法", "瑜伽", "呼吸冥想"]

    var body: some View {
        NavigationStack {
            List {
                ForEach(categories, id: \.self) { category in
                    Section(category) {
                        ForEach(SeedData.courses.filter { $0.category == category }) { course in
                            NavigationLink {
                                CourseDetailView(course: course)
                            } label: {
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    HStack {
                                        Text(course.name).font(.headline)
                                        Spacer()
                                        Text("\(course.minutes)分钟")
                                            .font(DS.FontToken.caption)
                                            .foregroundStyle(DS.ColorToken.textSecondary)
                                    }
                                    Text(course.intro)
                                        .font(DS.FontToken.caption)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                }
                            }
                            .accessibilityLabel("\(course.name)，\(course.minutes)分钟，\(course.intro)")
                        }
                    }
                }
            }
            .navigationTitle("练功")
        }
    }
}

struct CourseDetailView: View {
    let course: Course
    @StateObject private var viewModel = PracticeViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text(course.name).font(DS.FontToken.display)
                    Text(course.intro).foregroundStyle(DS.ColorToken.textSecondary)
                }

                VStack(spacing: DS.Spacing.m) {
                    Text(viewModel.secondsLeft == 0 && !viewModel.isRunning
                         ? String(format: "%02d:00", course.minutes)
                         : viewModel.timeText)
                        .font(.system(size: 56, weight: .light, design: .monospaced))
                        .accessibilityLabel("剩余时间 \(viewModel.timeText)")
                    HStack(spacing: DS.Spacing.m) {
                        Button(viewModel.isRunning ? "暂停" : "开始跟练") {
                            if viewModel.secondsLeft == 0 {
                                viewModel.start(course: course)
                            } else if viewModel.isRunning {
                                viewModel.pause()
                            } else {
                                viewModel.resume()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(DS.ColorToken.accent)
                        Button("结束") { viewModel.stop() }
                            .buttonStyle(.bordered)
                    }
                }
                .frame(maxWidth: .infinity)
                .dsCard()

                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    SectionHeader(title: "动作步骤")
                    ForEach(Array(course.steps.enumerated()), id: \.offset) { index, step in
                        HStack(spacing: DS.Spacing.m) {
                            Text("\(index + 1)")
                                .font(.headline.monospaced())
                                .foregroundStyle(index == viewModel.currentStep && viewModel.isRunning
                                                 ? DS.ColorToken.textPrimary
                                                 : DS.ColorToken.textSecondary)
                            Text(step)
                                .fontWeight(index == viewModel.currentStep && viewModel.isRunning ? .bold : .regular)
                            Spacer()
                        }
                        .padding(.vertical, DS.Spacing.xs)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("第\(index + 1)步，\(step)")
                    }
                }
            }
            .padding(DS.Spacing.m)
        }
        .navigationTitle(course.name)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { viewModel.stop() }
    }
}
