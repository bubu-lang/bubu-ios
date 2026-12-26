import SwiftUI

/// 发现页：照 YouVersion Discover——大标题 / 搜索 / 筛选胶囊 /
/// 「按状态找」情绪色块 / 21派入口卡 / 合盘·擂台·解梦·择日·攒好运。
/// 原占卜全部功能保留在此页内，只重排不删。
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
        let date = cal.date(from: DateComponents(year: profile.year, month: profile.month, day: profile.day)) ?? Date()
        let hourIndex = Calc.branches.firstIndex { profile.hourBranch.hasPrefix($0) } ?? 7
        pillars = Calc.fourPillars(solar: date, hourBranchIndex: hourIndex)
    }
}

struct Mood: Identifiable {
    let id: String
    let name: String
    let color: Color
    let advice: String
    let schoolIDs: [String]
}

enum MoodData {
    static let moods: [Mood] = [
        Mood(id: "anxious", name: "焦虑",
             color: Color(red: 0.761, green: 0.094, blue: 0.357),
             advice: "先卜一下看清局势，再做 478 呼吸。",
             schoolIDs: ["xiaoliuren", "tarot", "meihua"]),
        Mood(id: "insomnia", name: "睡不着",
             color: Color(red: 0.180, green: 0.490, blue: 0.196),
             advice: "睡前放松计划 + 心经一段。",
             schoolIDs: ["oracle", "tarot"]),
        Mood(id: "love", name: "桃花",
             color: Color(red: 0.082, green: 0.396, blue: 0.753),
             advice: "合盘看你俩今天的状态。",
             schoolIDs: ["hepan", "ziwei", "tarot"]),
        Mood(id: "money", name: "搞钱",
             color: Color(red: 0.0, green: 0.514, blue: 0.561),
             advice: "八字看财星，奇门看时机。",
             schoolIDs: ["bazi", "qimen", "astrology"]),
    ]
}

struct DivinationView: View {
    @State private var query = ""
    @State private var filter = "全部"
    private let filters = ["全部", "计划", "练功", "玩法"]

