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
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var backendChart: String?
    @Published var backendChartItems: [(label: String, value: String, image: String?, reversed: Bool)] = []
    @Published var backendInterpretation: String?
    @Published var backendCached = false
    /// 道具结果（提交时传后端）：六爻爻值 / 选牌下标 / 报数。
    @Published var coinValues: [Int] = []
    @Published var pickedIndices: [Int] = []
    @Published var toolNumbers: [Int] = []

    /// 提交后端：排盘（确定性计算）+ AI 解读。调用方已做登录门控（未登录弹登录、不执行）。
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
        var trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // 测字只测一个字：输入框多打了也只取第一个。
        if school.id == "cezi" { trimmedName = String(trimmedName.prefix(1)) }
        if !trimmedName.isEmpty { input["name"] = trimmedName }
        let trimmedDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDetail.isEmpty { input["detail"] = trimmedDetail }
        // 六爻：摇铜钱道具优先，手动输入爻值兜底。
        if coinValues.count == 6 {
            input["coinValues"] = coinValues
        } else {
            let coins = coinText
                .split(whereSeparator: { !$0.isNumber })
                .compactMap { Int($0) }
                .filter { (6...9).contains($0) }
            if coins.count == 6 { input["coinValues"] = coins }
        }
        // 选牌/符文道具：用户亲手选的下标传后端排盘。
        if ["tarot", "lenormand", "runes", "oracle"].contains(school.id),
           !pickedIndices.isEmpty {
            input["pickedIndices"] = pickedIndices
        }
        // 报数道具：梅花两个数、小六壬三个数。
        if ["meihua", "xiaoliuren"].contains(school.id),
           !toolNumbers.isEmpty {
            input["numbers"] = toolNumbers
        }
        if school.id == "tarot" { input["spread"] = "three" }
        Task { @MainActor in
            defer { isLoading = false }
            do {
                let r = try await APIClient.shared.divination(school: school.id, input: input)
                backendChart = r.chart.displayText
                backendChartItems = r.chart.chartItems
                backendInterpretation = r.interpretation
                backendCached = r.cached
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? "出了点问题，再试一次。"
            }
        }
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
            // scaledToFill 溢出命中区会盖住上方内容：overlay + 不参与命中。
            Color.clear
                .frame(height: 190)
                .frame(maxWidth: .infinity)
                .overlay {
                    Image("mountain")
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .allowsHitTesting(false)
            LinearGradient(colors: [.clear, .black.opacity(0.55)],
                           startPoint: .center, endPoint: .bottom)
                .allowsHitTesting(false)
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
        .buttonStyle(.plain)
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
                            .buttonStyle(.plain)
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
                            .buttonStyle(.plain)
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
    @State private var showAIConsent = false
    /// 生日草稿：未登录时只存在本页状态里，不写 store 不落盘；
    /// 登录后编辑才同步回生日档案（store.profile）。
    @State private var draftProfile = BirthProfile()
    @State private var didInitDraft = false

    private var draftBinding: Binding<BirthProfile> {
        Binding(get: { draftProfile },
                set: { newValue in
                    draftProfile = newValue
                    if store.isLoggedIn { store.profile = newValue }
                })
    }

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
        .aiConsentAlert(isPresented: $showAIConsent) {
            viewModel.submitBackend(school: school, profile: draftProfile)
        }
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            if loggedIn {
                viewModel.errorMessage = nil
                // 登录前填的草稿登录后落进生日档案。
                store.profile = draftProfile
            }
        }
        .onAppear {
            if !didInitDraft {
                draftProfile = store.profile
                didInitDraft = true
            }
        }
    }

    private var needsBirth: Bool {
        ["bazi", "ziwei", "astrology", "numerology", "vedic",
         "indian-numerology", "kyusei", "maya", "celtic", "hepan"]
            .contains(school.id)
    }

    /// 道具未完成时的按钮提示；完成（或表单流派）返回 nil。
    private var toolHint: String? {
        switch school.id {
        case "liuyao":
            let manual = viewModel.coinText
                .split(whereSeparator: { !$0.isNumber })
                .compactMap { Int($0) }
                .filter { (6...9).contains($0) }
            if viewModel.coinValues.count == 6 || manual.count == 6 {
                return nil
            }
            return "先摇满六次铜钱（\(viewModel.coinValues.count)/6）"
        case "tarot", "lenormand":
            return viewModel.pickedIndices.count == 3
                ? nil : "先洗牌选满三张（\(viewModel.pickedIndices.count)/3）"
        case "oracle":
            return viewModel.pickedIndices.count == 2
                ? nil : "先洗牌选满两张（\(viewModel.pickedIndices.count)/2）"
        case "runes":
            return viewModel.pickedIndices.count == 3
                ? nil : "先选三枚符文石（\(viewModel.pickedIndices.count)/3）"
        case "meihua":
            return viewModel.toolNumbers.count == 2
                ? nil : "先报两个数（\(viewModel.toolNumbers.count)/2）"
        case "xiaoliuren":
            return viewModel.toolNumbers.count == 3
                ? nil : "先报三个数（\(viewModel.toolNumbers.count)/3）"
        case "cezi":
            return viewModel.name
                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "先写一个要测的字" : nil
        default:
            return nil
        }
    }

    @ViewBuilder
    private var schoolInputs: some View {
        VStack(alignment: .leading, spacing: 12) {
            if needsBirth {
                BirthdayPickerView(profile: draftBinding)
            }
            if ["xingming", "indian-numerology", "numerology"].contains(school.id) {
                inputField("要看的名字", text: $viewModel.name)
            }
            if school.id == "cezi" {
                CeziToolView(name: $viewModel.name)
            }
            if school.id == "fengshui" {
                inputField("房屋坐向与户型，如：坐北朝南，两室一厅",
                           text: $viewModel.detail)
            }
            // 道具流派：先动手（摇钱/选牌/报数），结果传后端排盘。
            if school.id == "liuyao" {
                CoinToolView(values: $viewModel.coinValues)
                DisclosureGroup {
                    inputField("手动爻值（6 个 6-9，如 7 8 7 9 8 7）",
                               text: $viewModel.coinText)
                        .keyboardType(.numbersAndPunctuation)
                        .padding(.top, 8)
                } label: {
                    Text("已有卦象？手动输入爻值")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                }
                .tint(DS.ColorToken.textPrimary)
                .dsCard()
            }
            if school.id == "tarot" {
                CardPickToolView(total: 78, pickCount: 3, kindName: "塔罗牌",
                                 positions: ["过去", "现在", "未来"],
                                 accent: Color(red: 0.20, green: 0.18, blue: 0.45),
                                 picked: $viewModel.pickedIndices)
            }
            if school.id == "lenormand" {
                CardPickToolView(total: 36, pickCount: 3, kindName: "雷诺曼牌",
                                 positions: ["过去", "现在", "未来"],
                                 accent: Color(red: 0.10, green: 0.42, blue: 0.42),
                                 picked: $viewModel.pickedIndices)
            }
            if school.id == "oracle" {
                CardPickToolView(total: 36, pickCount: 2, kindName: "神谕卡",
                                 positions: ["指引", "行动"],
                                 accent: Color(red: 0.42, green: 0.22, blue: 0.48),
                                 picked: $viewModel.pickedIndices)
            }
            if school.id == "runes" {
                RuneToolView(picked: $viewModel.pickedIndices)
            }
            if school.id == "meihua" {
                NumberToolView(labels: ["第一个数", "第二个数"],
                               hint: "心里想着要问的事，随口报两个数，凭第一感觉。",
                               numbers: $viewModel.toolNumbers)
            }
            if school.id == "xiaoliuren" {
                NumberToolView(labels: ["第一个数", "第二个数", "第三个数"],
                               hint: "随手报三个数，或点按计数；传统也可用农历月、日、时数。",
                               numbers: $viewModel.toolNumbers)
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
                .buttonStyle(.plain)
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
                // 道具没完成先提示完成道具（道具可先玩，不查登录）；
                // 完成后再走登录门控与 AI 授权，与原流程一致。
                if let hint = toolHint {
                    viewModel.errorMessage = hint
                    return
                }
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
                if AIConsent.granted {
                    viewModel.submitBackend(school: school, profile: draftProfile)
                } else {
                    showAIConsent = true
                }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isLoading {
                        ProgressView().tint(DS.ColorToken.onAccent)
                    }
                    Text(viewModel.isLoading ? "排盘中…"
                         : (toolHint ?? "卜一下 · 后端排盘解读"))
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

            if !viewModel.backendChartItems.isEmpty {
                ChartCardView(title: "盘面 · 后端排盘",
                              items: viewModel.backendChartItems)
            } else if let chart = viewModel.backendChart {
                VStack(alignment: .leading, spacing: 8) {
                    Text("盘面 · 后端排盘")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    AITextView(text: chart)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()
            }
            if let text = viewModel.backendInterpretation {
                VStack(alignment: .leading, spacing: 8) {
                    Text(viewModel.backendCached ? "解读 · 同盘复用" : "解读")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    AITextView(text: text)
                    AIDisclaimerFooter(text: text)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()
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
        ["【咕咕噜噜·\(school.name)】",
         viewModel.backendChart.map { "盘面：\n\($0)" },
         viewModel.backendInterpretation.map {
             "解读：\n\(AIMarkdown.plainText($0))"
         }]
            .compactMap { $0 }
            .joined(separator: "\n\n")
    }

}

/// 生日选择器：阳历模式 DatePicker 日期+时间滚轮，自动换算农历（含闰月）
/// 与时辰显示；农历模式年月日滚轮，闰月开关只在该年真有闰月时出现，
/// 时辰列表每项带时间段。输出 BirthProfile（useLunar/year/month/day/
/// isLeapMonth/hourBranch/birthplace），切历法时同一天自动换算不丢。
/// 初始化签名：BirthdayPickerView(profile: Binding<BirthProfile>)
struct BirthdayPickerView: View {
    @Binding var profile: BirthProfile
    /// 阳历模式的滚轮值（日期+时间）；农历模式切回来时由 profile 换算。
    @State private var solarDate: Date

    init(profile: Binding<BirthProfile>) {
        _profile = profile
        _solarDate = State(initialValue: Self.initialSolarDate(profile.wrappedValue))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("历法", selection: modeBinding) {
                Text("农历").tag(true)
                Text("阳历").tag(false)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("选择农历或阳历")

            if profile.useLunar {
                lunarWheels
                leapToggle
                hourRow
                if let text = lunarModeSummary {
                    summaryText(text)
                }
            } else {
                DatePicker("出生日期时间", selection: $solarDate,
                           in: solarRange,
                           displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("选择出生日期和时间")
                summaryText(solarModeSummary)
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
        .onAppear { syncOnAppear() }
        .onChange(of: solarDate) { _, newValue in
            // 阳历滚轮动了就回写 profile（含时辰）；农历模式下 solarDate
            // 只是切历法时的中转值，不回写，免得冲掉农历年月日。
            guard !profile.useLunar else { return }
            let cal = Calendar(identifier: .gregorian)
            let comps = cal.dateComponents([.year, .month, .day, .hour], from: newValue)
            profile.year = comps.year ?? profile.year
            profile.month = comps.month ?? profile.month
            profile.day = comps.day ?? profile.day
            profile.isLeapMonth = false
            profile.hourBranch = LunarCalendarMath.branchName(
                index: LunarCalendarMath.hourBranchIndex(forHour: comps.hour ?? 12))
        }
    }

    // MARK: 农历模式

    private var lunarWheels: some View {
        HStack(spacing: 0) {
            Picker("年", selection: lunarYearBinding) {
                ForEach(1900...2100, id: \.self) { year in
                    Text("\(year)年").tag(year)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("农历年")
            Picker("月", selection: lunarMonthBinding) {
                ForEach(1...12, id: \.self) { month in
                    Text(LunarCalendarMath.monthName(month)).tag(month)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("农历月")
            Picker("日", selection: $profile.day) {
                ForEach(1...daysInCurrentLunarMonth, id: \.self) { day in
                    Text(LunarCalendarMath.dayName(day)).tag(day)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("农历日")
        }
        .frame(height: 132)
        .clipped()
    }

    /// 闰月开关：该年真有闰月才出现，并标注闰几月；
    /// 打开即把月份切到闰月，关掉回到同名正月。
    @ViewBuilder
    private var leapToggle: some View {
        if let leapMonth = LunarCalendarMath.leapMonth(inLunarYear: profile.year) {
            VStack(alignment: .leading, spacing: 2) {
                Toggle("闰\(LunarCalendarMath.monthName(leapMonth))",
                       isOn: leapBinding(leapMonth: leapMonth))
                    .font(DS.FontToken.body)
                    .accessibilityLabel("是否闰\(LunarCalendarMath.monthName(leapMonth))")
                Text("这一年有闰\(LunarCalendarMath.monthName(leapMonth))，打开表示生日在闰月。")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
    }

    /// 时辰列表：每项显示时间段，如「辰时 7:00-9:00」。
    private var hourRow: some View {
        HStack {
            Text("时辰").font(DS.FontToken.body)
            Spacer()
            Picker("时辰", selection: $profile.hourBranch) {
                ForEach(0..<12, id: \.self) { index in
                    Text("\(LunarCalendarMath.branchName(index: index)) \(LunarCalendarMath.branchRangeText(index: index))")
                        .tag(LunarCalendarMath.branchName(index: index))
                }
            }
            .pickerStyle(.menu)
            .tint(DS.ColorToken.textPrimary)
            .accessibilityLabel("选择出生时辰")
        }
    }

    private func summaryText(_ text: String) -> some View {
        Text(text)
            .font(DS.FontToken.sub)
            .foregroundStyle(DS.ColorToken.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text)
    }

    /// 阳历模式摘要：换算出的农历（含闰月）+ 时辰，如
    /// 「农历二〇〇三年闰二月十二 · 辰时 7:00-9:00」。
    private var solarModeSummary: String {
        let lunar = LunarCalendarMath.lunarComponents(fromSolar: solarDate)
        let hour = Calendar(identifier: .gregorian).component(.hour, from: solarDate)
        let index = LunarCalendarMath.hourBranchIndex(forHour: hour)
        return "\(LunarCalendarMath.lunarText(year: lunar.year, month: lunar.month, day: lunar.day, isLeapMonth: lunar.isLeapMonth))"
            + " · \(LunarCalendarMath.branchName(index: index)) \(LunarCalendarMath.branchRangeText(index: index))"
    }

    /// 农历模式摘要：对应的阳历日期 + 时辰。
    private var lunarModeSummary: String? {
        guard let date = LunarCalendarMath.solarDate(
            lunarYear: profile.year, month: profile.month, day: profile.day,
            isLeapMonth: profile.isLeapMonth) else { return nil }
        let comps = Calendar(identifier: .gregorian)
            .dateComponents([.year, .month, .day], from: date)
        guard let year = comps.year, let month = comps.month, let day = comps.day
        else { return nil }
        let index = LunarCalendarMath.branchIndex(forName: profile.hourBranch)
        return "阳历\(year)年\(month)月\(day)日"
            + " · \(LunarCalendarMath.branchName(index: index)) \(LunarCalendarMath.branchRangeText(index: index))"
    }

    private var daysInCurrentLunarMonth: Int {
        max(LunarCalendarMath.daysInLunarMonth(year: profile.year,
                                              month: profile.month,
                                              isLeapMonth: profile.isLeapMonth), 1)
    }

    private var solarRange: ClosedRange<Date> {
        let cal = Calendar(identifier: .gregorian)
        let min = cal.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? Date()
        return min...Date()
    }

    // MARK: 绑定与换算

    /// 切历法：同一天换算过去，不重置成默认生日。
    private var modeBinding: Binding<Bool> {
        Binding(get: { profile.useLunar },
                set: { useLunar in
                    guard useLunar != profile.useLunar else { return }
                    if useLunar {
                        let lunar = LunarCalendarMath.lunarComponents(fromSolar: solarDate)
                        profile.useLunar = true
                        profile.year = lunar.year
                        profile.month = lunar.month
                        profile.day = lunar.day
                        profile.isLeapMonth = lunar.isLeapMonth
                        // hourBranch 已由阳历时间算好，不动。
                    } else {
                        let index = LunarCalendarMath.branchIndex(forName: profile.hourBranch)
                        if let date = LunarCalendarMath.solarDate(
                            lunarYear: profile.year, month: profile.month,
                            day: profile.day, isLeapMonth: profile.isLeapMonth,
                            hour: LunarCalendarMath.branchMidHour(index: index)) {
                            solarDate = date
                        }
                        let comps = Calendar(identifier: .gregorian)
                            .dateComponents([.year, .month, .day], from: solarDate)
                        profile.useLunar = false
                        profile.year = comps.year ?? profile.year
                        profile.month = comps.month ?? profile.month
                        profile.day = comps.day ?? profile.day
                        profile.isLeapMonth = false
                    }
                })
    }

    private var lunarYearBinding: Binding<Int> {
        Binding(get: { profile.year },
                set: { profile.year = $0; normalizeLunar() })
    }

    private var lunarMonthBinding: Binding<Int> {
        Binding(get: { profile.month },
                set: { profile.month = $0; normalizeLunar() })
    }

    private func leapBinding(leapMonth: Int) -> Binding<Bool> {
        Binding(get: { profile.isLeapMonth && profile.month == leapMonth },
                set: { isOn in
                    if isOn {
                        profile.month = leapMonth
                        profile.isLeapMonth = true
                    } else {
                        profile.isLeapMonth = false
                    }
                    clampLunarDay()
                })
    }

    /// 年/月变了以后：闰月标记只在真闰月上成立，日不超当月天数。
    private func normalizeLunar() {
        guard profile.useLunar else { return }
        if profile.isLeapMonth,
           LunarCalendarMath.leapMonth(inLunarYear: profile.year) != profile.month {
            profile.isLeapMonth = false
        }
        clampLunarDay()
    }

    private func clampLunarDay() {
        let maxDay = daysInCurrentLunarMonth
        if profile.day > maxDay { profile.day = maxDay }
        if profile.day < 1 { profile.day = 1 }
    }

    private func syncOnAppear() {
        // 旧数据时辰名规范化（如只存了地支字）；已规范就不写，
        // 免得每次出现都触发档案保存/同步。
        let normalizedBranch = LunarCalendarMath.branchName(
            index: LunarCalendarMath.branchIndex(forName: profile.hourBranch))
        if profile.hourBranch != normalizedBranch {
            profile.hourBranch = normalizedBranch
        }
        normalizeLunar()
        // 外部 profile 变了（如档案页改完回来）且与滚轮不一致时才重置滚轮，
        // 不冲掉用户刚选的分钟。
        let expected = Self.initialSolarDate(profile)
        let cal = Calendar(identifier: .gregorian)
        if !cal.isDate(solarDate, inSameDayAs: expected) {
            solarDate = expected
        }
        if solarDate > Date() { solarDate = Date() }
    }

    private static func initialSolarDate(_ profile: BirthProfile) -> Date {
        let index = LunarCalendarMath.branchIndex(forName: profile.hourBranch)
        let hour = LunarCalendarMath.branchMidHour(index: index)
        if profile.useLunar,
           let date = LunarCalendarMath.solarDate(
               lunarYear: profile.year, month: profile.month, day: profile.day,
               isLeapMonth: profile.isLeapMonth, hour: hour) {
            return date
        }
        let cal = Calendar(identifier: .gregorian)
        return cal.date(from: DateComponents(year: profile.year, month: profile.month,
                                             day: profile.day, hour: hour)) ?? Date()
    }
}

/// 兼容旧引用（Profile 生日档案等）：新代码用 BirthdayPickerView。
typealias BirthInputView = BirthdayPickerView

/// 农历换算：Foundation Chinese calendar 为准。
/// 中国历的 era/year 是 60 年一循环，农历年号用已知日期校准
/// （2000-02-05 = 农历 2000 年正月初一），不写死纪元常数；
/// 闰月与每月天数靠从正月初一逐日扫描回读，不依赖 ICU 构造闰月日期。
/// 只在主线程（View）调用，缓存不加锁。
enum LunarCalendarMath {
    private static var scannedYears: Set<Int> = []
    private static var leapMonthByYear: [Int: Int] = [:]   // -1 = 该年无闰月
    private static var daysByMonth: [String: Int] = [:]    // "年-月-闰0/1" -> 天数

    private static var chinese: Calendar {
        var cal = Calendar(identifier: .chinese)
        cal.timeZone = .current
        return cal
    }

    private static var gregorian: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal
    }

    /// (era-1)*60+year 与农历年号的差，用已知正月初一校准。
    private static let cycleOffset: Int = {
        let cal = gregorian
        let reference = cal.date(from: DateComponents(year: 2000, month: 2, day: 5, hour: 12))
            ?? Date()
        let comps = chinese.dateComponents([.era, .year], from: reference)
        return ((comps.era ?? 1) - 1) * 60 + (comps.year ?? 1) - 2000
    }()

    /// 阳历日期 -> 农历年月日（含是否闰月）。
    static func lunarComponents(fromSolar date: Date)
        -> (year: Int, month: Int, day: Int, isLeapMonth: Bool) {
        let comps = chinese.dateComponents([.era, .year, .month, .day, .isLeapMonth],
                                           from: date)
        let year = ((comps.era ?? 1) - 1) * 60 + (comps.year ?? 1) - cycleOffset
        return (year, comps.month ?? 1, comps.day ?? 1, comps.isLeapMonth ?? false)
    }

    /// 农历年月日 -> 阳历日期；闰月标记与该年真闰月对不上时按正月算，
    /// 日超当月天数返回 nil（选择器已钳制，正常不会走到）。
    static func solarDate(lunarYear: Int, month: Int, day: Int, isLeapMonth: Bool,
                          hour: Int = 12, minute: Int = 0) -> Date? {
        let leapMonth = leapMonth(inLunarYear: lunarYear)
        let effectiveLeap = isLeapMonth && leapMonth == month
        guard day >= 1,
              day <= daysInLunarMonth(year: lunarYear, month: month,
                                      isLeapMonth: effectiveLeap),
              let newYear = chineseNewYear(lunarYear) else { return nil }
        var offset = day - 1
        if month > 1 {
            for m in 1..<month {
                offset += daysInLunarMonth(year: lunarYear, month: m, isLeapMonth: false)
                if leapMonth == m {
                    offset += daysInLunarMonth(year: lunarYear, month: m, isLeapMonth: true)
                }
            }
        }
        if effectiveLeap {
            offset += daysInLunarMonth(year: lunarYear, month: month, isLeapMonth: false)
        }
        guard let noon = gregorian.date(byAdding: .day, value: offset, to: newYear)
        else { return nil }
        let back = lunarComponents(fromSolar: noon)
        guard back.year == lunarYear, back.month == month, back.day == day,
              back.isLeapMonth == effectiveLeap else { return nil }
        if hour == 12 && minute == 0 { return noon }
        return gregorian.date(bySettingHour: hour, minute: minute, second: 0, of: noon)
    }

    /// 该农历年闰几月；无闰月返回 nil。
    static func leapMonth(inLunarYear year: Int) -> Int? {
        scanYear(year)
        let value = leapMonthByYear[year] ?? -1
        return value > 0 ? value : nil
    }

    /// 农历某月天数（29 或 30）；不存在的闰月返回 0。
    static func daysInLunarMonth(year: Int, month: Int, isLeapMonth: Bool) -> Int {
        scanYear(year)
        return daysByMonth["\(year)-\(month)-\(isLeapMonth ? 1 : 0)"] ?? 0
    }

    private static func chineseNewYear(_ lunarYear: Int) -> Date? {
        let total = lunarYear + cycleOffset
        let era = (total - 1) / 60 + 1
        var comps = DateComponents()
        comps.calendar = chinese
        comps.timeZone = .current
        comps.era = era
        comps.year = total - (era - 1) * 60
        comps.month = 1
        comps.day = 1
        comps.isLeapMonth = false
        comps.hour = 12
        guard let date = chinese.date(from: comps) else { return nil }
        let back = lunarComponents(fromSolar: date)
        guard back.year == lunarYear, back.month == 1, back.day == 1,
              !back.isLeapMonth else { return nil }
        return date
    }

    /// 从正月初一逐日扫完整年，记录闰月与每月天数（结果缓存）。
    private static func scanYear(_ lunarYear: Int) {
        guard !scannedYears.contains(lunarYear) else { return }
        scannedYears.insert(lunarYear)
        leapMonthByYear[lunarYear] = -1
        guard var cursor = chineseNewYear(lunarYear) else { return }
        for _ in 0..<400 {
            let comps = lunarComponents(fromSolar: cursor)
            if comps.year != lunarYear { break }
            if comps.isLeapMonth { leapMonthByYear[lunarYear] = comps.month }
            daysByMonth["\(lunarYear)-\(comps.month)-\(comps.isLeapMonth ? 1 : 0)",
                        default: 0] += 1
            guard let next = gregorian.date(byAdding: .day, value: 1, to: cursor)
            else { break }
            cursor = next
        }
    }

    // MARK: 文案

    static func monthName(_ month: Int) -> String {
        let names = ["正月", "二月", "三月", "四月", "五月", "六月",
                     "七月", "八月", "九月", "十月", "冬月", "腊月"]
        return names[min(max(month, 1), 12) - 1]
    }

    static func dayName(_ day: Int) -> String {
        let digits = ["一", "二", "三", "四", "五", "六", "七", "八", "九"]
        switch day {
        case 1...10: return "初" + (day == 10 ? "十" : digits[day - 1])
        case 11...19: return "十" + digits[day - 11]
        case 20: return "二十"
        case 21...29: return "廿" + digits[day - 21]
        case 30: return "三十"
        default: return "\(day)日"
        }
    }

    /// 如「农历二〇〇三年闰二月十二」。
    static func lunarText(year: Int, month: Int, day: Int, isLeapMonth: Bool) -> String {
        let digits: [Character: String] = ["0": "〇", "1": "一", "2": "二", "3": "三",
                                           "4": "四", "5": "五", "6": "六", "7": "七",
                                           "8": "八", "9": "九"]
        let yearText = String(year).map { digits[$0] ?? String($0) }.joined()
        return "农历\(yearText)年\(isLeapMonth ? "闰" : "")\(monthName(month))\(dayName(day))"
    }

    // MARK: 时辰

    /// 小时 -> 时辰序号（0=子时 … 11=亥时）；23 点起算子时。
    static func hourBranchIndex(forHour hour: Int) -> Int {
        ((hour + 1) / 2) % 12
    }

    static func branchName(index: Int) -> String {
        Calc.branches[min(max(index, 0), 11)] + "时"
    }

    /// 时辰时间段，如辰时「7:00-9:00」、子时「23:00-1:00」。
    static func branchRangeText(index: Int) -> String {
        let start = (23 + min(max(index, 0), 11) * 2) % 24
        return "\(start):00-\((start + 2) % 24):00"
    }

    /// 时辰中间的整点（农历切阳历时给滚轮一个落点），如辰时 8 点。
    static func branchMidHour(index: Int) -> Int {
        (23 + min(max(index, 0), 11) * 2 + 1) % 24
    }

    /// 时辰名（「辰时」或旧数据「辰」）-> 序号；认不出按未时。
    static func branchIndex(forName name: String) -> Int {
        Calc.branches.firstIndex { name.hasPrefix($0) } ?? 7
    }
}

// MARK: - 玩法详情（原功能保留）

struct CompatibilityView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var otherName = ""
    /// 自己的生日草稿：未登录只存本页，登录后编辑同步生日档案；
    /// 不默用默认档案算合盘，用户看得见自己填的是什么。
    @State private var own = BirthProfile()
    @State private var didInitOwn = false
    @State private var other = BirthProfile()

    private var ownBinding: Binding<BirthProfile> {
        Binding(get: { own },
                set: { newValue in
                    own = newValue
                    if store.isLoggedIn { store.profile = newValue }
                })
    }
    @State private var loading = false
    @State private var chart: String?
    @State private var chartItems: [(label: String, value: String, image: String?, reversed: Bool)] = []
    @State private var interpretation: String?
    @State private var error: String?
    @State private var showLogin = false
    @State private var showAIConsent = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("你俩今天怎么样").font(DS.FontToken.title)
                    TextField("对方昵称（选填）", text: $otherName)
                        .font(DS.FontToken.body).padding(.horizontal, 14).frame(height: 48)
                        .background(Color.primary.opacity(0.04),
                                    in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                    Text("你的生日").font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    BirthdayPickerView(profile: ownBinding)
                    Text("对方生日").font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    BirthdayPickerView(profile: $other)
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
                if !chartItems.isEmpty {
                    ChartCardView(title: "盘面 · 后端排盘", items: chartItems)
                } else if let chart {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("盘面 · 后端排盘").font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        AITextView(text: chart)
                    }.frame(maxWidth: .infinity, alignment: .leading).dsCard()
                }
                if let interpretation {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("解读").font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        AITextView(text: interpretation)
                        AIDisclaimerFooter(text: interpretation)
                    }.frame(maxWidth: .infinity, alignment: .leading).dsCard()
                }
            }.padding(.horizontal, DS.Spacing.page).padding(.top, 8).padding(.bottom, 36)
        }.background(DS.ColorToken.background)
        .navigationTitle("合盘").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) { LoginView().environmentObject(store) }
        .aiConsentAlert(isPresented: $showAIConsent) { doSubmit() }
        .onAppear {
            if !didInitOwn {
                own = store.profile
                didInitOwn = true
            }
        }
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            if loggedIn { store.profile = own }
        }
    }

    private func submit() {
        guard store.isLoggedIn else { showLogin = true; return }
        if AIConsent.granted { doSubmit() } else { showAIConsent = true }
    }

    private func doSubmit() {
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
            "birth": birthDict(own),
            "partner": birthDict(other),
            "relation": "恋人",
        ]
        Task { @MainActor in
            defer { loading = false }
            do {
                let r = try await APIClient.shared.divination(school: "hepan", input: input)
                chart = r.chart.displayText
                chartItems = r.chart.chartItems
                interpretation = r.interpretation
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
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            // 登录后重拉，拿到自己的站队（myChoice）。
            if loggedIn { Task { await load() } }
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
    @State private var showAIConsent = false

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
                        AITextView(text: result)
                        AIDisclaimerFooter(text: result)
                    }.frame(maxWidth: .infinity, alignment: .leading).dsCard().riseIn(1)
                }
            }.padding(.horizontal, DS.Spacing.page).padding(.top, 8).padding(.bottom, 36)
        }.background(DS.ColorToken.background)
        .navigationTitle("解梦").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) { LoginView().environmentObject(store) }
        .aiConsentAlert(isPresented: $showAIConsent) { doSubmit() }
    }

    private func submit() {
        let text = dream.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { error = "先写下梦，再解。"; return }
        guard store.isLoggedIn else { showLogin = true; return }
        if AIConsent.granted { doSubmit() } else { showAIConsent = true }
    }

    private func doSubmit() {
        let text = dream.trimmingCharacters(in: .whitespacesAndNewlines)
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
/// 未登录不显示好运数字、不本地累加，点锦鲤/登录引导弹登录。
struct LuckView: View {
    @EnvironmentObject private var store: BubuStore
    @State private var bubbles: [Bubble] = []
    @State private var fishScale: CGFloat = 1
    @State private var showLogin = false
    @State private var message: String?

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
                .accessibilityHint(store.isLoggedIn ? "每点一次好运加一" : "登录后才能攒好运")
            }
            if store.isLoggedIn {
                Text("好运值 \(store.luck)")
                    .font(.system(size: 20, weight: .bold))
                    .contentTransition(.numericText())
                    .accessibilityLabel("当前好运值 \(store.luck)")
                Text("摸一下，好运多一点。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            } else {
                Button {
                    showLogin = true
                } label: {
                    Text("登录后攒好运")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 24)
                        .frame(height: 46)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("登录后攒好运")
                Text("好运跟着账号走，换手机也不丢。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            if let message {
                Text(message)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .accessibilityLabel("提示：\(message)")
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(DS.ColorToken.background)
        .navigationTitle("攒好运")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) {
            LoginView().environmentObject(store)
        }
    }

    private func tapLuck() {
        guard store.isLoggedIn else {
            showLogin = true
            return
        }
        message = nil
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
            store.luck += 1
            fishScale = 0.92
        }
        // 服务端值为准；失败回滚本地乐观 +1，不留假好运。
        Task { @MainActor in
            do {
                let value = try await APIClient.shared.tapLuck()
                if value != store.luck { store.luck = value }
            } catch {
                store.luck = max(store.luck - 1, 0)
                message = (error as? LocalizedError)?.errorDescription
                    ?? "好运没攒上，网络好了再摸。"
                if (error as? APIClient.APIError) == .unauthorized {
                    store.refreshLoginState()
                    showLogin = true
                }
            }
        }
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


// MARK: - 道具：六爻摇铜钱（自绘铜钱，真随机，结果传后端）

struct CoinToolView: View {
    @Binding var values: [Int]
    /// true = 字面，false = 背面。
    @State private var faces: [Bool] = [true, true, true]
    @State private var flipping = false
    @State private var flipAngle: Double = 0

    private let yaoNames = ["初爻", "二爻", "三爻", "四爻", "五爻", "上爻"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("摇铜钱").font(DS.FontToken.title)
                Spacer()
                Text(values.count == 6 ? "六爻已成" : "已摇 \(values.count)/6")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Text("心里想着要问的事，摇六次，每次成一爻，自下而上。")
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
            HStack(spacing: 18) {
                ForEach(0..<3, id: \.self) { index in
                    CoinView(faceUp: faces[index])
                        .rotation3DEffect(.degrees(flipAngle),
                                          axis: (x: 1, y: 0, z: 0))
                        .animation(.easeInOut(duration: 0.45)
                            .delay(Double(index) * 0.07), value: flipAngle)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            VStack(spacing: 7) {
                ForEach(Array((0..<6).reversed()), id: \.self) { index in
                    yaoRow(index)
                }
            }
            HStack(spacing: 12) {
                Button { roll() } label: {
                    Text(values.count == 6 ? "已摇满六次"
                         : (flipping ? "铜钱翻着…" : "摇一次"))
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                        .opacity(values.count == 6 || flipping ? 0.45 : 1)
                }
                .buttonStyle(PressableStyle())
                .disabled(values.count == 6 || flipping)
                .accessibilityLabel("摇一次铜钱")
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        values = []
                    }
                } label: {
                    Text("重摇")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 84, height: 48)
                        .background(DS.ColorToken.card, in: Capsule())
                        .overlay(Capsule()
                            .stroke(DS.ColorToken.separator, lineWidth: 1))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                }
                .buttonStyle(PressableStyle())
                .disabled(values.isEmpty || flipping)
                .accessibilityLabel("清空重摇")
            }
            if values.count == 6 {
                Text("六爻已成，点下方「卜一下」看卦。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
        .dsCard()
    }

    private func roll() {
        guard values.count < 6, !flipping else { return }
        flipping = true
        let newFaces = (0..<3).map { _ in Bool.random() }
        flipAngle += 180
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            faces = newFaces
            flipAngle += 180
            try? await Task.sleep(nanoseconds: 550_000_000)
            // 背为阳：三背老阳 9、两背少阴 8、一背少阳 7、三字老阴 6。
            let backs = newFaces.filter { !$0 }.count
            var next = values
            if next.count < 6 { next.append(6 + backs) }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                values = next
            }
            flipping = false
        }
    }

    private func yaoRow(_ index: Int) -> some View {
        let value: Int? = index < values.count ? values[index] : nil
        return HStack(spacing: 12) {
            Text(yaoNames[index])
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .frame(width: 32, alignment: .leading)
            yaoLine(value: value)
            Spacer()
            Text(yaoMark(value))
                .font(DS.FontToken.caption)
                .foregroundStyle(value == 6 || value == 9
                                 ? DS.ColorToken.brandRed
                                 : DS.ColorToken.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(yaoNames[index]) \(yaoMark(value))")
    }

    @ViewBuilder
    private func yaoLine(value: Int?) -> some View {
        if let value {
            if value == 7 || value == 9 {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.primary)
                    .frame(width: 120, height: 8)
            } else {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.primary)
                        .frame(width: 54, height: 8)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.primary)
                        .frame(width: 54, height: 8)
                }
            }
        } else {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.primary.opacity(0.10))
                .frame(width: 120, height: 8)
        }
    }

    private func yaoMark(_ value: Int?) -> String {
        switch value {
        case 9: return "○ 老阳"
        case 6: return "× 老阴"
        case 7: return "少阳"
        case 8: return "少阴"
        default: return "待摇"
        }
    }
}

/// 自绘铜钱：圆形方孔，字面「卜天卜地」、背面月纹，不用任何现成图。
struct CoinView: View {
    let faceUp: Bool

    private let dark = Color(red: 0.45, green: 0.32, blue: 0.10)

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(
                    colors: [Color(red: 0.92, green: 0.76, blue: 0.42),
                             Color(red: 0.78, green: 0.58, blue: 0.26)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().stroke(Color(red: 0.62, green: 0.45, blue: 0.18),
                            lineWidth: 2)
            Circle().stroke(Color(red: 0.62, green: 0.45, blue: 0.18)
                .opacity(0.55), lineWidth: 1)
                .padding(6)
            if faceUp {
                VStack(spacing: 26) {
                    coinChar("卜")
                    coinChar("卜")
                }
                HStack(spacing: 34) {
                    coinChar("天")
                    coinChar("地")
                }
            } else {
                Image(systemName: "moon.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(dark)
                    .offset(y: -21)
                Circle().fill(dark).frame(width: 5, height: 5)
                    .offset(x: -23)
                Circle().fill(dark).frame(width: 5, height: 5)
                    .offset(x: 23)
                Circle().fill(dark).frame(width: 5, height: 5)
                    .offset(y: 23)
            }
            RoundedRectangle(cornerRadius: 2)
                .fill(DS.ColorToken.card)
                .frame(width: 18, height: 18)
                .overlay(RoundedRectangle(cornerRadius: 2)
                    .stroke(dark, lineWidth: 1.5))
        }
        .frame(width: 76, height: 76)
        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        .accessibilityLabel(faceUp ? "铜钱字面" : "铜钱背面")
    }

    private func coinChar(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .bold, design: .serif))
            .foregroundStyle(dark)
    }
}


// MARK: - 道具：洗牌选牌（塔罗 / 雷诺曼 / 神谕卡，自绘牌背）

/// 洗牌动画 -> 牌背阵（塔罗 78 张横滑叠扇，36 张网格）-> 点选指定张数
/// -> 翻出占位牌面（真实牌名以结果盘面为准，前端不编牌名）。
/// picked 是用户亲手选的牌下标（0..<total），提交传后端 pickedIndices。
struct CardPickToolView: View {
    let total: Int
    let pickCount: Int
    let kindName: String
    let positions: [String]
    let accent: Color
    @Binding var picked: [Int]
    /// 洗牌后的牌序：阵上第 cell 张对应牌下标 order[cell]。
    @State private var order: [Int]
    @State private var shuffled: Bool
    @State private var shuffling = false
    @State private var shufflePhase = 0
    @State private var revealed: Bool

    init(total: Int, pickCount: Int, kindName: String,
         positions: [String], accent: Color, picked: Binding<[Int]>) {
        self.total = total
        self.pickCount = pickCount
        self.kindName = kindName
        self.positions = positions
        self.accent = accent
        _picked = picked
        _order = State(initialValue: Array(0..<total))
        _shuffled = State(initialValue: !picked.wrappedValue.isEmpty)
        _revealed = State(initialValue: picked.wrappedValue.count >= pickCount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("洗牌选牌").font(DS.FontToken.title)
                Spacer()
                Text("已选 \(picked.count)/\(pickCount)")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Text(hintText)
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if shuffled {
                slotsRow
                cardField
                HStack(spacing: 12) {
                    toolButton("重新洗牌") {
                        withAnimation(.spring(response: 0.4,
                                              dampingFraction: 0.85)) {
                            shuffled = false
                        }
                        shuffle()
                    }
                    toolButton("重选") {
                        withAnimation(.spring(response: 0.4,
                                              dampingFraction: 0.85)) {
                            picked = []
                            revealed = false
                        }
                    }
                }
            } else {
                deckView
                Button { shuffle() } label: {
                    Text(shuffling ? "洗牌中…" : "洗牌")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(DS.ColorToken.onAccent)
                        .opacity(shuffling ? 0.45 : 1)
                }
                .buttonStyle(PressableStyle())
                .disabled(shuffling)
                .accessibilityLabel("洗牌")
            }
        }
        .dsCard()
    }

    private var hintText: String {
        if !shuffled {
            return "心里想着要问的事，先洗牌，再凭感觉抽\(pickCount)张\(kindName)。"
        }
        if revealed {
            return "选好了。点「卜一下」，牌面会在下方盘面翻开。"
        }
        if picked.count == pickCount {
            return "选好了。"
        }
        return total > 40
            ? "横滑牌扇，凭感觉点选\(pickCount)张（已选 \(picked.count)/\(pickCount)），再点一次可取消。"
            : "凭感觉点选\(pickCount)张（已选 \(picked.count)/\(pickCount)），再点一次可取消。"
    }

    /// 洗牌前的牌堆：三张牌背错开，洗牌时抖动散开。
    private var deckView: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                CardBackView(accent: accent)
                    .frame(width: 74, height: 110)
                    .rotationEffect(.degrees(deckRotation(index)))
                    .offset(x: deckOffset(index), y: shuffling ? -4 : 0)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 132)
        .accessibilityHidden(true)
    }

    private func deckRotation(_ index: Int) -> Double {
        let base = [-10.0, 0.0, 10.0][index]
        guard shuffling else { return base }
        return base + ((shufflePhase + index) % 2 == 0 ? -9 : 9)
    }

    private func deckOffset(_ index: Int) -> CGFloat {
        let bases: [CGFloat] = [-26, 0, 26]
        let base = bases[index]
        guard shuffling else { return base }
        return base + ((shufflePhase + index) % 2 == 0 ? -14 : 14)
    }

    /// 已选牌位：选满后翻出占位牌面 + 位置名。
    private var slotsRow: some View {
        HStack(spacing: 14) {
            ForEach(0..<pickCount, id: \.self) { index in
                VStack(spacing: 6) {
                    slotCard(index)
                        .frame(width: 68, height: 102)
                        .rotation3DEffect(
                            .degrees(revealed && index < picked.count
                                     ? 360 : 0),
                            axis: (x: 0, y: 1, z: 0))
                        .animation(.easeInOut(duration: 0.6)
                            .delay(Double(index) * 0.15), value: revealed)
                    Text(index < positions.count ? positions[index] : "")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func slotCard(_ index: Int) -> some View {
        if index < picked.count {
            if revealed {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(
                            colors: [accent.opacity(0.16),
                                     DS.ColorToken.card],
                            startPoint: .top, endPoint: .bottom))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(accent.opacity(0.5), lineWidth: 1)
                    VStack(spacing: 6) {
                        // 不是按钮，别用手点图标假装可点；翻牌靠下方「卜一下」。
                        Image(systemName: "sparkles")
                            .font(.system(size: 22))
                            .foregroundStyle(accent)
                        Text("卜一下翻开")
                            .font(.system(size: 10))
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                }
            } else {
                CardBackView(accent: accent, selected: true)
            }
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(DS.ColorToken.separator,
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .overlay(
                    Text("\(index + 1)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DS.ColorToken.textSecondary))
        }
    }

    /// 牌阵：78 张横滑叠扇（选中上浮），36 张网格。
    @ViewBuilder
    private var cardField: some View {
        if total > 40 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: -30) {
                    ForEach(0..<total, id: \.self) { cell in
                        cardCell(deckIndex: order[cell])
                            .frame(width: 56, height: 84)
                            .offset(y: picked.contains(order[cell]) ? -12 : 0)
                            .zIndex(picked.contains(order[cell])
                                    ? 100 : Double(cell))
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 18)
                .padding(.bottom, 6)
            }
        } else {
            LazyVGrid(columns: Array(
                repeating: GridItem(.flexible(), spacing: 8), count: 6),
                      spacing: 8) {
                ForEach(0..<total, id: \.self) { cell in
                    cardCell(deckIndex: order[cell])
                        .frame(height: 68)
                        .offset(y: picked.contains(order[cell]) ? -5 : 0)
                }
            }
            .padding(.top, 4)
        }
    }

    private func cardCell(deckIndex: Int) -> some View {
        let pickOrder = picked.firstIndex(of: deckIndex)
        return Button {
            toggle(deckIndex: deckIndex)
        } label: {
            ZStack(alignment: .topTrailing) {
                CardBackView(accent: accent, selected: pickOrder != nil)
                if let pickOrder {
                    Text("\(pickOrder + 1)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(DS.ColorToken.brandRed, in: Circle())
                        .offset(x: 6, y: -6)
                }
            }
            // 整张牌都是按钮命中区：牌背图层不参与命中（防 scaledToFill
            // 溢出盖住邻牌），命中形状由这里明确给出，否则点击穿透。
            .contentShape(RoundedRectangle(cornerRadius: 8,
                                           style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(pickOrder != nil
                            ? "第\(pickOrder! + 1)张已选牌，再点取消"
                            : "一张牌背，点选")
    }

    private func toolButton(_ title: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(DS.ColorToken.card, in: Capsule())
                .overlay(Capsule().stroke(DS.ColorToken.separator,
                                          lineWidth: 1))
                .foregroundStyle(DS.ColorToken.textPrimary)
        }
        .buttonStyle(PressableStyle())
        .disabled(shuffling)
    }

    private func shuffle() {
        guard !shuffling else { return }
        shuffling = true
        revealed = false
        picked = []
        Task { @MainActor in
            for _ in 0..<7 {
                withAnimation(.spring(response: 0.22,
                                      dampingFraction: 0.55)) {
                    shufflePhase += 1
                }
                try? await Task.sleep(nanoseconds: 130_000_000)
            }
            order = Array(0..<total).shuffled()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                shuffled = true
            }
            shuffling = false
        }
    }

    private func toggle(deckIndex: Int) {
        guard !revealed else { return }
        var next = picked
        if let position = next.firstIndex(of: deckIndex) {
            next.remove(at: position)
        } else if next.count < pickCount {
            next.append(deckIndex)
        } else {
            return
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            picked = next
        }
        if next.count == pickCount {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                // 期间用户改选了就不翻。
                if picked.count == pickCount {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        revealed = true
                    }
                }
            }
        }
    }
}

/// 牌背：自绘菱格纹 + 金框「卜」字图案图（R2 media/cards/back.jpg），
/// 加载失败回退渐变 + 内框 + 「卜」字。
/// 命中：只有图片层不参与命中（scaledToFill 溢出不得盖住邻牌）；
/// 容器本身可命中并给出明确命中形状——牌背是选牌 Button 的标签，
/// 整张牌 allowsHitTesting(false) 会让点击穿透、选不了牌（build 18 实测）。
struct CardBackView: View {
    let accent: Color
    var selected: Bool = false

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                AsyncImage(
                    url: URL(string: "https://snaptiksave.pro/media/file/media/cards/back.jpg"),
                    transaction: Transaction(animation: .easeInOut(duration: 0.2))
                ) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(LinearGradient(colors: [accent, accent.opacity(0.72)],
                                                     startPoint: .topLeading,
                                                     endPoint: .bottomTrailing))
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color.white.opacity(0.55), lineWidth: 1)
                                .padding(4)
                            Text("卜")
                                .font(.system(size: 17, weight: .bold, design: .serif))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(DS.ColorToken.brandRed,
                        lineWidth: selected ? 2.5 : 0)
                .allowsHitTesting(false))
            .shadow(color: .black.opacity(0.10), radius: 3, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 8,
                                           style: .continuous))
    }
}


