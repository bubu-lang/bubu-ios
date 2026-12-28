import SwiftUI

// MARK: - 动效

/// 卡片入场：依次上浮淡入（staggered spring）。index 越大延迟越多。
struct RiseIn: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .onAppear {
                guard !reduceMotion else { shown = true; return }
                withAnimation(.spring(response: 0.55, dampingFraction: 0.86)
                    .delay(Double(min(index, 6)) * 0.05)) {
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
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7),
                       value: configuration.isPressed)
    }
}

// MARK: - 基础组件

/// 区块标题 + 可选「全部 ›」。
struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(DS.FontToken.title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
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
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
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


// MARK: - AI 数据授权（App Store 5.1.2(i)：第三方 AI 传输前显式同意）

/// AI 解读授权状态：本地保存，设置页可撤回；撤回后所有 AI 入口重新弹窗、不发请求。
enum AIConsent {
    private static let key = "aiConsentGranted"
    static var granted: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// 首次 AI 解读/解梦/合盘前弹窗。同意后执行 pending 动作；暂不使用则什么都不发。
struct AIConsentAlert: ViewModifier {
    @Binding var isPresented: Bool
    var onAgree: () -> Void
    func body(content: Content) -> some View {
        content.alert("AI 解读数据授权", isPresented: $isPresented) {
            Button("暂不使用", role: .cancel) {}
            Button("同意并继续") {
                AIConsent.granted = true
                onAgree()
            }
        } message: {
            Text("生成解读时，你的出生日期与时辰、出生地、提问或梦境内容会发送给第三方 AI 服务 DeepSeek，仅用于生成本次解读，不用于广告或训练。不同意也可以继续看排盘、读书和练功。之后可在「我的 → 设置 → AI 数据授权」随时撤回。")
        }
    }
}

extension View {
    func aiConsentAlert(isPresented: Binding<Bool>,
                        onAgree: @escaping () -> Void) -> some View {
        modifier(AIConsentAlert(isPresented: isPresented, onAgree: onAgree))
    }
}

/// 每条 AI 解读底部：AI 标识 + 举报不良输出（走现有反馈接口，后端人工处理）。
struct AIDisclaimerFooter: View {
    let text: String
    @State private var reported = false
    var body: some View {
        HStack(spacing: 10) {
            Text("内容由 AI 生成，仅供文化娱乐与自我反思参考")
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
            Spacer()
            Button(reported ? "已举报" : "举报不良输出") {
                guard !reported else { return }
                reported = true
                Task {
                    try? await APIClient.shared.submitFeedback(
                        content: "【举报AI不良输出】" + String(text.prefix(500)),
                        contact: nil)
                }
            }
            .font(DS.FontToken.caption)
            .foregroundStyle(DS.ColorToken.brandRed)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .disabled(reported)
        }
    }
}


// MARK: - AI 文本渲染（Markdown 子集，绝不露星号）

/// AI 解读文本处理：后端/AI 偶尔吐 Markdown（**加粗**、# 标题、- 列表），
/// 展示层统一解析成排版，星号井号一律不露给用户。
enum AIMarkdown {
    /// 列表摘要用：剥掉所有 Markdown 标记，压成一行纯文本。
    static func plainText(_ raw: String) -> String {
        var text = raw
        for token in ["**", "__", "*", "`", "#"] {
            text = text.replacingOccurrences(of: token, with: "")
        }
        let lines = text.components(separatedBy: "\n").map { line -> String in
            var trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("• ")
                || trimmed.hasPrefix("> ") {
                trimmed = String(trimmed.dropFirst(2))
            }
            return trimmed
        }
        return lines.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// 行内解析：**加粗**、__加粗__、*斜体*、`代码`（去反引号）、
    /// [文字](链接) 只留文字。没配对的 ** 直接丢弃，永不露星号。
    static func attributed(_ raw: String) -> AttributedString {
        let chars = Array(raw)
        var result = AttributedString()
        var buffer = ""
        var bold = false
        var italic = false

        func flush() {
            guard !buffer.isEmpty else { return }
            var segment = AttributedString(buffer)
            if bold {
                segment.inlinePresentationIntent = .stronglyEmphasized
            } else if italic {
                segment.inlinePresentationIntent = .emphasized
            }
            result += segment
            buffer = ""
        }

        var i = 0
        while i < chars.count {
            let ch = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if (ch == "*" && next == "*") || (ch == "_" && next == "_") {
                flush()
                bold.toggle()
                i += 2
            } else if ch == "*" {
                let prev: Character? = i > 0 ? chars[i - 1] : nil
                if prev == " " || next == " " || next == nil {
                    buffer.append("×")  // 算式里的乘号，不露星号
                } else {
                    flush()
                    italic.toggle()
                }
                i += 1
            } else if ch == "`" {
                i += 1
            } else if ch == "[" {
                // [文字](url) -> 文字；找不到配对就原样留左括号。
                var closeBracket: Int? = nil
                var j = i + 1
                while j < chars.count {
                    if chars[j] == "]" { closeBracket = j; break }
                    j += 1
                }
                if let close = closeBracket, close + 1 < chars.count,
                   chars[close + 1] == "(" {
                    var k = close + 2
                    while k < chars.count, chars[k] != ")" { k += 1 }
                    if k < chars.count {
                        buffer.append(contentsOf: chars[(i + 1)..<close])
                        i = k + 1
                        continue
                    }
                }
                buffer.append(ch)
                i += 1
            } else {
                buffer.append(ch)
                i += 1
            }
        }
        flush()
        return result
    }
}

/// AI 解读正文：标题 / 段落 / 无序列表 / 数字列表分块排版，段距拉开。
/// 所有显示 AI 文本的地方统一用它，不再裸 Text(interpretation)。
struct AITextView: View {
    let text: String

    private enum Block {
        case heading(String)
        case paragraph(String)
        case bullet(String)
        case numbered(Int, String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: Block) -> some View {
        switch block {
        case .heading(let title):
            Text(AIMarkdown.attributed(title))
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundStyle(DS.ColorToken.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        case .paragraph(let body):
            Text(AIMarkdown.attributed(body))
                .font(DS.FontToken.body)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
        case .bullet(let item):
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                    .font(DS.FontToken.body)
                    .foregroundStyle(DS.ColorToken.brandRed)
                Text(AIMarkdown.attributed(item))
                    .font(DS.FontToken.body)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .numbered(let number, let item):
            HStack(alignment: .top, spacing: 8) {
                Text("\(number).")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.brandRed)
                    .frame(minWidth: 18, alignment: .leading)
                Text(AIMarkdown.attributed(item))
                    .font(DS.FontToken.body)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var blocks: [Block] {
        var result: [Block] = []
        var paragraphLines: [String] = []

        func flushParagraph() {
            guard !paragraphLines.isEmpty else { return }
            result.append(.paragraph(Self.joinLines(paragraphLines)))
            paragraphLines = []
        }

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flushParagraph()
                continue
            }
            // 分隔线 --- / *** / ___：不显示。
            if line.count >= 3,
               line.allSatisfy({ $0 == "-" || $0 == "*" || $0 == "_" }) {
                flushParagraph()
                continue
            }
            if line.hasPrefix("#") {
                flushParagraph()
                let title = String(line.drop(while: { $0 == "#" || $0 == " " }))
                if !title.isEmpty { result.append(.heading(title)) }
                continue
            }
            if line.hasPrefix(">") {
                paragraphLines.append(
                    String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
                continue
            }
            if line.hasPrefix("- ") || line.hasPrefix("* ")
                || line.hasPrefix("• ") {
                flushParagraph()
                result.append(.bullet(String(line.dropFirst(2))))
                continue
            }
            if let numbered = Self.numberedPrefix(line) {
                flushParagraph()
                result.append(.numbered(numbered.0, numbered.1))
                continue
            }
            paragraphLines.append(line)
        }
        flushParagraph()
        return result
    }

    /// 「1. 内容」「1、内容」「1) 内容」；小数（3.5）不误判成列表。
    private static func numberedPrefix(_ line: String) -> (Int, String)? {
        let digits = line.prefix(while: { $0.isNumber })
        guard (1...2).contains(digits.count),
              let number = Int(digits) else { return nil }
        let rest = line.dropFirst(digits.count)
        guard let mark = rest.first, ".、)）".contains(mark) else { return nil }
        let content = rest.dropFirst().trimmingCharacters(in: .whitespaces)
        guard !content.isEmpty, content.first?.isNumber != true else { return nil }
        return (number, content)
    }

    /// 同段多行合并：英文词之间补空格，中文直接连。
    private static func joinLines(_ lines: [String]) -> String {
        var joined = ""
        for line in lines {
            if joined.isEmpty {
                joined = line
            } else if let last = joined.last, let first = line.first,
                      last.isASCII, first.isASCII,
                      last.isLetter || last.isNumber,
                      first.isLetter || first.isNumber {
                joined += " " + line
            } else {
                joined += line
            }
        }
        return joined
    }
}


// MARK: - 盘面结构化卡片

/// 盘面展示：不再是等宽字体文本墙。
/// 八字：四柱大字横排 + 五行分布条 + 日主/身强弱标签，其余折叠。
/// 其他流派：前 3 个关键项大字卡片，其余折叠进「详细盘面」。
struct ChartCardView: View {
    let title: String
    let items: [(label: String, value: String, image: String?, reversed: Bool)]
    @State private var expanded = false

    init(title: String = "盘面",
         items: [(label: String, value: String, image: String?, reversed: Bool)]) {
        self.title = title
        self.items = items
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                Spacer()
                if isBazi {
                    Text("四柱八字")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
            }
            if !cardItems.isEmpty {
                cardFacesRow
            }
            if isBazi {
                baziContent
            } else {
                keyCards
            }
            if !detailItems.isEmpty {
                DisclosureGroup(isExpanded: $expanded) {
                    detailRows
                } label: {
                    Text("详细盘面 · \(detailItems.count)项")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.ColorToken.textPrimary)
                }
                .tint(DS.ColorToken.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard()
    }

    // MARK: 八字

    private var isBazi: Bool { value(for: "四柱") != nil }

    private func value(for label: String) -> String? {
        items.first { $0.label == label }?.value
    }

    @ViewBuilder
    private var baziContent: some View {
        HStack(spacing: 8) {
            ForEach(Array(pillars.enumerated()), id: \.offset) { _, pillar in
                VStack(spacing: 2) {
                    Text(pillar.name)
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(pillar.gan)
                        .font(.system(size: 26, weight: .bold, design: .serif))
                    Text(pillar.zhi)
                        .font(.system(size: 26, weight: .bold, design: .serif))
                    Text(pillar.name == "日柱" ? "日主" : " ")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DS.ColorToken.brandRed)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.primary.opacity(pillar.name == "日柱" ? 0.07 : 0.035),
                            in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                 style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.small,
                                     style: .continuous)
                        .stroke(DS.ColorToken.brandRed.opacity(
                            pillar.name == "日柱" ? 0.45 : 0), lineWidth: 1))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("四柱：\(value(for: "四柱") ?? "")")

        if !wuxing.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text("五行分布")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                ForEach(Array(wuxing.enumerated()), id: \.offset) { _, element in
                    HStack(spacing: 10) {
                        Text(element.name)
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 18)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.06))
                                Capsule()
                                    .fill(Self.elementColor(element.name))
                                    .frame(width: geo.size.width
                                           * barFraction(element.count))
                            }
                        }
                        .frame(height: 8)
                        Text("\(element.count)")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                            .frame(width: 20, alignment: .trailing)
                    }
                }
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            if let rizhu = value(for: "日主") {
                tagRow(label: "日主", value: rizhu)
            }
            if let strength = items.first(where: {
                $0.label.hasPrefix("身强弱")
            })?.value {
                tagRow(label: "身强弱", value: strength)
            }
        }
    }

    private func tagRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(DS.FontToken.caption)
                .foregroundStyle(DS.ColorToken.textSecondary)
                .padding(.top, 2)
            Text(AIMarkdown.attributed(value))
                .font(.system(size: 14, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                         style: .continuous))
    }

    /// 「甲子年 乙丑月 丙寅日 丁卯时」/「…丙寅日（时辰未知）」-> 四柱干支。
    private var pillars: [(name: String, gan: String, zhi: String)] {
        let names = ["年柱", "月柱", "日柱", "时柱"]
        guard let raw = value(for: "四柱") else { return [] }
        let tokens = raw.split(separator: " ").map(String.init)
        return names.enumerated().map { index, name in
            guard index < tokens.count else { return (name, "—", "—") }
            var token = tokens[index]
            if let cut = token.firstIndex(of: "（") {
                token = String(token[..<cut])
            }
            if token.contains("未知") { return (name, "—", "—") }
            for suffix in ["年", "月", "日", "时"] where token.hasSuffix(suffix) {
                token = String(token.dropLast())
            }
            let chars = Array(token)
            if chars.count >= 2 {
                return (name, String(chars[0]), String(chars[1]))
            }
            return (name, token.isEmpty ? "—" : token, "")
        }
    }

    /// 「木2 火1 土3 金0 水2」-> 五行计数。
    private var wuxing: [(name: String, count: Int)] {
        guard let raw = value(for: "五行分布") else { return [] }
        return ["木", "火", "土", "金", "水"].map { name in
            var count = 0
            if let range = raw.range(of: name) {
                let digits = raw[range.upperBound...].prefix(while: { $0.isNumber })
                count = Int(digits) ?? 0
            }
            return (name, count)
        }
    }

    private func barFraction(_ count: Int) -> Double {
        let maxCount = wuxing.map { $0.count }.max() ?? 0
        guard maxCount > 0, count > 0 else { return 0 }
        return max(Double(count) / Double(maxCount), 0.06)
    }

    private static func elementColor(_ name: String) -> Color {
        switch name {
        case "木": return Color(red: 0.25, green: 0.62, blue: 0.35)
        case "火": return Color(red: 0.90, green: 0.35, blue: 0.25)
        case "土": return Color(red: 0.72, green: 0.55, blue: 0.30)
        case "金": return Color(red: 0.75, green: 0.68, blue: 0.35)
        case "水": return Color(red: 0.25, green: 0.50, blue: 0.85)
        default: return Color.primary
        }
    }

    // MARK: 其他流派

    private var keyItems: [(label: String, value: String, image: String?, reversed: Bool)] {
        isBazi ? [] : Array(items.prefix(3))
    }

    private var detailItems: [(label: String, value: String, image: String?, reversed: Bool)] {
        if isBazi {
            let shown = ["四柱", "五行分布", "日主"]
            return items.filter { item in
                !shown.contains(item.label) && !item.label.hasPrefix("身强弱")
            }
        }
        return Array(items.dropFirst(3))
    }

    /// 带牌面图的盘面项（塔罗/雷诺曼/神谕卡/卢恩）。
    private var cardItems: [(label: String, value: String, image: String?, reversed: Bool)] {
        items.filter { $0.image != nil }
    }

    private var cardFacesRow: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Array(cardItems.enumerated()), id: \.offset) { _, item in
                VStack(spacing: 6) {
                    CardFaceView(path: item.image ?? "",
                                 reversed: item.reversed)
                        .frame(width: 92, height: 138)
                    Text(item.label)
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(cardName(item.value))
                        .font(.system(size: 13, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 4)
    }

    /// 「愚者正位，…」/「第1号「骑士」：…」/「Fehu（费胡·牛）正位——…」取牌名。
    private func cardName(_ value: String) -> String {
        if let open = value.firstIndex(of: "「"),
           let close = value.firstIndex(of: "」"), open < close {
            return String(value[value.index(after: open)..<close])
        }
        var name = value
        for sep in ["正位", "逆位", "（", "，", "："] {
            if let range = name.range(of: sep) {
                name = String(name[..<range.lowerBound])
            }
        }
        return name
    }

    private var keyCards: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(keyItems.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.label)
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(AIMarkdown.attributed(item.value))
                        .font(.system(size: item.value.count > 36 ? 15 : 19,
                                      weight: .semibold,
                                      design: item.value.count > 20
                                          ? .default : .serif))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.primary.opacity(0.035),
                            in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                 style: .continuous))
            }
        }
    }

    private var detailRows: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(detailItems.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 12) {
                    Text(item.label)
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .frame(width: 76, alignment: .leading)
                        .padding(.top, 2)
                    Text(AIMarkdown.attributed(item.value))
                        .font(.system(size: 14))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.top, 8)
    }
}


/// 真实牌面图（R2 media/cards/...），逆位倒置显示。加载失败回退牌背图案。
struct CardFaceView: View {
    let path: String
    var reversed: Bool = false

    var body: some View {
        AsyncImage(
            url: URL(string: "https://snaptiksave.pro/media/file/" + path),
            transaction: Transaction(animation: .easeInOut(duration: 0.25))
        ) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.12, green: 0.13, blue: 0.28),
                                     Color(red: 0.05, green: 0.06, blue: 0.16)],
                            startPoint: .top, endPoint: .bottom))
                    Text("卜")
                        .font(.system(size: 30, weight: .bold, design: .serif))
                        .foregroundStyle(Color(red: 0.94, green: 0.86, blue: 0.67))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(Color.black.opacity(0.15), lineWidth: 1))
        .rotationEffect(.degrees(reversed ? 180 : 0))
        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
        .allowsHitTesting(false)
    }
}