    private var matchedSchools: [School] {
        guard !query.isEmpty else { return SeedData.schools }
        return SeedData.schools.filter {
            $0.name.contains(query) || $0.tagline.contains(query) || $0.region.contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text("发现")
                        .font(DS.FontToken.pageTitle)
                        .riseIn(0)

                    SearchField(text: $query, prompt: "搜经典、计划、流派")
                        .riseIn(1)

                    HStack(spacing: 8) {
                        ForEach(filters, id: \.self) { item in
                            FilterPill(text: item, selected: filter == item) {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    filter = item
                                }
                            }
                        }
                        Spacer()
                    }
                    .riseIn(2)

                    if query.isEmpty {
                        moodSection.riseIn(3)
                        schoolsEntryCard.riseIn(4)
                        if filter == "全部" || filter == "玩法" {
                            playSection.riseIn(5)
                        }
                        if filter == "全部" || filter == "计划" {
                            planTeaser.riseIn(6)
                        }
                    }

                    schoolsSection.riseIn(7)
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(DS.ColorToken.background)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: 按状态找

    private var moodSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "按状态找")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)],
                      spacing: 12) {
                ForEach(MoodData.moods) { mood in
                    NavigationLink {
                        MoodDetailView(mood: mood)
                    } label: {
                        Text(mood.name)
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity,
                                   alignment: .bottomLeading)
                            .padding(16)
                            .frame(height: 92)
                            .background(mood.color,
                                        in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                                             style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("按状态找：\(mood.name)")
                }
            }
        }
    }

    // MARK: 21派入口卡

    private var schoolsEntryCard: some View {
        NavigationLink {
            SchoolListView()
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("21派真排盘")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text("心里没底，卜一下")
                        .font(DS.FontToken.title)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text("八字 · 紫微 · 塔罗 · 占星 · 奇门…")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image("mountain")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 86, height: 86)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .dsCard()
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("21派真排盘，心里没底卜一下")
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

    private var planTeaser: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "热门计划")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(PlanData.plans) { plan in
                        NavigationLink {
                            PlanDetailView(plan: plan)
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Image(plan.image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 150, height: 96)
                                    .clipped()
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(plan.title)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(DS.ColorToken.textPrimary)
                                    Text("\(plan.days) 天")
                                        .font(DS.FontToken.caption)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                }
                                .padding(12)
                            }
                            .frame(width: 150)
                            .background(DS.ColorToken.card,
                                        in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                                             style: .continuous))
                            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card,
                                                        style: .continuous))
                            .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: 21派列表（搜索时直接出）

    private var schoolsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
            if matchedSchools.isEmpty {
                EmptyStateView(icon: "magnifyingglass",
                               title: "没找到这一派",
                               message: "换个名字试试，比如「八字」「塔罗」。")
                    .dsCard()
            } else {
                ForEach(SeedData.regions, id: \.self) { region in
                    let schools = matchedSchools.filter { $0.region == region }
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
            .padding(.bottom, 28)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("21派")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MoodDetailView: View {
    let mood: Mood

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                Text(mood.name)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .bottomLeading)
                    .padding(20)
                    .frame(height: 120)
                    .background(mood.color,
                                in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                                     style: .continuous))
                    .riseIn(0)

                Text(mood.advice)
                    .font(DS.FontToken.body)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .riseIn(1)

                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "适合先试")
                        .padding(.bottom, 2)
                    ForEach(Array(SeedData.schools.filter { mood.schoolIDs.contains($0.id) }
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
                        if index < mood.schoolIDs.count - 1 {
                            Divider()
                                .overlay(DS.ColorToken.separator)
                                .padding(.leading, 52)
                        }
                    }
                }
                .dsCard()
                .riseIn(2)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(mood.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 流派详情（原功能保留）

struct SchoolDetailView: View {
    let school: School
    @EnvironmentObject private var store: BubuStore
    @StateObject private var viewModel = DivinationViewModel()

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

                Group {
                    if school.id == "tarot" {
                        tarotSection
                    } else if school.id == "bazi" {
                        baziSection
                    } else {
                        EmptyStateView(icon: "sparkles",
                                       title: "后端排盘接入中",
                                       message: "这一派的盘面由后端确定性计算，解读只照盘面。接入正式后端后这里直接出盘。")
                            .dsCard()
                    }
                }
                .riseIn(1)

                if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundStyle(.red)
                        .accessibilityLabel("错误：\(error)")
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(school.name)
        .navigationBarTitleDisplayMode(.inline)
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
    @State private var otherName = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("你俩今天怎么样")
                        .font(DS.FontToken.title)
                    TextField("对方昵称", text: $otherName)
                        .font(DS.FontToken.body)
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background(Color.primary.opacity(0.04),
                                    in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                         style: .continuous))
                    Text("合盘由后端按双方日主、生肖、夫妻宫计算，接入后出今日状态。")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .dsCard()
                .riseIn(0)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("合盘")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ArenaView: View {
    @State private var voted: String?
    private let options = ["塔罗派", "八字派", "占星派"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "今日擂台：明天谁更准？")
                        .padding(.bottom, 2)
                    ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                voted = option
                            }
                        } label: {
                            HStack {
                                Text(option)
                                    .font(DS.FontToken.body)
                                    .foregroundStyle(DS.ColorToken.textPrimary)
                                Spacer()
                                if voted == option {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(DS.ColorToken.brandRed)
                                }
                            }
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("站队\(option)")
                        if index < options.count - 1 {
                            Divider().overlay(DS.ColorToken.separator)
                        }
                    }
                }
                .dsCard()
                .riseIn(0)

                if let voted {
                    Text("已站\(voted)，明天开奖。")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .riseIn(1)
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("擂台")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DreamView: View {
    @State private var dream = ""
    @State private var result: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("昨晚梦见什么")
                        .font(DS.FontToken.title)
                    TextEditor(text: $dream)
                        .font(DS.FontToken.body)
                        .frame(minHeight: 110)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(Color.primary.opacity(0.04),
                                    in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                         style: .continuous))
                        .accessibilityLabel("输入梦境")
                    Button {
                        result = dream.isEmpty
                            ? "先写下梦，再解。"
                            : "意象已记录，正式解读走后端。梦是心里的天气，不必当真，也不必不当真。"
                    } label: {
                        Text("解梦")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color.primary, in: Capsule())
                            .foregroundStyle(DS.ColorToken.onAccent)
                    }
                    .buttonStyle(PressableStyle())
                }
                .dsCard()
                .riseIn(0)

                if let result {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("解读")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Text(result).font(DS.FontToken.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .dsCard()
                    .riseIn(1)
                }
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("解梦")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DatePickView: View {
    @State private var purpose = "搬家"
    private let purposes = ["搬家", "结婚", "开业", "提车", "出行"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("挑个好日子")
                        .font(DS.FontToken.title)
                    HStack(spacing: 8) {
                        ForEach(purposes, id: \.self) { item in
                            FilterPill(text: item, selected: purpose == item) {
                                purpose = item
                            }
                        }
                    }
                    Text("后端按建除十二神、黄历宜忌挑未来 60 天，接入后出排序。")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .dsCard()
                .riseIn(0)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
        }
        .background(DS.ColorToken.background)
        .navigationTitle("择日")
        .navigationBarTitleDisplayMode(.inline)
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
