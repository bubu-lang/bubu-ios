import SwiftUI

/// 卜卜设计系统 Token：颜色 / 字体 / 间距 / 圆角 / 阴影。
/// 黑白留白大字，对标 YouVersion / Co-Star；语义色自动适配深色模式。
enum DS {
    enum ColorToken {
        static let background = Color(.systemBackground)
        static let surface = Color(.secondarySystemBackground)
        static let textPrimary = Color.primary
        static let textSecondary = Color.secondary
        static let separator = Color(.separator)
        static let accent = Color.primary          // 黑白品牌色，深色模式自动反转
        static let onAccent = Color(.systemBackground)
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let card: CGFloat = 20
        static let chip: CGFloat = 999
    }

    enum FontToken {
        static let display = Font.system(.largeTitle, design: .serif, weight: .bold)
        static let title = Font.system(.title2, design: .serif, weight: .semibold)
        static let body = Font.body
        static let caption = Font.caption
    }
}

extension View {
    /// 标准卡片：圆角 + 细边框 + 轻阴影，深色模式下边框保证对比度。
    func dsCard() -> some View {
        self
            .padding(DS.Spacing.m)
            .background(DS.ColorToken.surface, in: RoundedRectangle(cornerRadius: DS.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.card)
                .stroke(DS.ColorToken.separator, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }
}