// MARK: - 道具：卢恩符文石（自绘石形 + 符文字符）

struct RuneToolView: View {
    @Binding var picked: [Int]

    /// 老弗萨克 24 符文，下标即传后端的 pickedIndices。
    private let runes = ["ᚠ", "ᚢ", "ᚦ", "ᚨ", "ᚱ", "ᚲ", "ᚷ", "ᚹ",
                         "ᚺ", "ᚾ", "ᛁ", "ᛃ", "ᛇ", "ᛈ", "ᛉ", "ᛊ",
                         "ᛏ", "ᛒ", "ᛖ", "ᛗ", "ᛚ", "ᛜ", "ᛞ", "ᛟ"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("选符文石").font(DS.FontToken.title)
                Spacer()
                Text("已选 \(picked.count)/3")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Text("心里想着要问的事，凭感觉点选三枚符文石，再点一次可取消。")
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
            LazyVGrid(columns: Array(
                repeating: GridItem(.flexible(), spacing: 10), count: 6),
                      spacing: 10) {
                ForEach(0..<runes.count, id: \.self) { index in
                    runeStone(index)
                }
            }
            .padding(.top, 2)
            if !picked.isEmpty {
                Button {
                    withAnimation(.spring(response: 0.4,
                                          dampingFraction: 0.85)) {
                        picked = []
                    }
                } label: {
                    Text("重选")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(DS.ColorToken.card, in: Capsule())
                        .overlay(Capsule()
                            .stroke(DS.ColorToken.separator, lineWidth: 1))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                }
                .buttonStyle(PressableStyle())
            }
            if picked.count == 3 {
                Text("三枚已选好，点下方「卜一下」看解读。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
        .dsCard()
    }

    private func runeStone(_ index: Int) -> some View {
        let pickOrder = picked.firstIndex(of: index)
        let selected = pickOrder != nil
        return Button {
            toggle(index)
        } label: {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.62, green: 0.60, blue: 0.58),
                                     Color(red: 0.42, green: 0.41, blue: 0.40)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing))
                        .rotationEffect(.degrees(
                            Double((index % 5) - 2) * 2.5))
                    Text(runes[index])
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(selected
                                         ? Color(red: 1.0, green: 0.85, blue: 0.45)
                                         : .white.opacity(0.92))
                }
                .frame(height: 54)
                .overlay(RoundedRectangle(cornerRadius: 16,
                                          style: .continuous)
                    .stroke(DS.ColorToken.brandRed,
                            lineWidth: selected ? 2.5 : 0))
                .shadow(color: .black.opacity(0.12), radius: 3, y: 2)
                if let pickOrder {
                    Text("\(pickOrder + 1)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(DS.ColorToken.brandRed, in: Circle())
                        .offset(x: 6, y: -6)
                }
            }
            .offset(y: selected ? -5 : 0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(selected
                            ? "第\(pickOrder! + 1)枚已选符文石，再点取消"
                            : "一枚符文石，点选")
    }

