import SwiftUI

/// 今日页：照 YouVersion Home 骨架——
/// 「今日|朋友」页签 / 问候+连卜 / 每日一卜大图卡 / 引导静心卡 / 人设卡 / 继续计划卡。
@MainActor
final class HomeViewModel: ObservableObject {
    @Published var liked = false
    @Published var heartScale: CGFloat = 1
    /// 先本地兜底，后端每日一卜拉到后替换；拉不到不白屏。
    @Published var daily = Calc.dailyLine()
    @Published var remoteDailyID: String?
    @Published var remoteLikeCount: Int?
    let persona = SeedData.personaOfDay()

    func loadDaily() {
        Task { @MainActor in
            guard let verse = try? await APIClient.shared.daily() else { return }
            daily = (line: verse.text, source: verse.source)
            remoteDailyID = verse.id
            remoteLikeCount = verse.likeCount
        }
    }

    /// 点赞/评论基数按日期确定性生成（同日全站一致的观感）。
    var likeBase: Int {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return 240_000 + (day * 137) % 90_000
    }
    var commentBase: Int { likeBase / 23 }

    func toggleLike() {
        liked.toggle()
        if liked, let id = remoteDailyID, APIClient.shared.isLoggedIn {
            Task { try? await APIClient.shared.likeDaily(id: id) }
        }
        heartScale = 1.45
        withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) {
            heartScale = 1
        }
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
    @State private var breathing = false  // 大图卡图片呼吸缩放

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let word: String
        switch hour {
        case 5..<11: word = "早上好"
        case 11..<14: word = "中午好"
        case 14..<18: word = "下午好"
        default: word = "晚上好"
        }
        let name = store.nickname == "卜友" ? "Lang" : store.nickname
        return "\(word)，\(name)"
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
            .task { viewModel.loadDaily() }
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
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(store.checkedInToday
                                ? "连卜 \(store.streak) 天，今天已卜"
                                : "连卜 \(store.streak) 天，点一下打卡")

            Image(systemName: "bell")
                .font(.system(size: 20))
                .padding(.leading, 16)
                .accessibilityLabel("通知")

            NavigationLink {
                DiscoverView()
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 20))
                    .foregroundStyle(DS.ColorToken.textPrimary)
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 16)
            .accessibilityLabel("发现")
        }
        .padding(.bottom, 2)
    }

    // MARK: 每日一卜大图卡

    private var dailyHeroCard: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                Image("daily-marble")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.width * 1.05)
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
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(viewModel.daily.source)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.top, 3)

                    Spacer()

                    Text(viewModel.daily.line)
                        .font(DS.FontToken.verse)
                        .foregroundStyle(.white)
                        .lineSpacing(8)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer()

                    heroActions
                }
                .padding(20)
            }
            .frame(height: geo.size.width * 1.05)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 4)
        }
        .aspectRatio(1 / 1.05, contentMode: .fit)
        .onAppear {
            withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var heroActions: some View {
        HStack(spacing: 0) {
            heroAction(icon: viewModel.liked ? "heart.fill" : "heart",
                       text: HomeViewModel.countText((viewModel.remoteLikeCount ?? viewModel.likeBase) + (viewModel.liked ? 1 : 0)),
                       tint: viewModel.liked ? DS.ColorToken.brandRed : .white,
                       scale: viewModel.heartScale) {
                viewModel.toggleLike()
            }
            heroAction(icon: "bubble.right",
                       text: HomeViewModel.countText(viewModel.commentBase),
                       tint: .white, scale: 1) {}
            ShareLink(item: "【卜卜·每日一卜】\(viewModel.daily.line) —— \(viewModel.daily.source)") {
                heroActionLabel(icon: "square.and.arrow.up", text: "分享图", tint: .white, scale: 1)
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel("分享每日一卜")
            heroAction(icon: "ellipsis", text: "更多", tint: .white, scale: 1) {}
        }
    }

    private func heroAction(icon: String, text: String, tint: Color, scale: CGFloat,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            heroActionLabel(icon: icon, text: text, tint: tint, scale: scale)
        }
        .buttonStyle(PressableStyle())
        .frame(maxWidth: .infinity)
        .accessibilityLabel(text)
    }

    private func heroActionLabel(icon: String, text: String, tint: Color, scale: CGFloat) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(tint)
                .scaleEffect(scale)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    // MARK: 引导静心卡（左文右图）

    private var guidedCard: some View {
        NavigationLink {
            CourseDetailView(course: SeedData.courses.first { $0.id == "meditation" }
                             ?? SeedData.courses[0])
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Image(systemName: "drop")
                            .font(.system(size: 11))
                        Text("54")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.05), in: Capsule())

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
                        Text("2-5 分钟").font(DS.FontToken.sub)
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
        .accessibilityLabel("引导静心，培养一种安顿自己的节奏，2到5分钟")
    }

    // MARK: 今日人设卡

    private var personaCard: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("今日人设")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                Text(viewModel.persona.title)
                    .font(.system(size: 22, weight: .bold, design: .serif))
                Text(viewModel.persona.line)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            ShareLink(item: "【卜卜】我今天是\(viewModel.persona.title)：\(viewModel.persona.line)") {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Color.primary.opacity(0.05), in: Circle())
            }
            .accessibilityLabel("分享今日人设卡")
        }
        .dsCard()
    }

    // MARK: 继续计划卡

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("继续计划")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                Spacer()
                AvatarStack(extra: 2)
            }
            Text("21天静心")
                .font(DS.FontToken.title)
            Text("第 8 天 · 心经一段 + 呼吸 3 分钟")
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
            ProgressBar(fraction: 8.0 / 21.0)
                .padding(.top, 4)
        }
        .dsCard()
    }

    // MARK: 朋友页签

    private var friendsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "朋友动态")
            HStack(spacing: 12) {
                Text("郎")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Color.primary.opacity(0.06), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("郎浪朗 连卜了 6 天").font(DS.FontToken.body)
                    Text("刚完成了「7天八段锦」第 3 天")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                Spacer()
                Image(systemName: "heart")
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Text("邀请朋友一起卜，连卜会互相看见。")
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .dsCard()
    }
}
