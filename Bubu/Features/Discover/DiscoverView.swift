import SwiftUI

/// 发现页：照 YouVersion Discover——大标题 / 搜索 / 筛选胶囊 /
/// 「按状态找」情绪色块 / 21派入口卡 / 热门计划横滑 / 推荐卡。
/// 占卜本体（21派列表与玩法）在占卜页（DivinationView）。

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


struct DiscoverView: View {
    @State private var query = ""
    @State private var filter = "全部"
    private let filters = ["全部", "计划", "练功", "玩法"]

    private var matchedSchools: [School] {
        guard !query.isEmpty else { return SeedData.schools }
        return SeedData.schools.filter {
            $0.name.contains(query) || $0.tagline.contains(query) || $0.region.contains(query)
        }
    }

    // 从今日页右上角放大镜 push 进来，用今日页的 NavigationStack，系统返回键回首页。
    var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text(String(localized: "tab.discover"))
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
                        if filter == "全部" || filter == "计划" {
                            planTeaser.riseIn(5)
                        }
                        if filter == "全部" || filter == "练功" {
                            recommendCard.riseIn(6)
                        }
                    } else {
                        searchResults.riseIn(3)
                    }
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .navigationBarTitleDisplayMode(.inline)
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

    // MARK: 21派入口卡（进占卜的流派列表）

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

    // MARK: 热门计划横滑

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

    // MARK: 推荐卡

    private var recommendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "为你推荐")
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("引导静心")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text("培养一种安顿自己的节奏")
                        .font(DS.FontToken.title)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text("▶ 2-5 分钟")
                        .font(DS.FontToken.sub)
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
            .accessibilityElement(children: .combine)
            .accessibilityLabel("为你推荐，引导静心，培养一种安顿自己的节奏，2到5分钟")
        }
    }

    // MARK: 搜索结果

    private var searchResults: some View {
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
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(mood.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

