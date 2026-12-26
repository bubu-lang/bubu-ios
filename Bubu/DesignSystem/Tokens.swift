import SwiftUI
import UIKit

/// 卜卜设计系统：对标 YouVersion 真机质感。
/// 比例纪律——边距统一 20，卡片圆角 16 / 小圆角 12，
/// 字号阶梯 26 / 24 / 20 / 17 / 15 / 13 / 12，灰字 #8A8A8E。
enum DS {
    enum ColorToken {
        /// 页面底：#F7F6F3 暖白；深色模式退回系统黑，不崩即可。
        static let background = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? .black
                : UIColor(red: 0.969, green: 0.965, blue: 0.953, alpha: 1)
        })
        /// 卡片白。
        static let card = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(white: 0.11, alpha: 1)
                : .white
        })
        static let surface = Color(.secondarySystemBackground)
        static let textPrimary = Color.primary
        /// 灰字 #8A8A8E。
        static let textSecondary = Color(red: 0.541, green: 0.541, blue: 0.557)
        static let separator = Color.primary.opacity(0.06)
        static let accent = Color.primary
        static let onAccent = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? .black : .white
        })
        /// YouVersion 式红色：页签下划线、点赞爱心。
        static let brandRed = Color(red: 0.898, green: 0.122, blue: 0.204)
        /// 阅读高亮黄。
        static let highlight = Color(red: 1.0, green: 0.914, blue: 0.643)
    }

    enum Spacing {
        static let page: CGFloat = 20      // 页面左右边距，雷打不动
        static let cardGap: CGFloat = 14   // 卡片间距
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let card: CGFloat = 16
        static let small: CGFloat = 12
        static let chip: CGFloat = 999
    }

    /// 字号阶梯：26 大标题 / 24 问候 / 20 卡题 / 17 标题 / 15 正文 / 13 副文 / 12 小字。
    enum FontToken {
        static let pageTitle = Font.system(size: 26, weight: .bold)
        static let greeting = Font.system(size: 24, weight: .bold)
        static let cardTitle = Font.system(size: 20, weight: .bold)
        static let title = Font.system(size: 17, weight: .semibold)
        static let body = Font.system(size: 15)
        static let sub = Font.system(size: 13)
        static let caption = Font.system(size: 12)
        /// 每日一卜宋体大字。
        static let verse = Font.system(size: 29, weight: .semibold, design: .serif)
        /// 阅读页宋体正文。
        static let reading = Font.system(size: 19, design: .serif)
        static let display = Font.system(size: 26, weight: .bold, design: .serif)
    }
}

extension View {
    /// 白卡：圆角 16 + 极淡阴影，无边框（YouVersion 式）。
    func dsCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(DS.ColorToken.card,
                        in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .shadow(color: .black.opacity(0.04), radius: 10, y: 2)
    }
}