    private func toggle(_ index: Int) {
        var next = picked
        if let position = next.firstIndex(of: index) {
            next.remove(at: position)
        } else if next.count < 3 {
            next.append(index)
        } else {
            return
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            picked = next
        }
    }
}

// MARK: - 道具：测字手写画布

/// 米字格手写 + 大字输入。手写不做识别（不假识别），以输入的字为准提交。
struct CeziToolView: View {
    @Binding var name: String
    @State private var strokes: [[CGPoint]] = []
    @State private var current: [CGPoint] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("写一个字").font(DS.FontToken.title)
                Spacer()
                Button("清空画布") {
                    strokes = []
                    current = []
                }
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .disabled(strokes.isEmpty && current.isEmpty)
            }
            canvas
            TextField("在这里输入这个字", text: $name)
                .font(.system(size: 30, weight: .semibold, design: .serif))
                .multilineTextAlignment(.center)
                .frame(height: 64)
                .background(Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                 style: .continuous))
                .submitLabel(.done)
                .accessibilityLabel("输入要测的字")
            Text("在框里随手写，再把这个字输入下面——手写不做识别，以输入为准。")
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .dsCard()
    }

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DS.Radius.small,
                             style: .continuous)
                .fill(Color.primary.opacity(0.03))
            GeometryReader { geo in
                Path { path in
                    let w = geo.size.width
                    let h = geo.size.height
                    path.move(to: CGPoint(x: w / 2, y: 0))
                    path.addLine(to: CGPoint(x: w / 2, y: h))
                    path.move(to: CGPoint(x: 0, y: h / 2))
                    path.addLine(to: CGPoint(x: w, y: h / 2))
                    path.move(to: CGPoint(x: 0, y: 0))
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.move(to: CGPoint(x: w, y: 0))
                    path.addLine(to: CGPoint(x: 0, y: h))
                }
                .stroke(Color.primary.opacity(0.12),
                        style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
            }
            ForEach(Array(strokes.enumerated()), id: \.offset) { _, stroke in
                strokePath(stroke)
            }
            strokePath(current)
        }
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.small,
                                    style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.small,
                                  style: .continuous)
            .stroke(DS.ColorToken.separator, lineWidth: 1))
        // 高优先级手势：在画布上写字不带动页面滚动。
        .highPriorityGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    current.append(value.location)
                }
                .onEnded { _ in
                    if !current.isEmpty {
                        strokes.append(current)
                        current = []
                    }
                })
        .accessibilityLabel("手写画布，在这里写要测的字")
    }

    private func strokePath(_ points: [CGPoint]) -> some View {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            if points.count == 1 {
                path.addLine(to: CGPoint(x: first.x + 0.1, y: first.y + 0.1))
            }
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
        }
        .stroke(Color.primary,
                style: StrokeStyle(lineWidth: 5, lineCap: .round,
                                   lineJoin: .round))
    }
}

