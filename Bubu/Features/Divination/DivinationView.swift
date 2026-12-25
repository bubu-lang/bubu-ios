import SwiftUI

@MainActor
final class DivinationViewModel: ObservableObject {
    @Published var question: String = ""
    @Published var tarotDraws: [Calc.TarotDraw] = []
    @Published var pillars: (year: String, month: String, day: String, hour: String)?
    @Published var isLoading = false
    @Published var errorMessage: String?

    func drawTarot() {
        tarotDraws = Calc.drawTarot(question: question)
    }

    /// 本地八字示例；正式版调 APIClient.reading(kind: "八字")。
    func calcBazi(profile: BirthProfile) {
        let cal = Calendar(identifier: .gregorian)
        // 农历转阳历正式版走后端/历法库；此处示例按阳历日期排盘并标注。
        let date = cal.date(from: DateComponents(year: profile.year, month: profile.month, day: profile.day)) ?? Date()
        let hourIndex = Calc.branches.firstIndex { profile.hourBranch.hasPrefix($0) } ?? 7
        pillars = Calc.fourPillars(solar: date, hourBranchIndex: hourIndex)
    }
}

struct DivinationView: View {
    @EnvironmentObject private var store: BubuStore
    @StateObject private var viewModel = DivinationViewModel()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink("合盘互测") { CompatibilityView() }
                    NavigationLink("擂台站队") { ArenaView() }
                    NavigationLink("解梦") { DreamView() }
                    NavigationLink("择日") { DatePickView() }
                } header: {
                    Text("玩法")
                }

                ForEach(SeedData.regions, id: \.self) { region in
                    Section(region) {
                        ForEach(SeedData.schools.filter { $0.region == region }) { school in
                            NavigationLink {
                                SchoolDetailView(school: school)
                            } label: {
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(school.name).font(.headline)
                                    Text(school.tagline)
                                        .font(DS.FontToken.caption)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                }
                            }
                            .accessibilityLabel("\(school.name)，\(school.tagline)")
                        }
                    }
                }
            }
            .navigationTitle("占卜")
        }
    }
}

struct SchoolDetailView: View {
    let school: School
    @EnvironmentObject private var store: BubuStore
    @StateObject private var viewModel = DivinationViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text(school.name).font(DS.FontToken.display)
                    Text(school.tagline).foregroundStyle(DS.ColorToken.textSecondary)
                    Text("需要：\(school.inputHint)")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }

                if school.id == "tarot" {
                    tarotSection
                } else if school.id == "bazi" {
                    baziSection
                } else {
                    EmptyStateView(icon: "sparkles",
                                   title: "后端排盘接入中",
                                   message: "这一派的盘面由后端确定性计算，解读只照盘面。接入正式后端后这里直接出盘。")
                }

                if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundStyle(.red)
                        .accessibilityLabel("错误：\(error)")
                }
            }
            .padding(DS.Spacing.m)
        }
        .navigationTitle(school.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var tarotSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            TextField("心中所问之事（可空）", text: $viewModel.question)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("心中所问之事")
            Button("抽三张牌") { viewModel.drawTarot() }
                .buttonStyle(.borderedProminent)
                .tint(DS.ColorToken.accent)
            if viewModel.tarotDraws.isEmpty {
                EmptyStateView(icon: "rectangle.stack", title: "还没抽牌", message: "同问同日结果不变，明天再来。")
            } else {
                ForEach(viewModel.tarotDraws) { draw in
                    HStack {
                        Text(draw.position).foregroundStyle(DS.ColorToken.textSecondary)
                        Spacer()
                        Text(draw.card + (draw.reversed ? "·逆位" : "·正位")).font(.headline)
                    }
                    .dsCard()
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var baziSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            BirthInputView(profile: $store.profile)
            Button("排盘") { viewModel.calcBazi(profile: store.profile) }
                .buttonStyle(.borderedProminent)
                .tint(DS.ColorToken.accent)
            if let p = viewModel.pillars {
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text("盘面·本地排盘").font(.headline)
                    Text("年柱 \(p.year)　月柱 \(p.month)　日柱 \(p.day)　时柱 \(p.hour)")
                        .font(.title3.monospaced())
                    Text("节气交界按近似日；农历转阳历与精确交节时刻走后端。")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Picker("历法", selection: $profile.useLunar) {
                Text("农历").tag(true)
                Text("阳历").tag(false)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("选择农历或阳历")

            HStack {
                Stepper("年 \(profile.year)", value: $profile.year, in: 1900...2100)
            }
            HStack {
                Stepper("月 \(profile.month)", value: $profile.month, in: 1...12)
                if profile.useLunar {
                    Toggle("闰月", isOn: $profile.isLeapMonth)
                        .accessibilityLabel("是否闰月")
                }
            }
            Stepper("日 \(profile.day)", value: $profile.day, in: 1...31)
            Picker("时辰", selection: $profile.hourBranch) {
                ForEach(hourBranches, id: \.self) { Text($0).tag($0) }
            }
            .accessibilityLabel("选择出生时辰")
            TextField("出生地（选填）", text: $profile.birthplace)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("出生地，选填")
        }
        .dsCard()
    }
}

struct CompatibilityView: View {
    @State private var otherName = ""
    var body: some View {
        Form {
            Section("你俩今天怎么样") {
                TextField("对方昵称", text: $otherName)
                Text("合盘由后端按双方日主、生肖、夫妻宫计算，接入后出今日状态。")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
        .navigationTitle("合盘")
    }
}

struct ArenaView: View {
    @State private var voted: String?
    private let options = ["塔罗派", "八字派", "占星派"]
    var body: some View {
        List {
            Section("今日擂台：明天谁更准？") {
                ForEach(options, id: \.self) { option in
                    Button {
                        voted = option
                    } label: {
                        HStack {
                            Text(option)
                            Spacer()
                            if voted == option { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityLabel("站队\(option)")
                }
            }
            if let voted {
                Text("已站\(voted)，明天开奖。")
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
        .navigationTitle("擂台")
    }
}

struct DreamView: View {
    @State private var dream = ""
    @State private var result: String?
    var body: some View {
        Form {
            Section("昨晚梦见什么") {
                TextEditor(text: $dream)
                    .frame(minHeight: 100)
                    .accessibilityLabel("输入梦境")
                Button("解梦") {
                    result = dream.isEmpty ? "先写下梦，再解。" : "意象已记录，正式解读走后端。梦是心里的天气，不必当真，也不必不当真。"
                }
            }
            if let result {
                Section("解读") { Text(result) }
            }
        }
        .navigationTitle("解梦")
    }
}

struct DatePickView: View {
    @State private var purpose = "搬家"
    private let purposes = ["搬家", "结婚", "开业", "提车", "出行"]
    var body: some View {
        Form {
            Section("择日") {
                Picker("事项", selection: $purpose) {
                    ForEach(purposes, id: \.self) { Text($0).tag($0) }
                }
                Text("后端按建除十二神、黄历宜忌挑未来60天，接入后出排序。")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
        .navigationTitle("择日")
    }
}
