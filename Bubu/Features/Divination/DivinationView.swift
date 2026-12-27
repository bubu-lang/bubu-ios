import SwiftUI
import UIKit

/// 占卜页（招牌页）：山水头卡 / 合盘·擂台·解梦·择日·攒好运 / 21派分组列表。
/// 搜索、情绪色块、热门计划在发现页（DiscoverView）。
@MainActor
final class DivinationViewModel: ObservableObject {
    @Published var question: String = ""
    @Published var name: String = ""
    @Published var detail: String = ""
    @Published var coinText: String = ""
    @Published var tarotDraws: [Calc.TarotDraw] = []
    @Published var pillars: (year: String, month: String, day: String, hour: String)?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var backendChart: String?
    @Published var backendInterpretation: String?
    @Published var backendCached = false

    /// 提交后端：排盘（确定性计算）+ AI 解读。未登录/失败时给出可读提示，本地结果保留。
    func submitBackend(school: School, profile: BirthProfile) {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        let hourIndex = Calc.branches.firstIndex {
            profile.hourBranch.hasPrefix($0)
        } ?? 7
        let birth: [String: Any] = profile.useLunar
            ? ["calendar": "lunar",
               "lunarYear": profile.year,
               "lunarMonth": profile.month,
               "lunarDay": profile.day,
               "lunarLeap": profile.isLeapMonth,
               "hourBranch": hourIndex,
               "city": profile.birthplace]
            : ["calendar": "solar",
               "date": String(format: "%04d-%02d-%02d",
                              profile.year, profile.month, profile.day),
               "hourBranch": hourIndex,
               "city": profile.birthplace]
        var input: [String: Any] = [
            "question": question.trimmingCharacters(in: .whitespacesAndNewlines),
            "birth": birth,
        ]
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty { input["name"] = trimmedName }
        let trimmedDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDetail.isEmpty { input["detail"] = trimmedDetail }
        let coins = coinText
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
            .filter { (6...9).contains($0) }
        if coins.count == 6 { input["coinValues"] = coins }
        if school.id == "tarot" { input["spread"] = "three" }
        Task { @MainActor in
            defer { isLoading = false }
            do {
                let r = try await APIClient.shared.divination(school: school.id, input: input)
                backendChart = r.chart.displayText
                backendInterpretation = r.interpretation
                backendCached = r.cached
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? "出了点问题，再试一次。"
            }
        }
    }

    func drawTarot() {
        tarotDraws = Calc.drawTarot(question: question)
    }

    /// 本地八字示例（离线兜底）；后端排盘解读走 submitBackend。
    func calcBazi(profile: BirthProfile) {
        let cal = Calendar(identifier: .gregorian)
        let date = cal.date(from: DateComponents(year: profile.year, month: profile.month, day: profile.day)) ?? Date()
        let hourIndex = Calc.branches.firstIndex { profile.hourBranch.hasPrefix($0) } ?? 7
        pillars = Calc.fourPillars(solar: date, hourBranchIndex: hourIndex)
    }
}


