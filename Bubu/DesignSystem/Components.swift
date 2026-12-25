import SwiftUI

/// 区块标题（Dynamic Type 自适应，VoiceOver 标记为标题）。
struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title)
            .font(DS.FontToken.title)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 空状态组件：图标 + 文案 + 可选行动按钮。
struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            Text(message)
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(DS.ColorToken.accent)
            }
        }
        .padding(DS.Spacing.l)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// 加载状态组件。
struct LoadingView: View {
    var message: String = "卜算中…"
    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            ProgressView()
            Text(message)
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(DS.Spacing.l)
        .accessibilityLabel(message)
    }
}

/// 胶囊标签。
struct Chip: View {
    let text: String
    var selected: Bool = false
    var body: some View {
        Text(text)
            .font(.subheadline)
            .padding(.horizontal, DS.Spacing.m)
            .padding(.vertical, DS.Spacing.s)
            .background(selected ? DS.ColorToken.accent : DS.ColorToken.surface,
                        in: Capsule())
            .foregroundStyle(selected ? DS.ColorToken.onAccent : DS.ColorToken.textPrimary)
    }
}