// MARK: - 道具：报数（梅花两个数 / 小六壬三个数）

/// 数字输入 + 点按计数器，结果传后端 numbers。
struct NumberToolView: View {
    let labels: [String]
    let hint: String
    @Binding var numbers: [Int]
    @State private var texts: [String]

    init(labels: [String], hint: String, numbers: Binding<[Int]>) {
        self.labels = labels
        self.hint = hint
        _numbers = numbers
        var initial = numbers.wrappedValue.map(String.init)
        while initial.count < labels.count { initial.append("") }
        _texts = State(initialValue: Array(initial.prefix(labels.count)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("报数").font(DS.FontToken.title)
                Spacer()
                Text("已报 \(min(numbers.count, labels.count))/\(labels.count)")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Text(hint)
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                HStack(spacing: 12) {
                    Text(label)
                        .font(DS.FontToken.body)
                        .frame(width: 76, alignment: .leading)
                    counterButton("minus", label: "\(label)减一") {
                        adjust(index, by: -1)
                    }
                    TextField("数字", text: textBinding(index))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 20, weight: .semibold))
                        .frame(height: 48)
                        .background(Color.primary.opacity(0.04),
                                    in: RoundedRectangle(
                                        cornerRadius: DS.Radius.small,
                                        style: .continuous))
                        .accessibilityLabel(label)
                    counterButton("plus", label: "\(label)加一") {
                        adjust(index, by: 1)
                    }
                }
            }
            Text("点 + − 一下一下数，或直接输入数字。")
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .dsCard()
    }

    private func counterButton(_ icon: String, label: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(Color.primary.opacity(0.05), in: Circle())
                .foregroundStyle(DS.ColorToken.textPrimary)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    private func textBinding(_ index: Int) -> Binding<String> {
        Binding(get: { texts[index] },
                set: { newValue in
                    texts[index] = String(
                        newValue.filter { $0.isNumber }.prefix(6))
                    sync()
                })
    }

    private func adjust(_ index: Int, by delta: Int) {
        let current = Int(texts[index]) ?? 0
        let next = max(current + delta, 0)
        texts[index] = next == 0 ? "" : String(next)
        sync()
    }

    /// 只把填好的正整数同步出去；没填满时提交按钮会提示先报满。
    private func sync() {
        numbers = texts.compactMap { Int($0) }.filter { $0 > 0 }
    }
}