struct DivinationView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text(String(localized: "tab.divination"))
                        .font(DS.FontToken.pageTitle)
                        .riseIn(0)
                    heroCard.riseIn(1)
                    playSection.riseIn(2)
                    schoolsSection.riseIn(3)
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    /// 山水头卡：招牌页的门面。
    private var heroCard: some View {
        ZStack(alignment: .bottomLeading) {
            Image("mountain")
                .resizable()
                .scaledToFill()
                .frame(height: 190)
                .frame(maxWidth: .infinity)
                .clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.55)],
                           startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text("21派真排盘")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(.white.opacity(0.85))
                Text("心里没底，卜一下")
                    .font(.system(size: 24, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                Text("八字 · 紫微 · 塔罗 · 占星 · 奇门…")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(20)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("占卜，21派真排盘，心里没底卜一下")
    }

    // MARK: 玩法入口

    private var playSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "玩法")
                .padding(.bottom, 2)
            playRow(icon: "heart.circle", title: "朋友合盘",
                    subtitle: "测测你们今天合不合") { CompatibilityView() }
            playDivider
            playRow(icon: "flag", title: "今日擂台",
                    subtitle: "站队投票，明天开奖") { ArenaView() }
            playDivider
            playRow(icon: "moon.stars", title: "解梦",
                    subtitle: "昨晚梦见什么") { DreamView() }
            playDivider
            playRow(icon: "calendar.badge.clock", title: "择日",
                    subtitle: "搬家结婚开业挑日子") { DatePickView() }
            playDivider
            playRow(icon: "fish", title: "攒好运",
                    subtitle: "摸锦鲤，好运+1") { LuckView() }
        }
        .dsCard()
    }

    private var playDivider: some View {
        Divider()
            .overlay(DS.ColorToken.separator)
            .padding(.leading, 52)
    }

    private func playRow<Destination: View>(icon: String, title: String, subtitle: String,
                                            @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17))
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .foregroundStyle(DS.ColorToken.textPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text(subtitle)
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
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(title)，\(subtitle)")
    }

    // MARK: 21派分组列表

    private var schoolsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
            ForEach(SeedData.regions, id: \.self) { region in
                let schools = SeedData.schools.filter { $0.region == region }
                if !schools.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader(title: region)
                            .padding(.bottom, 2)
                        ForEach(Array(schools.enumerated()), id: \.element.id) { index, school in
                            NavigationLink {
                                SchoolDetailView(school: school)
                            } label: {
                                schoolRow(school)
                            }
                            .buttonStyle(PressableStyle())
                            if index < schools.count - 1 {
                                Divider()
                                    .overlay(DS.ColorToken.separator)
                                    .padding(.leading, 52)
                            }
                        }
                    }
                    .dsCard()
                }
            }
        }
    }

    private func schoolRow(_ school: School) -> some View {
        HStack(spacing: 14) {
            Text(String(school.name.prefix(1)))
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .frame(width: 38, height: 38)
                .background(Color.primary.opacity(0.05), in: Circle())
                .foregroundStyle(DS.ColorToken.textPrimary)
            VStack(alignment: .leading, spacing: 2) {
                Text(school.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text(school.tagline)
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
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(school.name)，\(school.tagline)")
    }
}

struct SchoolListView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                ForEach(SeedData.regions, id: \.self) { region in
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader(title: region)
                            .padding(.bottom, 2)
                        ForEach(Array(SeedData.schools.filter { $0.region == region }
                            .enumerated()), id: \.element.id) { index, school in
                            NavigationLink {
                                SchoolDetailView(school: school)
                            } label: {
                                HStack(spacing: 14) {
                                    Text(String(school.name.prefix(1)))
                                        .font(.system(size: 15, weight: .semibold, design: .serif))
                                        .frame(width: 38, height: 38)
                                        .background(Color.primary.opacity(0.05), in: Circle())
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(school.name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(DS.ColorToken.textPrimary)
                                        Text(school.tagline)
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
                            .buttonStyle(PressableStyle())
                            if index < SeedData.schools.filter({ $0.region == region }).count - 1 {
                                Divider()
                                    .overlay(DS.ColorToken.separator)
                                    .padding(.leading, 52)
                            }
                        }
                    }
                    .dsCard()
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("21派")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 流派详情（原功能保留）

struct SchoolDetailView: View {
    let school: School
    @EnvironmentObject private var store: BubuStore
    @StateObject private var viewModel = DivinationViewModel()
    @State private var showLogin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(school.name)
                        .font(.system(size: 26, weight: .bold, design: .serif))
                    Text(school.tagline)
                        .font(DS.FontToken.body)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text("需要：\(school.inputHint)")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .riseIn(0)

                schoolInputs.riseIn(1)

                backendSection.riseIn(2)

                if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundStyle(.red)
                        .accessibilityLabel("错误：\(error)")
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(school.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) {
            LoginView().environmentObject(store)
        }
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            if loggedIn { viewModel.errorMessage = nil }
        }
    }

    private var needsBirth: Bool {
        ["bazi", "ziwei", "astrology", "numerology", "vedic",
         "indian-numerology", "kyusei", "maya", "celtic", "hepan"]
            .contains(school.id)
    }

    @ViewBuilder
    private var schoolInputs: some View {
        VStack(alignment: .leading, spacing: 12) {
            if needsBirth {
                BirthInputView(profile: $store.profile)
            }
            if ["xingming", "indian-numerology", "numerology"].contains(school.id) {
                inputField("要看的名字", text: $viewModel.name)
            }
            if school.id == "cezi" {
                inputField("随手写一个字", text: $viewModel.name)
            }
            if school.id == "fengshui" {
                inputField("房屋坐向与户型，如：坐北朝南，两室一厅",
                           text: $viewModel.detail)
            }
            if school.id == "liuyao" {
                inputField("手动摇卦爻值（选填，6 个 6-9，如 7 8 7 9 8 7）",
                           text: $viewModel.coinText)
                    .keyboardType(.numbersAndPunctuation)
            }
            if school.id == "hepan" {
                NavigationLink {
                    CompatibilityView()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("去填对方生日合盘")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.ColorToken.textPrimary)
                            Text("合盘要两个人的生日，单独一页填。")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                    .padding(16)
                    .background(DS.ColorToken.card,
                                in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                                     style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    private func inputField(_ prompt: String,
                            text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .font(DS.FontToken.body)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(DS.ColorToken.card,
                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                             style: .continuous))
            .submitLabel(.done)
            .accessibilityLabel(prompt)
    }

    /// 后端排盘+解读：所有流派统一入口。
    private var backendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if school.id != "hepan" {
                TextField("心中所问之事（可空）", text: $viewModel.question)
                    .font(DS.FontToken.body)
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(DS.ColorToken.card,
                                in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                    .accessibilityLabel("心中所问之事")
            }
            if school.id != "hepan" {
            Button {
                guard store.isLoggedIn else {
                    showLogin = true
                    return
                }
                if ["xingming", "cezi"].contains(school.id),
                   viewModel.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    viewModel.errorMessage = school.id == "cezi"
                        ? "先写一个要测的字。" : "先填要看的名字。"
                    return
                }
                viewModel.submitBackend(school: school, profile: store.profile)
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isLoading {
                        ProgressView().tint(DS.ColorToken.onAccent)
                    }
                    Text(viewModel.isLoading ? "排盘中…" : "卜一下 · 后端排盘解读")
                        .font(.system(size: 15, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Color.primary, in: Capsule())
                .foregroundStyle(DS.ColorToken.onAccent)
            }
            .buttonStyle(PressableStyle())
            .disabled(viewModel.isLoading)
            .accessibilityLabel("提交后端排盘解读")
            }

            if let chart = viewModel.backendChart {
                VStack(alignment: .leading, spacing: 8) {
                    Text("盘面 · 后端排盘")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(chart)
                        .font(.system(size: 14, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()
                .accessibilityElement(children: .combine)
            }
            if let text = viewModel.backendInterpretation {
                VStack(alignment: .leading, spacing: 8) {
                    Text(viewModel.backendCached ? "解读 · 同盘复用" : "解读")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(text)
                        .font(DS.FontToken.body)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()
                .accessibilityElement(children: .combine)
            }
            if viewModel.backendChart != nil || viewModel.backendInterpretation != nil {
                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = resultText
                        viewModel.errorMessage = "已复制盘面和解读。"
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(DS.ColorToken.card, in: Capsule())
                            .overlay(Capsule().stroke(DS.ColorToken.separator, lineWidth: 1))
                    }
                    .buttonStyle(PressableStyle())
                    ShareLink(item: resultText) {
                        Label("分享", systemImage: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(DS.ColorToken.card, in: Capsule())
                            .overlay(Capsule().stroke(DS.ColorToken.separator, lineWidth: 1))
                    }
                    .buttonStyle(PressableStyle())
                }
                .foregroundStyle(DS.ColorToken.textPrimary)
            }
        }
    }

    private var resultText: String {
        ["【卜卜·\(school.name)】",
         viewModel.backendChart.map { "盘面：\n\($0)" },
         viewModel.backendInterpretation.map { "解读：\n\($0)" }]
            .compactMap { $0 }
            .joined(separator: "\n\n")
    }

    private var tarotSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("心中所问之事（可空）", text: $viewModel.question)
                .font(DS.FontToken.body)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(DS.ColorToken.card,
                            in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                .accessibilityLabel("心中所问之事")
            Button {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                    viewModel.drawTarot()
                }
            } label: {
                Text("抽三张牌")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.primary, in: Capsule())
                    .foregroundStyle(DS.ColorToken.onAccent)
            }
            .buttonStyle(PressableStyle())

            if viewModel.tarotDraws.isEmpty {
                EmptyStateView(icon: "rectangle.stack",
                               title: "还没抽牌",
                               message: "同问同日结果不变，明天再来。")
                    .dsCard()
            } else {
                ForEach(Array(viewModel.tarotDraws.enumerated()), id: \.element.id) { index, draw in
                    HStack {
                        Text(draw.position)
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Spacer()
                        Text(draw.card + (draw.reversed ? " · 逆位" : " · 正位"))
                            .font(.system(size: 17, weight: .semibold, design: .serif))
                    }
                    .dsCard()
                    .riseIn(index)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var baziSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            BirthInputView(profile: $store.profile)
            Button {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                    viewModel.calcBazi(profile: store.profile)
                }
            } label: {
                Text("排盘")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.primary, in: Capsule())
                    .foregroundStyle(DS.ColorToken.onAccent)
            }
            .buttonStyle(PressableStyle())

            if let p = viewModel.pillars {
                VStack(alignment: .leading, spacing: 8) {
                    Text("盘面 · 本地排盘")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    HStack(spacing: 0) {
                        ForEach(Array([("年柱", p.year), ("月柱", p.month),
                                       ("日柱", p.day), ("时柱", p.hour)].enumerated()),
                                id: \.offset) { _, pair in
                            VStack(spacing: 4) {
                                Text(pair.0)
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(DS.ColorToken.textSecondary)
                                Text(pair.1)
                                    .font(.system(size: 20, weight: .bold, design: .serif))
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    Text("节气交界按近似日；农历转阳历与精确交节时刻走后端。")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .dsCard()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// 生日输入：中国流派默认农历，可切阳历，支持闰月与十二时辰。
struct BirthInputView: View {
    @Binding var profile: BirthProfile
    private let hourBranches = Calc.branches.map { $0 + "时" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("历法", selection: $profile.useLunar) {
                Text("农历").tag(true)
                Text("阳历").tag(false)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("选择农历或阳历")

            Stepper("年 \(profile.year)", value: $profile.year, in: 1900...2100)
                .font(DS.FontToken.body)
            HStack {
                Stepper("月 \(profile.month)", value: $profile.month, in: 1...12)
                    .font(DS.FontToken.body)
                if profile.useLunar {
                    Toggle("闰月", isOn: $profile.isLeapMonth)
                        .font(DS.FontToken.body)
                        .accessibilityLabel("是否闰月")
                }
            }
            Stepper("日 \(profile.day)", value: $profile.day, in: 1...31)
                .font(DS.FontToken.body)
            HStack {
                Text("时辰").font(DS.FontToken.body)
                Spacer()
                Picker("时辰", selection: $profile.hourBranch) {
                    ForEach(hourBranches, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(DS.ColorToken.textPrimary)
                .accessibilityLabel("选择出生时辰")
            }
            TextField("出生地（选填）", text: $profile.birthplace)
                .font(DS.FontToken.body)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                .accessibilityLabel("出生地，选填")
        }
        .dsCard()
    }
}

// MARK: - 玩法详情（原功能保留）

struct CompatibilityView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var otherName = ""
    @State private var other = BirthProfile()
    @State private var loading = false
    @State private var chart: String?
    @State private var interpretation: String?
    @State private var error: String?
    @State private var showLogin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("你俩今天怎么样").font(DS.FontToken.title)
                    TextField("对方昵称（选填）", text: $otherName)
                        .font(DS.FontToken.body).padding(.horizontal, 14).frame(height: 48)
                        .background(Color.primary.opacity(0.04),
                                    in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                    Text("对方生日（农历）").font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    BirthInputView(profile: $other)
                    Button { submit() } label: {
                        HStack(spacing: 8) {
                            if loading { ProgressView().tint(DS.ColorToken.onAccent) }
                            Text(loading ? "合盘中…" : "卜一下 · 合盘")
                                .font(.system(size: 15, weight: .semibold))
                        }.frame(maxWidth: .infinity).frame(height: 50)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                    }.buttonStyle(PressableStyle()).disabled(loading)
                }.dsCard().riseIn(0)
                if let error { Text(error).foregroundStyle(.red).font(DS.FontToken.sub) }
                if let chart {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("盘面 · 后端排盘").font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Text(chart).font(.system(size: 14, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).dsCard()
                }
                if let interpretation {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("解读").font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Text(interpretation).font(DS.FontToken.body).lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).dsCard()
                }
            }.padding(.horizontal, DS.Spacing.page).padding(.top, 8).padding(.bottom, 36)
        }.background(DS.ColorToken.background)
        .navigationTitle("合盘").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) { LoginView().environmentObject(store) }
    }

    private func submit() {
        guard store.isLoggedIn else { showLogin = true; return }
        loading = true; error = nil
        func birthDict(_ pr: BirthProfile) -> [String: Any] {
            let hourIdx = Calc.branches.firstIndex { pr.hourBranch.hasPrefix($0) } ?? 7
            if pr.useLunar {
                return ["calendar": "lunar", "lunarYear": pr.year, "lunarMonth": pr.month,
                        "lunarDay": pr.day, "lunarLeap": pr.isLeapMonth, "hourBranch": hourIdx]
            }
            return ["calendar": "solar",
                    "date": String(format: "%04d-%02d-%02d", pr.year, pr.month, pr.day),
                    "hourBranch": hourIdx]
        }
        let input: [String: Any] = [
            "question": otherName.isEmpty ? "合盘" : "与\(otherName)合盘",
            "birth": birthDict(store.profile),
            "partner": birthDict(other),
            "relation": "恋人",
        ]
        Task { @MainActor in
            defer { loading = false }
            do {
                let r = try await APIClient.shared.divination(school: "hepan", input: input)
                chart = r.chart.displayText; interpretation = r.interpretation
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "出了点问题，再试一次。"
            }
        }
    }
}

/// 今日擂台：接 /battles 真列表 + 真票数，投票走 voteBattle；
/// 未登录先引导登录；没开擂显示真实空状态，不编造选项。
struct ArenaView: View {
    var focusBattleId: String? = nil
    @EnvironmentObject private var store: BubuStore
    @State private var battles: [APIClient.Battle] = []
    @State private var loaded = false
    @State private var loadFailed = false
    @State private var votedChoice: [String: String] = [:]  // battleId -> 已站队选项
    @State private var votingBattleId: String?
    @State private var message: String?
    @State private var showLogin = false

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                if !loaded {
                    LoadingView(message: "擂台加载中…")
                        .dsCard()
                        .riseIn(0)
                } else if loadFailed {
                    EmptyStateView(icon: "wifi.slash",
                                   title: "擂台没拉到",
                                   message: "网络不通或服务器开小差，稍后再试。",
                                   actionTitle: "重试") {
                        Task { await load() }
                    }
                    .dsCard()
                    .riseIn(0)
                } else if battles.isEmpty {
                    EmptyStateView(icon: "flag",
                                   title: "擂台还没开",
                                   message: "开擂后这里能站队投票，明天开奖。")
                        .dsCard()
                        .riseIn(0)
                } else {
                    ForEach(Array(battles.enumerated()), id: \.element.id) { index, battle in
                        battleCard(battle)
                            .id(battle.id)
                            .riseIn(index)
                    }
                }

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
        .navigationTitle("擂台")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load()
            if let focusBattleId {
                try? await Task.sleep(nanoseconds: 250_000_000)
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(focusBattleId, anchor: .top)
                }
            }
        }
        }
        .sheet(isPresented: $showLogin) {
            LoginView()
                .environmentObject(store)
        }
    }

    private func load() async {
        do {
            battles = try await APIClient.shared.battles()
            for battle in battles {
                if let choice = battle.myChoice {
                    votedChoice[battle.id] = choice
                }
            }
            loadFailed = false
        } catch {
            if battles.isEmpty { loadFailed = true }
        }
        loaded = true
    }

    private func battleCard(_ battle: APIClient.Battle) -> some View {
        let total = battle.options.reduce(0) { $0 + battle.voteCount($1) }
        let revealed = !(battle.answer ?? "").isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: battle.question)
                .padding(.bottom, 2)
            if revealed, let answer = battle.answer {
                Text("已开奖：\(answer)")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.brandRed)
                    .padding(.bottom, 4)
            }
            ForEach(Array(battle.options.enumerated()), id: \.offset) { index, option in
                let count = battle.voteCount(option)
                Button {
                    vote(battle: battle, option: option)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(option)
                                .font(DS.FontToken.body)
                                .foregroundStyle(DS.ColorToken.textPrimary)
                            Spacer()
                            Text("\(count) 票")
                                .font(DS.FontToken.sub)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                            if votedChoice[battle.id] == option {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(DS.ColorToken.brandRed)
                            }
                        }
                        if total > 0 {
                            ProgressBar(fraction: Double(count) / Double(total))
                        }
                    }
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .disabled(revealed || votingBattleId == battle.id
                          || votedChoice[battle.id] != nil)
                .accessibilityLabel("站队\(option)，\(count)票\(votedChoice[battle.id] == option ? "，已站队" : "")")
                if index < battle.options.count - 1 {
                    Divider().overlay(DS.ColorToken.separator)
                }
            }
            if let choice = votedChoice[battle.id], !revealed {
                Text("已站\(choice)，明天开奖。站队后不能改。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .padding(.top, 8)
            }
        }
        .dsCard()
    }

    private func vote(battle: APIClient.Battle, option: String) {
        guard store.isLoggedIn else {
            message = "先登录再站队。"
            showLogin = true
            return
        }
        guard votingBattleId == nil else { return }
        votingBattleId = battle.id
        message = nil
        Task { @MainActor in
            defer { votingBattleId = nil }
            do {
                try await APIClient.shared.voteBattle(id: battle.id, choice: option)
                votedChoice[battle.id] = option
                // 投票后重拉真票数。
                if let fetched = try? await APIClient.shared.battles() {
                    battles = fetched
                    for battle in fetched {
                        if let choice = battle.myChoice {
                            votedChoice[battle.id] = choice
                        }
                    }
                }
            } catch {
                message = (error as? LocalizedError)?.errorDescription
                    ?? "投票没成功，再试一次。"
            }
        }
    }
}

struct DreamView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var dream = ""
    @State private var result: String?
    @State private var loading = false
    @State private var error: String?
    @State private var showLogin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("昨晚梦见什么").font(DS.FontToken.title)
                    TextEditor(text: $dream).font(DS.FontToken.body)
                        .frame(minHeight: 110).scrollContentBackground(.hidden).padding(8)
                        .background(Color.primary.opacity(0.04),
                                    in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                        .accessibilityLabel("输入梦境")
                    Button { submit() } label: {
                        HStack(spacing: 8) {
                            if loading { ProgressView().tint(DS.ColorToken.onAccent) }
                            Text(loading ? "解梦中…" : "解梦")
                                .font(.system(size: 15, weight: .semibold))
                        }.frame(maxWidth: .infinity).frame(height: 50)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                    }.buttonStyle(PressableStyle()).disabled(loading)
                }.dsCard().riseIn(0)
                if let error { Text(error).foregroundStyle(.red).font(DS.FontToken.sub) }
                if let result {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("解读").font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Text(result).font(DS.FontToken.body).lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).dsCard().riseIn(1)
                }
            }.padding(.horizontal, DS.Spacing.page).padding(.top, 8).padding(.bottom, 36)
        }.background(DS.ColorToken.background)
        .navigationTitle("解梦").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) { LoginView().environmentObject(store) }
    }

    private func submit() {
        let text = dream.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { error = "先写下梦，再解。"; return }
        guard store.isLoggedIn else { showLogin = true; return }
        loading = true; error = nil
        Task { @MainActor in
            defer { loading = false }
            do { result = try await APIClient.shared.dream(text) }
            catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "出了点问题，再试一次。"
            }
        }
    }
}

