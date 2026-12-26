import SwiftUI

// MARK: - 动效

/// 卡片入场：依次上浮淡入（staggered spring）。index 越大延迟越多。
struct RiseIn: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 18)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.86)
                    .delay(Double(index) * 0.07)) {
                    shown = true
                }
            }
    }
}

extension View {
    func riseIn(_ index: Int) -> some View { modifier(RiseIn(index: index)) }
}

/// 按钮按压缩放。
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7),
                       value: configuration.isPressed)
    }
}

// MARK: - 基础组件

/// 区块标题 + 可选「全部 ›」。
struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(DS.FontToken.title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let actionTitle {
                Text(actionTitle)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
            }
        }
    }
}

/// 进度条：高 5，黑填充、浅灰轨道，圆角。
struct ProgressBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(Color.primary)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 5)
        .accessibilityLabel("进度 \(Int(fraction * 100))%")
    }
}

/// 朋友头像占位叠放（计划同行）。
struct AvatarStack: View {
    var names: [String] = ["郎", "小", "阿"]
    var extra: Int = 0

    var body: some View {
        HStack(spacing: -8) {
            ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.08), in: Circle())
                    .overlay(Circle().stroke(DS.ColorToken.card, lineWidth: 2))
            }
            if extra > 0 {
                Text("+\(extra)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .overlay(Circle().stroke(DS.ColorToken.card, lineWidth: 2))
            }
        }
        .accessibilityLabel("和朋友一起")
    }
}

/// 筛选胶囊：选中黑底白字，未选白底描边。
struct FilterPill: View {
    let text: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 15)
                .padding(.vertical, 7)
                .background(selected ? Color.primary : DS.ColorToken.card, in: Capsule())
                .foregroundStyle(selected ? DS.ColorToken.onAccent : DS.ColorToken.textPrimary)
                .overlay(Capsule().stroke(DS.ColorToken.separator, lineWidth: selected ? 0 : 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// 搜索框：灰底圆角 12。
struct SearchField: View {
    @Binding var text: String
    var prompt: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15))
                .foregroundStyle(DS.ColorToken.textSecondary)
            TextField(prompt, text: $text)
                .font(DS.FontToken.body)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(Color.primary.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
    }
}

/// 空状态。
struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            Image(systemName: icon)
                .font(.system(size: 34))
                .foregroundStyle(DS.ColorToken.textSecondary)
                .accessibilityHidden(true)
            Text(title).font(DS.FontToken.title)
            Text(message)
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(DS.ColorToken.accent)
                    .padding(.top, 4)
            }
        }
        .padding(DS.Spacing.l)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// 加载状态。
struct LoadingView: View {
    var message: String = "卜算中…"
    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            ProgressView()
            Text(message)
                .font(DS.FontToken.sub)
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(DS.Spacing.l)
        .accessibilityLabel(message)
    }
}

/// 胶囊标签（旧接口保留）。
struct Chip: View {
    let text: String
    var selected: Bool = false
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: selected ? .semibold : .regular))
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .background(selected ? Color.primary : DS.ColorToken.card, in: Capsule())
            .foregroundStyle(selected ? DS.ColorToken.onAccent : DS.ColorToken.textPrimary)
            .overlay(Capsule().stroke(DS.ColorToken.separator, lineWidth: selected ? 0 : 1))
    }
}
