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
