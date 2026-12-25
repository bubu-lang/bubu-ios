import SwiftUI

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var bubbles: [Bubble] = []
    let daily = Calc.dailyLine()
    let persona = SeedData.personaOfDay()

    struct Bubble: Identifiable {
        let id = UUID()
        let x: CGFloat
        let text: String
    }

    func tapLuck(store: BubuStore) {
        store.luck += 1
        let bubble = Bubble(x: CGFloat.random(in: -60...60), text: "好运+1")
        bubbles.append(bubble)
        Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            bubbles.removeAll { $0.id == bubble.id }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var store: BubuStore
    @StateObject private var viewModel = HomeViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    dailyCard
                    luckCard
                    personaCard
                    checkinCard
                }
                .padding(DS.Spacing.m)
            }
            .background(DS.ColorToken.background)
            .navigationTitle("卜卜")
        }
    }

    private var dailyCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("每日一卜")
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
            Text(viewModel.daily.line)
                .font(DS.FontToken.display)
                .fixedSize(horizontal: false, vertical: true)
            Text(viewModel.daily.source)
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
            ShareLink(item: "【卜卜·每日一卜】\(viewModel.daily.line) —— \(viewModel.daily.source)") {
                Label("分享", systemImage: "square.and.arrow.up")
            }
            .accessibilityLabel("分享每日一卜")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard()
    }

    private var luckCard: some View {
        VStack(spacing: DS.Spacing.m) {
            Text("攒好运")
                .font(DS.FontToken.title)
                .accessibilityAddTraits(.isHeader)
            ZStack {
                ForEach(viewModel.bubbles) { bubble in
                    Text(bubble.text)
                        .font(.headline)
                        .offset(x: bubble.x, y: -90)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Button {
                    withAnimation(.spring) { viewModel.tapLuck(store: store) }
                } label: {
                    Text("🐟")
                        .font(.system(size: 72))
                        .frame(width: 160, height: 160)
                        .background(DS.ColorToken.surface, in: Circle())
                        .overlay(Circle().stroke(DS.ColorToken.separator, lineWidth: 0.5))
                }
                .accessibilityLabel("摸锦鲤，攒好运")
                .accessibilityHint("每点一次好运加一")
            }
            Text("好运值 \(store.luck)")
                .font(.headline)
                .accessibilityLabel("当前好运值 \(store.luck)")
        }
        .frame(maxWidth: .infinity)
        .dsCard()
    }

    private var personaCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("今日人设")
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
            Text(viewModel.persona.title).font(DS.FontToken.display)
            Text(viewModel.persona.line).font(DS.FontToken.body)
            ShareLink(item: "【卜卜】我今天是\(viewModel.persona.title)：\(viewModel.persona.line)") {
                Label("分享人设卡", systemImage: "square.and.arrow.up")
            }
            .accessibilityLabel("分享今日人设卡")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard()
    }

    private var checkinCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("连卜 \(store.streak) 天").font(.headline)
                Text(store.checkedInToday ? "今天已卜，明天见。" : "卜一下，打个卡。")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
            Spacer()
            Button(store.checkedInToday ? "已打卡" : "卜一下") { store.checkIn() }
                .buttonStyle(.borderedProminent)
                .tint(DS.ColorToken.accent)
                .disabled(store.checkedInToday)
                .accessibilityLabel(store.checkedInToday ? "今天已打卡" : "打卡")
        }
        .dsCard()
    }
}