struct DatePickView: View {
    @State private var purpose = "搬家"
    private let purposes = ["搬家", "结婚", "开业", "提车", "出行"]
    @State private var days: [APIClient.DatePickDay] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("挑个好日子").font(DS.FontToken.title)
                    HStack(spacing: 8) {
                        ForEach(purposes, id: \.self) { item in
                            FilterPill(text: item, selected: purpose == item) {
                                purpose = item
                                Task { await load() }
                            }
                        }
                    }
                    Text("按建除十二神挑未来 60 天，排在前面的更合宜。")
                        .font(DS.FontToken.sub).foregroundStyle(DS.ColorToken.textSecondary)
                }.dsCard().riseIn(0)
                if loading {
                    LoadingView(message: "挑日子中…").dsCard()
                } else if let error {
                    EmptyStateView(icon: "wifi.slash", title: "没拉到", message: error,
                                   actionTitle: "重试") { Task { await load() } }.dsCard()
                } else if !days.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(days.enumerated()), id: \.offset) { index, d in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .frame(width: 26, height: 26)
                                    .background(index == 0 ? DS.ColorToken.brandRed
                                                : Color.primary.opacity(0.05),
                                                in: Circle())
                                    .foregroundStyle(index == 0 ? .white : DS.ColorToken.textSecondary)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(d.date)\(d.lunar.map { " · \($0)" } ?? "")")
                                        .font(DS.FontToken.body)
                                    Text([d.jianchu, d.reason].compactMap { $0 }
                                            .filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(DS.FontToken.sub)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                if let score = d.score {
                                    Text("\(score)分").font(DS.FontToken.sub)
                                        .foregroundStyle(DS.ColorToken.brandRed)
                                }
                            }.padding(.vertical, 11)
                            if index < days.count - 1 {
                                Divider().overlay(DS.ColorToken.separator).padding(.leading, 38)
                            }
                        }
                    }.dsCard().riseIn(1)
                }
            }.padding(.horizontal, DS.Spacing.page).padding(.top, 8).padding(.bottom, 36)
        }.background(DS.ColorToken.background)
        .navigationTitle("择日").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        loading = true; error = nil
        do { days = try await APIClient.shared.datePick(purpose: purpose) }
        catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "网络不通，稍后再试。"
        }
        loading = false
    }
}

/// 攒好运：摸锦鲤，好运+1，气泡上浮。
struct LuckView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var bubbles: [Bubble] = []
    @State private var fishScale: CGFloat = 1

    struct Bubble: Identifiable {
        let id = UUID()
        let x: CGFloat
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                ForEach(bubbles) { bubble in
                    Text("好运+1")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(DS.ColorToken.brandRed)
                        .offset(x: bubble.x, y: -110)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Button {
                    tapLuck()
                } label: {
                    Text("🐟")
                        .font(.system(size: 84))
                        .frame(width: 190, height: 190)
                        .background(DS.ColorToken.card, in: Circle())
                        .shadow(color: .black.opacity(0.06), radius: 16, y: 4)
                        .scaleEffect(fishScale)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("摸锦鲤，攒好运")
                .accessibilityHint("每点一次好运加一")
            }
            Text("好运值 \(store.luck)")
                .font(.system(size: 20, weight: .bold))
                .contentTransition(.numericText())
                .accessibilityLabel("当前好运值 \(store.luck)")
            Text("摸一下，好运多一点。")
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(DS.ColorToken.background)
        .navigationTitle("攒好运")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tapLuck() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
            store.luck += 1
            fishScale = 0.92
        }
        store.syncLuckTap()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.5).delay(0.08)) {
            fishScale = 1
        }
        let bubble = Bubble(x: CGFloat.random(in: -70...70))
        withAnimation(.easeOut(duration: 0.25)) { bubbles.append(bubble) }
        Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            withAnimation(.easeIn(duration: 0.3)) {
                bubbles.removeAll { $0.id == bubble.id }
            }
        }
    }
}
