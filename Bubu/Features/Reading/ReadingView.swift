import SwiftUI
import UIKit
import AVFoundation

/// 经典页展示用书目：远程书（/books 真数据）与本地 Seed 兜底书统一成一种行模型，
/// 详情页再按 remote / local 分流（远程拉章节接口，本地直接用 Seed 章节）。
struct ReadingDisplayBook: Identifiable, Equatable {
    static func == (lhs: ReadingDisplayBook, rhs: ReadingDisplayBook) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title && lhs.subtitle == rhs.subtitle
    }
    let id: String
    let title: String
    let layer: String          // 卜书 / 静心 / 哲学
    let author: String
    let intro: String
    let remote: APIClient.RemoteBook?
    let local: Book?

    init(remote: APIClient.RemoteBook) {
        id = remote.id
        title = remote.title
        layer = remote.layer
        author = remote.author ?? ""
        intro = remote.intro ?? ""
        self.remote = remote
        local = nil
    }

    init(local: Book) {
        id = local.id
        title = local.title
        layer = local.layer
        author = local.author
        intro = local.intro
        remote = nil
        self.local = local
    }

    /// 行副标题：作者 · 简介，缺哪个省哪个，全缺时退回分类名。
    var subtitle: String {
        let parts = [author, intro].filter { !$0.isEmpty }
        return parts.isEmpty ? layer : parts.joined(separator: " · ")
    }
}

/// 经典页：卜卜的「Bible」——书目列表 + 继续读，点进阅读页。
/// 书单优先拉后端 /books（112 本），拉不到或为空时用 SeedData 14 本兜底并标「离线样本」。
@MainActor
final class ReadingViewModel: ObservableObject {
    @Published var query: String = "" {
        didSet { scheduleFilter() }
    }
    @Published private(set) var books: [ReadingDisplayBook] = []
    /// 预计算分组（body 不再过滤）：[(分类, 书目)]，搜索防抖后更新。
    @Published private(set) var sections: [(layer: String, books: [ReadingDisplayBook])] = []
    @Published private(set) var isLoading = true
    @Published private(set) var isOffline = false

    private var didLoad = false
    private var isFetching = false
    private var filterTask: Task<Void, Never>?
    private let layers = ["卜书", "静心", "哲学"]

    var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var hasResults: Bool { sections.contains { !$0.books.isEmpty } }

    private func scheduleFilter() {
        filterTask?.cancel()
        filterTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }
            rebuildSections()
        }
    }

    private func rebuildSections() {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [ReadingDisplayBook]
        if keyword.isEmpty {
            filtered = books
        } else {
            let lowered = keyword.lowercased()
            filtered = books.filter {
                $0.title.contains(keyword)
                    || $0.author.lowercased().contains(lowered)
                    || $0.intro.contains(keyword)
            }
        }
        sections = layers.compactMap { layer in
            let group = filtered.filter { $0.layer == layer }
            return group.isEmpty ? nil : (layer: layer, books: group)
        }
    }

    /// 继续读入口用：在线书单里按书名找远程书（如「道德经」第一章入口）。
    func remoteBook(titled title: String) -> APIClient.RemoteBook? {
        books.first { $0.title == title }?.remote
    }

    func load() async {
        guard !didLoad, !isFetching else { return }
        didLoad = true
        isFetching = true
        isLoading = true
        let script = UserDefaults.standard.string(forKey: "reading.script") ?? "simp"
        let remote = try? await APIClient.shared.books(script: script)
        isFetching = false
        guard !Task.isCancelled else {
            didLoad = false
            return
        }
        if let remote, !remote.isEmpty {
            books = remote.map(ReadingDisplayBook.init(remote:))
            isOffline = false
        } else {
            books = SeedData.books.map(ReadingDisplayBook.init(local:))
            isOffline = true
        }
        rebuildSections()
        isLoading = false
    }

    /// 离线样本点重试 / 下拉刷新：强制重新拉一次。
    func retry() async {
        guard !isFetching else { return }
        didLoad = false
        await load()
    }
}

/// 书封色块配色（按书 id 确定性取色，远程/本地同规则）。
enum BookCover {
    static let palette: [(Color, Color)] = [
        (Color(red: 0.07, green: 0.07, blue: 0.07), .white),
        (Color(red: 0.91, green: 0.88, blue: 0.80), Color(red: 0.12, green: 0.10, blue: 0.08)),
        (Color(red: 0.45, green: 0.12, blue: 0.14), .white),
        (Color(red: 0.13, green: 0.25, blue: 0.23), .white),
        (Color(red: 0.16, green: 0.22, blue: 0.38), .white),
        (Color(red: 0.55, green: 0.42, blue: 0.24), .white),
    ]

    static func colors(forID id: String) -> (Color, Color) {
        let hash = id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[hash % palette.count]
    }

    static func colors(for book: Book) -> (Color, Color) {
        colors(forID: book.id)
    }

    static func colors(for book: APIClient.RemoteBook) -> (Color, Color) {
        colors(forID: book.id)
    }
}

struct BookCoverView: View {
    private let title: String
    private let coverID: String
    var width: CGFloat = 44
    var height: CGFloat = 58

    init(title: String, coverID: String, width: CGFloat = 44, height: CGFloat = 58) {
        self.title = title
        self.coverID = coverID
        self.width = width
        self.height = height
    }

    /// 本地 Seed 书（Profile 喜欢列表仍在用此签名）。
    init(book: Book, width: CGFloat = 44, height: CGFloat = 58) {
        self.init(title: book.title, coverID: book.id, width: width, height: height)
    }

    /// 远程书（/books 真数据）。
    init(book: APIClient.RemoteBook, width: CGFloat = 44, height: CGFloat = 58) {
        self.init(title: book.title, coverID: book.id, width: width, height: height)
    }

    /// 按书名长度预选字号，避免 minimumScaleFactor 的多轮 shrink-to-fit 测量（滚动卡顿源）。
    private var coverFontSize: CGFloat {
        let base = width * 0.3
        switch title.count {
        case ...4: return base
        case 5...8: return base * 0.85
        case 9...14: return base * 0.72
        default: return base * 0.6
        }
    }

    var body: some View {
        let colors = BookCover.colors(forID: coverID)
        Text(title)
            .font(.system(size: coverFontSize, weight: .semibold, design: .serif))
            .foregroundStyle(colors.1)
            .multilineTextAlignment(.center)
            .lineLimit(4)
            .padding(4)
            .frame(width: width, height: height)
            .background(colors.0,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct ReadingView: View {
    @EnvironmentObject private var store: BubuStore
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var viewModel = ReadingViewModel()

    var body: some View {
        NavigationStack {
            // 单层扁平 LazyVStack：分类标题与书行都是同层 item，
            // 懒加载真正按视口实现（嵌套 LazyVStack 会整段全量实现，112 本滚动卡顿主因）。
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("经典")
                            .font(DS.FontToken.pageTitle)
                        Spacer()
                        if viewModel.isOffline {
                            Button {
                                Task { await viewModel.retry() }
                            } label: {
                                Label("离线样本", systemImage: "arrow.clockwise")
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(DS.ColorToken.textSecondary)
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel("当前是离线样本，点此重新加载书单")
                        }
                    }
                    .padding(.bottom, 14)

                    SearchField(text: $viewModel.query, prompt: "搜书名、作者、简介")
                        .padding(.bottom, 14)

                    if !viewModel.isSearching {
                        continueCard
                            .padding(.bottom, 6)
                    }

                    if viewModel.isLoading && viewModel.books.isEmpty {
                        LoadingView(message: "正在翻书架…")
                            .dsCard()
                    } else if !viewModel.hasResults {
                        EmptyStateView(icon: "book.closed",
                                       title: "没找到这本书",
                                       message: "换个书名或作者试试。")
                            .dsCard()
                    } else {
                        ForEach(viewModel.sections, id: \.layer) { section in
                            SectionHeader(title: section.layer)
                                .padding(.top, 16)
                                .padding(.bottom, 6)
                            ForEach(section.books) { book in
                                NavigationLink {
                                    destination(for: book)
                                } label: {
                                    BookRowView(book: book)
                                }
                                .buttonStyle(.plain)
                                if book.id != section.books.last?.id {
                                    Divider()
                                        .overlay(DS.ColorToken.separator)
                                        .padding(.leading, 60)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
            .background(DS.ColorToken.background)
            .toolbar(.hidden, for: .navigationBar)
            .task { await viewModel.load() }
            .refreshable { await viewModel.retry() }
        }
    }

    @ViewBuilder
    private func destination(for book: ReadingDisplayBook) -> some View {
        if let remote = book.remote {
            BookDetailView(book: remote)
        } else if let local = book.local {
            BookDetailView(book: local)
        } else {
            EmptyStateView(icon: "book.closed",
                           title: "这本书打不开",
                           message: "下拉刷新书单再试试。")
        }
    }

}

/// 书行独立 View + Equatable，SwiftUI 可跳过未变行重建。
private struct BookRowView: View, Equatable {
    let book: ReadingDisplayBook

    var body: some View {
        HStack(spacing: 16) {
            BookCoverView(title: book.title, coverID: book.id)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text(book.subtitle)
                    .font(DS.FontToken.caption)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(book.title)，\(book.subtitle)")
    }
}

extension ReadingView {
    // MARK: 继续读（真记录，不造假进度）

    private var lastRead: (bookId: String, bookTitle: String,
                           chapterId: String, chapterTitle: String)? {
        // 未登录不记录也不展示最近阅读（旧版本地记录不外露）。
        guard store.isLoggedIn,
              let bookId = store.lastRead["bookId"], !bookId.isEmpty,
              let bookTitle = store.lastRead["bookTitle"], !bookTitle.isEmpty,
              let chapterId = store.lastRead["chapterId"], !chapterId.isEmpty,
              let chapterTitle = store.lastRead["chapterTitle"], !chapterTitle.isEmpty
        else { return nil }
        return (bookId, bookTitle, chapterId, chapterTitle)
    }

    @ViewBuilder
    private var continueCard: some View {
        if let last = lastRead {
            NavigationLink {
                continueDestination(last)
            } label: {
                continueLabel(eyebrow: "继续读",
                              headline: "\(last.bookTitle) · \(last.chapterTitle)",
                              sub: "接着上次读到的地方")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("继续读\(last.bookTitle)\(last.chapterTitle)")
        } else {
            NavigationLink {
                firstChapterDestination
            } label: {
                continueLabel(eyebrow: "开始读",
                              headline: "道德经 · 第一章",
                              sub: "道可道，非常道。")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("开始读道德经第一章")
        }
    }

    /// 上次读的是本地兜底章节就走本地内容，否则按远程 id 拉原文。
    @ViewBuilder
    private func continueDestination(
        _ last: (bookId: String, bookTitle: String, chapterId: String, chapterTitle: String)
    ) -> some View {
        if let book = SeedData.books.first(where: { $0.id == last.bookId }),
           let chapter = book.chapters.first(where: { $0.id == last.chapterId }) {
            ChapterView(book: book, chapter: chapter)
        } else {
            ChapterView(bookId: last.bookId, bookTitle: last.bookTitle,
                        chapterId: last.chapterId, chapterTitle: last.chapterTitle)
        }
    }

    /// 无阅读记录时的入口：在线走远程道德经第一章（chapterId 传空，阅读页自行解析首章），
    /// 离线/未加载完走本地 Seed 道德经第一章。
    @ViewBuilder
    private var firstChapterDestination: some View {
        if let remote = viewModel.remoteBook(titled: "道德经") {
            ChapterView(bookId: remote.id, bookTitle: remote.title,
                        chapterId: "", chapterTitle: "第一章")
        } else {
            let seed = seedDaodejing
            ChapterView(book: seed.book, chapter: seed.chapter)
        }
    }

    private var seedDaodejing: (book: Book, chapter: Chapter) {
        let book = SeedData.books.first { $0.id == "daodejing" } ?? SeedData.books[0]
        let chapter = book.chapters.first
            ?? Chapter(id: "daodejing-0", title: "第一章",
                       original: "道可道，非常道。", plain: "")
        return (book, chapter)
    }

    private func continueLabel(eyebrow: String, headline: String, sub: String) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(eyebrow)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
                Text(headline)
                    .font(DS.FontToken.title)
                    .foregroundStyle(DS.ColorToken.textPrimary)
                    .lineLimit(1)
                Text(sub)
                    .font(.system(size: 14, design: .serif))
                    .foregroundStyle(DS.ColorToken.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image("mountain")
                .resizable()
                .scaledToFill()
                .frame(width: 86, height: 86)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
        }
        .dsCard()
    }
}

/// 书详情：远程书拉章节目录（几百章 LazyVStack 流畅滚动），本地 Seed 书直接列本地章节。
struct BookDetailView: View {
    private enum Source {
        case remote(APIClient.RemoteBook)
        case local(Book)
    }

    private let source: Source
    @EnvironmentObject private var store: BubuStore
    @State private var chapters: [APIClient.ChapterMeta] = []
    @State private var isLoadingChapters: Bool
    @State private var chaptersFailed = false

    init(book: APIClient.RemoteBook) {
        source = .remote(book)
        _isLoadingChapters = State(initialValue: true)
    }

    init(book: Book) {
        source = .local(book)
        _isLoadingChapters = State(initialValue: false)
    }

    private var title: String {
        switch source {
        case .remote(let book): return book.title
        case .local(let book): return book.title
        }
    }

    private var coverID: String {
        switch source {
        case .remote(let book): return book.id
        case .local(let book): return book.id
        }
    }

    private var metaLine: String {
        switch source {
        case .remote(let book):
            return [book.layer, book.author ?? ""]
                .filter { !$0.isEmpty }.joined(separator: " · ")
        case .local(let book):
            return [book.layer, book.author]
                .filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    private var intro: String {
        switch source {
        case .remote(let book): return book.intro ?? ""
        case .local(let book): return book.intro
        }
    }

    private var chapterCount: Int {
        switch source {
        case .remote: return chapters.count
        case .local(let book): return book.chapters.count
        }
    }

    var body: some View {
        ScrollView {
            // 单层扁平 LazyVStack：章节行与头部同层，几百章按视口懒实现；
            // 不再嵌套 LazyVStack + 整卡 dsCard 阴影（离屏渲染卡顿）。
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 18) {
                    BookCoverView(title: title, coverID: coverID, width: 72, height: 96)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.system(size: 24, weight: .bold, design: .serif))
                        Text(metaLine)
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        if !intro.isEmpty {
                            Text(intro)
                                .font(DS.FontToken.body)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if chapterCount > 0 {
                            Text("\(chapterCount) 章")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .dsCard()
                .padding(.bottom, 14)

                SectionHeader(title: "章节")
                    .padding(.bottom, 4)
                chapterList
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadChapters() }
    }

    @ViewBuilder
    private var chapterList: some View {
        switch source {
        case .local(let book):
            ForEach(book.chapters) { chapter in
                NavigationLink {
                    ChapterView(book: book, chapter: chapter)
                } label: {
                    chapterRow(title: chapter.title,
                               isLiked: store.isLoggedIn && store.favorites.contains(chapter.id))
                }
                .buttonStyle(.plain)
                if chapter.id != book.chapters.last?.id {
                    Divider().overlay(DS.ColorToken.separator)
                }
            }
        case .remote(let book):
            if isLoadingChapters && chapters.isEmpty {
                LoadingView(message: "正在翻目录…")
            } else if chaptersFailed && chapters.isEmpty {
                EmptyStateView(icon: "wifi.exclamationmark",
                               title: "目录没拉下来",
                               message: "网络不顺，稍后再试。",
                               actionTitle: "重试") {
                    Task { await loadChapters() }
                }
            } else if chapters.isEmpty {
                EmptyStateView(icon: "book.closed",
                               title: "这一本还没有章节",
                               message: "换一本先读着。")
            } else {
                ForEach(chapters) { chapter in
                    NavigationLink {
                        ChapterView(book: book, chapter: chapter)
                    } label: {
                        chapterRow(title: chapter.title,
                                   isLiked: store.isLoggedIn && store.favorites.contains(chapter.id))
                    }
                    .buttonStyle(.plain)
                    if chapter.id != chapters.last?.id {
                        Divider().overlay(DS.ColorToken.separator)
                    }
                }
            }
        }
    }

    private func chapterRow(title: String, isLiked: Bool) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(DS.FontToken.body)
                .foregroundStyle(DS.ColorToken.textPrimary)
                .lineLimit(1)
            Spacer()
            if isLiked {
                Image(systemName: "heart.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ColorToken.brandRed)
                    .accessibilityLabel("已喜欢")
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.ColorToken.textSecondary.opacity(0.6))
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }

    @MainActor
    private func loadChapters() async {
        guard case .remote(let book) = source, chapters.isEmpty else { return }
        isLoadingChapters = true
        chaptersFailed = false
        defer { isLoadingChapters = false }
        do {
            let script = UserDefaults.standard.string(forKey: "reading.script") ?? "simp"
            let metas = try await APIClient.shared.chapters(bookId: book.id, script: script)
            chapters = metas.sorted { $0.sort < $1.sort }
        } catch {
            if !Task.isCancelled { chaptersFailed = true }
        }
    }
}

/// 阅读页（build 7 精修，参考 YouVersion）：
/// 字号/行距/背景（白·米黄·夜间）设置持久化，目录抽屉，上一章/下一章，
/// 进度百分比，点按上下半屏翻页，选中文字高亮（UITextView 桥接），
/// 笔记/感想，分享卡片图。远程章节拉后端原文并同步高亮/笔记；
/// 本地 Seed 章节不拉接口，登录后高亮/笔记存本机 UserDefaults。
/// 未登录只读：点喜欢（只有爱心）/高亮/笔记弹登录，不本地保存，
/// 也不记录最近阅读。喜欢同步后端并写 favoriteMeta 供离线展示。

// MARK: - 阅读主题与高亮色

enum ReadingTheme: String, CaseIterable {
    /// 跟随系统（默认）：系统深色用夜间，浅色用白。
    case system
    case white
    case sepia
    case night

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .white: return "白"
        case .sepia: return "米黄"
        case .night: return "夜间"
        }
    }

    /// 把「跟随系统」按当前系统深/浅解析成具体主题；
    /// 其余三档原样。阅读页所有颜色都走解析后的主题。
    func resolved(dark: Bool) -> ReadingTheme {
        self == .system ? (dark ? .night : .white) : self
    }

    var isNight: Bool { self == .night }

    var background: Color {
        switch self {
        case .system, .white: return .white
        case .sepia: return Color(red: 0.965, green: 0.929, blue: 0.847)
        case .night: return Color(red: 0.07, green: 0.07, blue: 0.08)
        }
    }

    /// 卡片 / 按钮底（比页面底略深或略浅一档）。
    var surface: Color {
        switch self {
        case .system, .white: return Color.black.opacity(0.045)
        case .sepia: return Color(red: 0.99, green: 0.973, blue: 0.91)
        case .night: return Color(red: 0.135, green: 0.135, blue: 0.145)
        }
    }

    var text: Color {
        switch self {
        case .system, .white: return Color(red: 0.09, green: 0.09, blue: 0.09)
        case .sepia: return Color(red: 0.23, green: 0.18, blue: 0.12)
        case .night: return Color(red: 0.85, green: 0.82, blue: 0.76)
        }
    }

    var secondaryText: Color {
        switch self {
        case .system, .white: return Color(red: 0.45, green: 0.45, blue: 0.47)
        case .sepia: return Color(red: 0.48, green: 0.41, blue: 0.30)
        case .night: return Color(red: 0.56, green: 0.54, blue: 0.50)
        }
    }

    var separator: Color {
        switch self {
        case .system, .white: return Color.black.opacity(0.08)
        case .sepia: return Color(red: 0.45, green: 0.36, blue: 0.22).opacity(0.18)
        case .night: return Color.white.opacity(0.10)
        }
    }

    var uiBackground: UIColor {
        switch self {
        case .system, .white: return .white
        case .sepia: return UIColor(red: 0.965, green: 0.929, blue: 0.847, alpha: 1)
        case .night: return UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)
        }
    }

    var uiSecondaryText: UIColor {
        switch self {
        case .system, .white: return UIColor(red: 0.45, green: 0.45, blue: 0.47, alpha: 1)
        case .sepia: return UIColor(red: 0.48, green: 0.41, blue: 0.30, alpha: 1)
        case .night: return UIColor(red: 0.56, green: 0.54, blue: 0.50, alpha: 1)
        }
    }

    /// UITextView 正文色（与 text 对应）。
    var uiText: UIColor {
        switch self {
        case .system, .white: return UIColor(red: 0.09, green: 0.09, blue: 0.09, alpha: 1)
        case .sepia: return UIColor(red: 0.23, green: 0.18, blue: 0.12, alpha: 1)
        case .night: return UIColor(red: 0.85, green: 0.82, blue: 0.76, alpha: 1)
        }
    }
}

private struct HighlightColorOption: Identifiable {
    let name: String
    let uiColor: UIColor
    let color: Color
    /// 夜间底色：压暗饱和度，配浅色字不刺眼。
    let nightUIColor: UIColor
    var nightColor: Color { Color(uiColor: nightUIColor) }
    var id: String { name }
}

private enum HighlightPalette {
    static let options: [HighlightColorOption] = [
        HighlightColorOption(
            name: "yellow",
            uiColor: UIColor(red: 1.0, green: 0.914, blue: 0.643, alpha: 1),
            color: Color(red: 1.0, green: 0.914, blue: 0.643),
            nightUIColor: UIColor(red: 0.45, green: 0.36, blue: 0.10, alpha: 1)),
        HighlightColorOption(
            name: "green",
            uiColor: UIColor(red: 0.80, green: 0.92, blue: 0.75, alpha: 1),
            color: Color(red: 0.80, green: 0.92, blue: 0.75),
            nightUIColor: UIColor(red: 0.16, green: 0.34, blue: 0.18, alpha: 1)),
        HighlightColorOption(
            name: "pink",
            uiColor: UIColor(red: 0.98, green: 0.83, blue: 0.88, alpha: 1),
            color: Color(red: 0.98, green: 0.83, blue: 0.88),
            nightUIColor: UIColor(red: 0.42, green: 0.18, blue: 0.24, alpha: 1)),
        HighlightColorOption(
            name: "blue",
            uiColor: UIColor(red: 0.78, green: 0.89, blue: 0.96, alpha: 1),
            color: Color(red: 0.78, green: 0.89, blue: 0.96),
            nightUIColor: UIColor(red: 0.14, green: 0.26, blue: 0.42, alpha: 1)),
    ]

    static func uiColor(for name: String, night: Bool = false) -> UIColor {
        let option = options.first { $0.name == name } ?? options[0]
        return night ? option.nightUIColor : option.uiColor
    }

    static func color(for name: String, night: Bool = false) -> Color {
        let option = options.first { $0.name == name } ?? options[0]
        return night ? option.nightColor : option.color
    }
}

// MARK: - 阅读页内部模型（远程 API 与本地兜底统一）

/// id 是本地稳定标识（Identifiable 用，永不为空）；backendId 是后端 id，
/// 后端 POST 只回 ok 时为空，删除时靠 quote/body 标识。
private struct HighlightItem: Identifiable, Codable, Equatable {
    var id: String
    var backendId: String = ""
    var bookId: String
    var chapterId: String
    var quote: String
    var color: String
    /// 整章原文 UTF-16 偏移锚点（同句多处分别高亮/点按命中）；旧数据 nil 按 quote 定位。
    var startOffset: Int? = nil
    var endOffset: Int? = nil
}

private struct NoteItem: Identifiable, Codable, Equatable {
    var id: String
    var backendId: String = ""
    var bookId: String
    var chapterId: String
    var body: String
    /// 锚定的选区引文（选中文字写笔记）；章级感想 nil。
    var quote: String? = nil
}

private struct TocItem: Identifiable, Equatable {
    let id: String
    let title: String
}

/// 本地 Seed 章节的高亮/笔记存本机（远程章节走后端，不进这里）；
/// 只在登录后读写，未登录不落盘也不展示。
private enum ReadingLocalStore {
    private static let highlightsKey = "reading.localHighlights"
    private static let notesKey = "reading.localNotes"

    static func loadHighlights() -> [HighlightItem] { load(highlightsKey) ?? [] }
    static func saveHighlights(_ items: [HighlightItem]) { save(items, highlightsKey) }
    static func loadNotes() -> [NoteItem] { load(notesKey) ?? [] }
    static func saveNotes(_ items: [NoteItem]) { save(items, notesKey) }
    private static func load<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - 阅读页


/// 章节朗读（系统 TTS）。
final class SpeechController: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var speaking = false
    private let synth = AVSpeechSynthesizer()
    override init() { super.init(); synth.delegate = self }
    func toggle(text: String) {
        if speaking { stop(); return }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = 0.48
        speaking = true
        synth.speak(u)
    }
    func stop() { synth.stopSpeaking(at: .immediate); speaking = false }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speaking = false }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speaking = false }
    }
}

/// 原文 / 白话 / 对照：对照 = 逐段交替（一段原文紧跟它对应的白话，build 11）；
/// 白话模式只显示白话，高亮锚点基于原文，故白话下禁用选字高亮，
/// 切回原文/对照高亮原样恢复。
private enum ReadingTextMode: String, CaseIterable {
    case original, plain, both

    var title: String {
        switch self {
        case .original: return "原文"
        case .plain: return "白话"
        case .both: return "对照"
        }
    }
}

struct ChapterView: View {
    private let bookId: String
    private let bookTitle: String
    /// 本地 Seed 全书章节（非空即本地兜底，不拉接口）；远程为空，目录靠接口拉。
    private let localChapters: [Chapter]

    @EnvironmentObject private var store: BubuStore
    @StateObject private var speech = SpeechController()

    // 阅读设置（UserDefaults 持久化，跨书跨章共用）
    @AppStorage("reading.fontSize") private var fontSize: Double = 19
    @AppStorage("reading.lineSpacing") private var lineSpacing: Double = 10
    /// 默认跟随系统（build 11）：系统深色阅读页自动夜间。
    @AppStorage("reading.theme") private var themeRaw: String = ReadingTheme.system.rawValue
    /// 旧版默认白底迁移标记：老用户没改过背景（存的是 white）一次性切到跟随系统。
    @AppStorage("reading.themeSystemMigrated") private var themeMigrated = false
    /// 简/繁：simp 简体（默认，后端 OpenCC 转换）/ trad 繁体原文。
    @AppStorage("reading.script") private var scriptRaw: String = "simp"
    /// 原文/白话/对照，默认对照（逐段交替）。
    @AppStorage("reading.textMode") private var textModeRaw: String = ReadingTextMode.both.rawValue

    @State private var original: String?
    @State private var plain: String?
    @State private var isLoading: Bool
    @State private var loadFailed = false
    /// 实际章节 id/标题：chapterId 传空时（道德经第一章入口）加载时解析为首章后回填。
    @State private var resolvedChapterId: String
    @State private var resolvedChapterTitle: String
    @State private var metas: [APIClient.ChapterMeta] = []
    @State private var didInitialLoad = false

    @State private var highlights: [HighlightItem] = []
    @State private var notes: [NoteItem] = []

    @State private var selectedQuote: String?
    /// 选区在整章原文中的 UTF-16 范围（高亮锚点）。
    @State private var selectionRange: NSRange?
    @State private var selectedColor = "yellow"
    @State private var selectionClearToken = 0
    /// 点按命中的已有高亮（弹改色/笔记/删除操作条）。
    @State private var activeHighlight: HighlightItem?
    /// 顶/底工具栏显隐（点正文切换，YouVersion 式）。
    @State private var chromeVisible = true
    /// 写笔记时锚定的引文（选中文字/点高亮进来时带上）。
    @State private var noteQuote: String?
    @State private var showNotes = false
    @State private var showHighlights = false
    /// 进度条拖动 -> 正文滚动指令（token 递增触发）。
    @State private var scrollCommand: (token: Int, fraction: Double) = (0, 0)
    /// 高亮/笔记列表点条目 -> 正文定位指令。
    @State private var jumpCommand: (token: Int, quote: String) = (0, "")
    /// 未登录时暂存的高亮/笔记意图，登录成功后自动续上。
    @State private var pendingQuote: String?
    @State private var pendingRange: NSRange?
    @State private var pendingColor = "yellow"
    @State private var pendingNoteSave = false

    @State private var showSettings = false
    @State private var showToc = false
    @State private var showNoteEditor = false
    @State private var showLogin = false
    @State private var noteDraft = ""
    @State private var loginPrompt: String?
    @Environment(\.colorScheme) private var colorScheme
    @State private var toast: String?
    @State private var sharePayload: SharePayload?

    @State private var scrollFraction: Double = 0
    @State private var progressPercent = 0

    private init(bookId: String, bookTitle: String,
                 chapterId: String, chapterTitle: String,
                 localChapters: [Chapter],
                 localOriginal: String?, localPlain: String?) {
        self.bookId = bookId
        self.bookTitle = bookTitle
        self.localChapters = localChapters
        _original = State(initialValue: localOriginal)
        _plain = State(initialValue: localPlain)
        _isLoading = State(initialValue: localOriginal == nil)
        _resolvedChapterId = State(initialValue: chapterId)
        _resolvedChapterTitle = State(initialValue: chapterTitle)
    }

    /// 本地 Seed 章节（Profile 喜欢列表仍在用此签名）。
    init(book: Book, chapter: Chapter) {
        self.init(bookId: book.id, bookTitle: book.title,
                  chapterId: chapter.id, chapterTitle: chapter.title,
                  localChapters: book.chapters,
                  localOriginal: chapter.original, localPlain: chapter.plain)
    }

    /// 远程章节（章节目录点进）。
    init(book: APIClient.RemoteBook, chapter: APIClient.ChapterMeta) {
        self.init(bookId: book.id, bookTitle: book.title,
                  chapterId: chapter.id, chapterTitle: chapter.title,
                  localChapters: [],
                  localOriginal: nil, localPlain: nil)
    }

    /// 按 id 直达远程章节（继续读卡 / 喜欢 meta）。chapterId 传空表示该书第一章，加载时解析。
    init(bookId: String, bookTitle: String, chapterId: String, chapterTitle: String) {
        self.init(bookId: bookId, bookTitle: bookTitle,
                  chapterId: chapterId, chapterTitle: chapterTitle,
                  localChapters: [],
                  localOriginal: nil, localPlain: nil)
    }

    private var isLocal: Bool { !localChapters.isEmpty }
    private var theme: ReadingTheme {
        (ReadingTheme(rawValue: themeRaw) ?? .system)
            .resolved(dark: colorScheme == .dark)
    }
    private var originalText: String { original ?? "" }
    /// 本章有没有白话。没有就不给假开关，显示「白话生成中」。
    private var hasPlain: Bool {
        !(plain?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
    private var textMode: ReadingTextMode {
        ReadingTextMode(rawValue: textModeRaw) ?? .both
    }
    /// 实际显示模式：白话没生成好时一律原文。
    private var effectiveMode: ReadingTextMode {
        hasPlain ? textMode : .original
    }
    /// 喜欢（爱心）状态：未登录永远不亮，旧版本地记录不外露。
    private var isLiked: Bool {
        store.isLoggedIn && !resolvedChapterId.isEmpty
            && store.favorites.contains(resolvedChapterId)
    }

    private var tocItems: [TocItem] {
        if isLocal {
            return localChapters.map { TocItem(id: $0.id, title: $0.title) }
        }
        return metas.map { TocItem(id: $0.id, title: $0.title) }
    }

    private var currentIndex: Int? {
        tocItems.firstIndex { $0.id == resolvedChapterId }
    }

    private var previousItem: TocItem? {
        guard let index = currentIndex, index > 0 else { return nil }
        return tocItems[index - 1]
    }

    private var nextItem: TocItem? {
        guard let index = currentIndex, index + 1 < tocItems.count else { return nil }
        return tocItems[index + 1]
    }

    /// 整体进度 = (当前章序 + 本章滚动进度) / 总章数；目录未拉到时只算滚动。
    private var overallProgress: Double {
        let count = tocItems.count
        guard count > 0, let index = currentIndex else { return scrollFraction }
        return min(max((Double(index) + scrollFraction) / Double(count), 0), 1)
    }

    private var chapterProgressText: String {
        if let index = currentIndex, !tocItems.isEmpty {
            return "第 \(index + 1)/\(tocItems.count) 章"
        }
        return resolvedChapterTitle
    }

    private var firstSentence: String {
        let sentences = Self.splitSentences(
            originalText.trimmingCharacters(in: .whitespacesAndNewlines))
        let sentence = sentences.first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return String(sentence.prefix(120))
    }

    /// 选区是否正好压在一条已有高亮上（范围重叠或引文相同）。
    private var selectedExistingHighlight: HighlightItem? {
        if let range = selectionRange {
            if let hit = highlights.first(where: { item in
                guard item.chapterId == resolvedChapterId,
                      let r = resolvedRange(for: item) else { return false }
                return NSIntersectionRange(r, range).length > 0
            }) { return hit }
        }
        guard let quote = selectedQuote?.trimmingCharacters(in: .whitespacesAndNewlines),
              !quote.isEmpty else { return nil }
        return highlights.first {
            $0.chapterId == resolvedChapterId
                && $0.quote.trimmingCharacters(in: .whitespacesAndNewlines) == quote
        }
    }

    static func splitSentences(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        let terminators: Set<Character> = ["。", "！", "？", "；", "…", ".", "!", "?", ";"]
        for character in text {
            current.append(character)
            if terminators.contains(character) {
                result.append(current)
                current = ""
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// 简繁互转（仅用于高亮引文跨简/繁显示时定位；正文转换在后端 OpenCC）。
    static func convertScript(_ text: String, toSimplified: Bool) -> String {
        let mutable = NSMutableString(string: text)
        let transform = toSimplified ? "Hant-Hans" : "Hans-Hant"
        CFStringTransform(mutable, nil, transform as CFString, false)
        return mutable as String
    }

    /// 高亮在当前显示文本中的范围：优先偏移锚点（校验引文对得上，
    /// 简繁切换时引文互转后再比），对不上退回引文搜索（跳过已被别条占用的出现处）。
    private func resolvedRange(for item: HighlightItem,
                               occupied: [NSRange] = []) -> NSRange? {
        let nsText = originalText as NSString
        if let start = item.startOffset, let end = item.endOffset,
           start >= 0, end > start, end <= nsText.length {
            let range = NSRange(location: start, length: end - start)
            let slice = nsText.substring(with: range)
            if slice == item.quote
                || Self.convertScript(slice, toSimplified: true)
                    == Self.convertScript(item.quote, toSimplified: true) {
                return range
            }
        }
        for candidate in [item.quote,
                          Self.convertScript(item.quote, toSimplified: scriptRaw == "simp")] {
            guard !candidate.isEmpty else { continue }
            var search = NSRange(location: 0, length: nsText.length)
            while search.length > 0 {
                let found = nsText.range(of: candidate, options: [], range: search)
                if found.location == NSNotFound { break }
                if !occupied.contains(where: {
                    NSIntersectionRange($0, found).length > 0
                }) { return found }
                let next = found.location + max(found.length, 1)
                if next >= nsText.length { break }
                search = NSRange(location: next, length: nsText.length - next)
            }
        }
        return nil
    }

    /// 显示文本 + 原文段映射：对照模式逐段交替后，显示偏移 ≠ 原文偏移，
    /// 选区/高亮点按靠 segments 把显示范围换回原文范围（锚点不变）。
    struct ReadingDisplay {
        let text: NSAttributedString
        /// (原文范围, 显示范围)，只含原文段，按显示顺序。
        let segments: [(original: NSRange, display: NSRange)]
    }

    /// 原文分段：按换行切段，保留每段在原文中的 UTF-16 范围（跳过空段）。
    private func originalParagraphs() -> [NSRange] {
        let ns = originalText as NSString
        var ranges: [NSRange] = []
        var start = 0
        while start <= ns.length {
            let rest = NSRange(location: start, length: ns.length - start)
            let newline = ns.range(of: "\n", options: [], range: rest)
            let end = newline.location == NSNotFound ? ns.length : newline.location
            let range = NSRange(location: start, length: end - start)
            if !ns.substring(with: range)
                .trimmingCharacters(in: .whitespaces).isEmpty {
                ranges.append(range)
            }
            if newline.location == NSNotFound { break }
            start = newline.location + 1
        }
        return ranges.isEmpty && ns.length > 0
            ? [NSRange(location: 0, length: ns.length)] : ranges
    }

    /// 白话分段：优先空行分段，没有空行退回单换行。
    private func plainParagraphs() -> [String] {
        guard let plain else { return [] }
        let byBlank = plain.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if byBlank.count > 1 { return byBlank }
        return plain.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// 把一段原文范围在句末标点处近中点切两半（段数对齐用）；切不动返回 nil。
    private func splitOriginalRange(_ range: NSRange) -> (NSRange, NSRange)? {
        let ns = originalText as NSString
        let text = ns.substring(with: range) as NSString
        let terminators: Set<unichar> = [0x3002, 0xFF01, 0xFF1F, 0xFF1B, 0x2026]
        var best: Int?
        for i in 0..<text.length where terminators.contains(text.character(at: i)) {
            let cut = i + 1
            guard cut > 8, cut < text.length - 8 else { continue }
            if best == nil
                || abs(cut - text.length / 2) < abs((best ?? 0) - text.length / 2) {
                best = cut
            }
        }
        guard let cut = best else { return nil }
        return (NSRange(location: range.location, length: cut),
                NSRange(location: range.location + cut,
                        length: range.length - cut))
    }

    /// 把一段白话在句末标点处近中点切两半；切不动返回 nil。
    private func splitPlainParagraph(_ text: String) -> (String, String)? {
        let ns = text as NSString
        let terminators: Set<unichar> = [0x3002, 0xFF01, 0xFF1F, 0xFF1B, 0x2026]
        var best: Int?
        for i in 0..<ns.length where terminators.contains(ns.character(at: i)) {
            let cut = i + 1
            guard cut > 8, cut < ns.length - 8 else { continue }
            if best == nil
                || abs(cut - ns.length / 2) < abs((best ?? 0) - ns.length / 2) {
                best = cut
            }
        }
        guard let cut = best else { return nil }
        let head = ns.substring(to: cut)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let tail = ns.substring(from: cut)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return head.isEmpty || tail.isEmpty ? nil : (head, tail)
    }

    /// 段落对齐分组：先把段数悬殊的一边按句切分拉近（防整章一段
    /// 对多段白话又堆一起），再按累计长度比例把原文段与白话段分组，
    /// 每组内容互相对应，显示时组内原文在前、白话紧跟。
    private func alignedGroups()
        -> [(original: [NSRange], plain: [String])] {
        var original = originalParagraphs()
        var plain = plainParagraphs()
        guard !original.isEmpty, !plain.isEmpty else {
            return [(original, plain)]
        }
        var guardCount = 0
        while original.count * 2 < plain.count, guardCount < 400 {
            guardCount += 1
            guard let index = original.indices.max(by: {
                original[$0].length < original[$1].length
            }), let (a, b) = splitOriginalRange(original[index]) else { break }
            original.replaceSubrange(index...index, with: [a, b])
        }
        guardCount = 0
        while plain.count * 2 < original.count, guardCount < 400 {
            guardCount += 1
            guard let index = plain.indices.max(by: {
                (plain[$0] as NSString).length < (plain[$1] as NSString).length
            }), let (a, b) = splitPlainParagraph(plain[index]) else { break }
            plain.replaceSubrange(index...index, with: [a, b])
        }
        let totalOriginal = max(original.reduce(0) { $0 + $1.length }, 1)
        let totalPlain = max(plain.reduce(0) {
            $0 + ($1 as NSString).length
        }, 1)
        var groups: [(original: [NSRange], plain: [String])] = []
        var i = 0, j = 0
        var usedOriginal = 0, usedPlain = 0
        while i < original.count || j < plain.count {
            var groupOriginal: [NSRange] = []
            var groupPlain: [String] = []
            if i < original.count {
                groupOriginal.append(original[i])
                usedOriginal += original[i].length
                i += 1
            }
            if j < plain.count {
                groupPlain.append(plain[j])
                usedPlain += (plain[j] as NSString).length
                j += 1
            }
            // 累计比例落后的一边继续并入本组，直到两边进度接近。
            var progressed = true
            while progressed {
                progressed = false
                let fractionOriginal = Double(usedOriginal) / Double(totalOriginal)
                let fractionPlain = Double(usedPlain) / Double(totalPlain)
                if fractionOriginal < fractionPlain - 0.02, i < original.count {
                    groupOriginal.append(original[i])
                    usedOriginal += original[i].length
                    i += 1
                    progressed = true
                } else if fractionPlain < fractionOriginal - 0.02,
                          j < plain.count {
                    groupPlain.append(plain[j])
                    usedPlain += (plain[j] as NSString).length
                    j += 1
                    progressed = true
                }
            }
            groups.append((groupOriginal, groupPlain))
        }
        return groups
    }

    /// 整章富文本（单个 UITextView 渲染，TextKit 按视口增量布局）：
    /// 原文：正文 + 高亮底色 + 笔记下划线；
    /// 对照：一段原文紧跟对应白话逐段交替，白话小一号灰字带左缩进，
    /// 原文段仍可选中高亮（segments 映射回原文锚点）；
    /// 白话：只白话，不涂高亮，选字高亮禁用，切回即恢复。
    private func readingDisplay() -> ReadingDisplay {
        let size = CGFloat(fontSize)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = CGFloat(lineSpacing)
        style.paragraphSpacing = size * 0.7
        style.alignment = .justified
        style.firstLineHeadIndent = size * 2
        let baseFont = UIFont.systemFont(ofSize: size)
        let font: UIFont
        if let descriptor = baseFont.fontDescriptor.withDesign(.serif) {
            font = UIFont(descriptor: descriptor, size: size)
        } else {
            font = baseFont
        }
        let originalAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: theme.uiText,
            .paragraphStyle: style,
        ]
        if effectiveMode == .plain, let plain {
            let plainStyle = NSMutableParagraphStyle()
            plainStyle.lineSpacing = CGFloat(lineSpacing)
            plainStyle.paragraphSpacing = size * 0.7
            return ReadingDisplay(
                text: NSAttributedString(string: plain, attributes: [
                    .font: UIFont.systemFont(ofSize: size),
                    .foregroundColor: theme.uiText,
                    .paragraphStyle: plainStyle,
                ]),
                segments: [])
        }

        let result = NSMutableAttributedString()
        var segments: [(original: NSRange, display: NSRange)] = []
        let nsOriginal = originalText as NSString

        if effectiveMode == .both, hasPlain {
            let groups = alignedGroups()
            let plainStyle = NSMutableParagraphStyle()
            plainStyle.lineSpacing = CGFloat(lineSpacing) * 0.7
            plainStyle.paragraphSpacing = size * 0.9
            plainStyle.headIndent = size * 1.2
            plainStyle.firstLineHeadIndent = size * 1.2
            let plainAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: max(size - 3, 13)),
                .foregroundColor: theme.uiSecondaryText,
                .paragraphStyle: plainStyle,
            ]
            for group in groups {
                for range in group.original {
                    let start = result.length
                    result.append(NSAttributedString(
                        string: nsOriginal.substring(with: range),
                        attributes: originalAttrs))
                    segments.append((
                        original: range,
                        display: NSRange(location: start,
                                         length: result.length - start)))
                    result.append(NSAttributedString(
                        string: "\n", attributes: originalAttrs))
                }
                for paragraph in group.plain {
                    result.append(NSAttributedString(
                        string: paragraph + "\n",
                        attributes: plainAttrs))
                }
            }
        } else {
            result.append(NSAttributedString(string: originalText,
                                             attributes: originalAttrs))
            segments = [(original: NSRange(location: 0, length: nsOriginal.length),
                         display: NSRange(location: 0, length: result.length))]
        }

        // 高亮/笔记下划线：原文范围经 segments 映射到显示范围逐段涂。
        let highlightTextColor = theme.isNight
            ? UIColor(red: 0.95, green: 0.92, blue: 0.85, alpha: 1)
            : UIColor(red: 0.16, green: 0.13, blue: 0.08, alpha: 1)
        var occupied: [NSRange] = []
        for item in highlights where item.chapterId == resolvedChapterId {
            guard let range = resolvedRange(for: item, occupied: occupied)
            else { continue }
            occupied.append(range)
            for piece in displayPieces(forOriginal: range, segments: segments) {
                result.addAttributes([
                    .backgroundColor: HighlightPalette.uiColor(
                        for: item.color, night: theme.isNight),
                    .foregroundColor: highlightTextColor,
                ], range: piece)
            }
        }
        for note in notes where note.chapterId == resolvedChapterId {
            guard let quote = note.quote, !quote.isEmpty else { continue }
            let probe = HighlightItem(id: note.id, bookId: bookId,
                                      chapterId: resolvedChapterId,
                                      quote: quote, color: "yellow")
            if let range = resolvedRange(for: probe) {
                for piece in displayPieces(forOriginal: range,
                                           segments: segments) {
                    result.addAttribute(.underlineStyle,
                                        value: NSUnderlineStyle.single.rawValue,
                                        range: piece)
                }
            }
        }
        return ReadingDisplay(text: result, segments: segments)
    }

    /// 原文范围 -> 显示范围碎片（跨段时每段一块）。
    private func displayPieces(
        forOriginal range: NSRange,
        segments: [(original: NSRange, display: NSRange)]
    ) -> [NSRange] {
        segments.compactMap { segment in
            let hit = NSIntersectionRange(segment.original, range)
            guard hit.length > 0 else { return nil }
            return NSRange(
                location: segment.display.location
                    + (hit.location - segment.original.location),
                length: hit.length)
        }
    }

    // MARK: 页面

    var body: some View { AnyView(contentWithLifecycle) }

    // 修饰链分段（每段 AnyView 擦除类型、独立 type-check，避免 body 表达式过复杂）：
    // baseContent（布局/overlay/动画）→ contentWithNav（导航栏）
    // → contentWithSheets（各 sheet）→ contentWithLifecycle（alert/task/onChange）。

    @ViewBuilder private var baseContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            if chromeVisible {
                header
                    .padding(.horizontal, DS.Spacing.page)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                // 原文/白话/对照切换（独立于标题的开目录手势）。
                if original != nil {
                    textModePicker
                        .padding(.horizontal, DS.Spacing.page)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            chapterContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.background.ignoresSafeArea())
        .overlay(alignment: .top) { if chromeVisible { progressBar } }
        .overlay(alignment: .bottom) { selectionBar }
        .overlay(alignment: .bottom) { highlightBar }
        .overlay(alignment: .bottom) { toastView }
    }

    private var baseContentAnimated: some View {
        AnyView(baseContent)
        .animation(.spring(response: 0.35, dampingFraction: 0.85),
                   value: selectedQuote)
        .animation(.spring(response: 0.35, dampingFraction: 0.85),
                   value: activeHighlight)
        .animation(.easeInOut(duration: 0.22), value: chromeVisible)
        .animation(.easeInOut(duration: 0.2), value: toast)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if chromeVisible { bottomBar }
        }
    }

    private var contentWithNav: some View {
        AnyView(baseContentAnimated)
        .navigationTitle(resolvedChapterTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(chromeVisible ? .visible : .hidden, for: .navigationBar)
        .toolbarBackground(theme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(theme.isNight ? .dark : .light, for: .navigationBar)
        .toolbar { readingToolbar }
    }

    private var contentWithSheets: some View {
        AnyView(contentWithNav)
        .sheet(isPresented: $showSettings) {
            ReadingSettingsView(fontSize: $fontSize,
                                lineSpacing: $lineSpacing,
                                themeRaw: $themeRaw,
                                scriptRaw: $scriptRaw,
                                textModeRaw: $textModeRaw,
                                hasPlain: hasPlain)
        }
        .sheet(isPresented: $showToc) {
            ChapterTocView(bookTitle: bookTitle,
                           items: tocItems,
                           currentId: resolvedChapterId,
                           theme: theme,
                           onSelect: { item in
                               showToc = false
                               switchChapter(to: item)
                           },
                           onRetry: {
                               Task { @MainActor in await loadToc() }
                           })
        }
        .sheet(isPresented: $showNoteEditor) {
            NoteEditorView(draft: $noteDraft,
                           chapterTitle: resolvedChapterTitle,
                           quote: noteQuote,
                           theme: theme,
                           onSave: { saveNote() })
        }
        .sheet(isPresented: $showNotes) { notesSheet }
        .sheet(isPresented: $showHighlights) { highlightsSheet }
        .sheet(isPresented: $showLogin) {
            LoginView()
        }
        .sheet(item: $sharePayload) { payload in
            ActivityView(items: [payload.image, payload.text])
        }
    }

    private var contentWithLifecycle: some View {
        AnyView(contentWithSheets)
        .alert("先登录", isPresented: Binding(
            get: { loginPrompt != nil },
            set: { if !$0 { loginPrompt = nil } }
        )) {
            Button("去登录") {
                loginPrompt = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    showLogin = true
                }
            }
            Button("先看看", role: .cancel) { loginPrompt = nil }
        } message: {
            Text(loginPrompt ?? "")
        }
        .task(id: toast) {
            guard toast != nil else { return }
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { toast = nil }
        }
        .task { await loadInitial() }
        .onAppear {
            if !themeMigrated {
                themeMigrated = true
                if themeRaw == ReadingTheme.white.rawValue {
                    themeRaw = ReadingTheme.system.rawValue
                }
            }
        }
        .onChange(of: textModeRaw) { _, newValue in
            // 切模式清选区/高亮操作条：锚点只对原文有效，
            // 切回原文/对照时高亮按原锚点重新涂上。
            clearSelection()
            activeHighlight = nil
            if ReadingTextMode(rawValue: newValue) == .plain, hasPlain {
                toast = "白话模式下不能选字高亮，切回原文即可"
            }
        }
        .onChange(of: scriptRaw) { _, _ in
            // 简/繁切换：远程章节按新 script 重拉正文与目录标题。
            guard !isLocal, didInitialLoad else { return }
            metas = []
            Task { @MainActor in
                await loadToc()
                await loadChapterContent()
            }
        }
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            if loggedIn {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    await afterLogin()
                }
            } else {
                // 退出账号后本章高亮/笔记立即清空，回只读态。
                highlights = []
                notes = []
                activeHighlight = nil
            }
        }
        .onDisappear { speech.stop() }
    }

    @ToolbarContentBuilder
    private var readingToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                showToc = true
                if metas.isEmpty, !isLocal {
                    Task { @MainActor in await loadToc() }
                }
            } label: {
                Image(systemName: "list.bullet")
            }
            .foregroundStyle(theme.text)
            .accessibilityLabel("目录")

            Button {
                showSettings = true
            } label: {
                Text("Aa")
                    .font(.system(size: 16, weight: .semibold))
            }
            .foregroundStyle(theme.text)
            .accessibilityLabel("阅读设置，字号行距背景")

            Button {
                toggleLike()
            } label: {
                Image(systemName: isLiked ? "heart.fill" : "heart")
            }
            .foregroundStyle(isLiked ? DS.ColorToken.brandRed : theme.text)
            .disabled(resolvedChapterId.isEmpty)
            .accessibilityLabel(isLiked ? "取消喜欢" : "喜欢本章")

            Button {
                showNotes = true
            } label: {
                Image(systemName: "square.and.pencil")
            }
            .foregroundStyle(theme.text)
            .accessibilityLabel("感想与笔记")

            Menu {
                Button {
                    // 白话模式朗读白话，其余朗读原文。
                    speech.toggle(text: effectiveMode == .plain
                                  ? (plain ?? originalText) : originalText)
                } label: {
                    Label(speech.speaking ? "停止朗读" : "听这一章",
                          systemImage: speech.speaking ? "stop.fill" : "play.fill")
                }
                .disabled(originalText.isEmpty)
                Button {
                    Task { @MainActor in shareCard(sentence: firstSentence) }
                } label: {
                    Label("分享卡片", systemImage: "square.and.arrow.up")
                }
                .disabled(originalText.isEmpty)
                Button {
                    showHighlights = true
                } label: {
                    Label("本章高亮", systemImage: "highlighter")
                }
                Button {
                    scriptRaw = scriptRaw == "simp" ? "trad" : "simp"
                } label: {
                    Label(scriptRaw == "simp" ? "切到繁体原文" : "切到简体",
                          systemImage: "character.book.closed")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .foregroundStyle(theme.text)
            .accessibilityLabel("更多：朗读、分享、高亮、简繁切换")
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(theme.separator)
                Rectangle()
                    .fill(DS.ColorToken.brandRed)
                    .frame(width: geo.size.width * overallProgress)
            }
        }
        .frame(height: 3)
        .accessibilityLabel("阅读进度 \(progressPercent)%")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(bookTitle) · \(resolvedChapterTitle)")
                .font(DS.FontToken.sub)
                .foregroundStyle(theme.secondaryText)
            Text(resolvedChapterTitle)
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(theme.text)
            HStack(spacing: 8) {
                Text("\(chapterProgressText) · 已读 \(progressPercent)%")
                if isLocal {
                    Text("离线样本")
                }
            }
            .font(DS.FontToken.caption)
            .foregroundStyle(theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            // 点章节标题开目录（YouVersion 式）。
            showToc = true
            if metas.isEmpty, !isLocal {
                Task { @MainActor in await loadToc() }
            }
        }
        .accessibilityLabel("\(bookTitle)，\(resolvedChapterTitle)，点按打开目录")
        .accessibilityAddTraits(.isButton)
    }

    /// 原文/白话/对照分段切换。白话没生成好时不给假开关，
    /// 只显示「白话生成中」的诚实状态。
    @ViewBuilder
    private var textModePicker: some View {
        if hasPlain {
            HStack(spacing: 4) {
                ForEach(ReadingTextMode.allCases, id: \.rawValue) { mode in
                    Button {
                        textModeRaw = mode.rawValue
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 13,
                                          weight: effectiveMode == mode
                                              ? .semibold : .regular))
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(effectiveMode == mode
                                        ? theme.text : Color.clear,
                                        in: Capsule())
                            .foregroundStyle(effectiveMode == mode
                                             ? theme.background : theme.secondaryText)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("\(mode.title)模式")
                    .accessibilityAddTraits(effectiveMode == mode ? [.isSelected] : [])
                }
            }
            .padding(4)
            .background(theme.surface, in: Capsule())
            .overlay(Capsule().stroke(theme.separator, lineWidth: 1))
        } else {
            HStack(spacing: 6) {
                Image(systemName: "text.book.closed")
                    .font(.system(size: 12))
                Text("白话生成中，先看原文")
                    .font(DS.FontToken.caption)
                Spacer(minLength: 0)
            }
            .foregroundStyle(theme.secondaryText)
            .accessibilityLabel("本章白话生成中，先看原文")
        }
    }

    @ViewBuilder
    private var chapterContent: some View {
        if isLoading && original == nil {
            LoadingView(message: "正在打开这一章…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loadFailed && original == nil {
            EmptyStateView(icon: "wifi.exclamationmark",
                           title: "没打开这一章",
                           message: "网络不顺，稍后再试。",
                           actionTitle: "重试") {
                Task { @MainActor in await retryLoad() }
            }
            .foregroundStyle(theme.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if original != nil {
            // 单个可滚动 UITextView：TextKit 按视口增量布局，长章不卡；
            // 跨段选区、点高亮命中、滚动进度都走原生。
            let display = readingDisplay()
            ChapterTextView(
                attributedText: display.text,
                // 原文段映射：对照交替时选区靠它换回原文锚点；
                // 白话模式 segments 为空，选区不触发高亮操作条。
                segments: display.segments,
                highlightRanges: chapterHighlightRanges(segments: display.segments),
                tintColor: theme.isNight
                    ? UIColor(red: 0.95, green: 0.75, blue: 0.35, alpha: 1)
                    : UIColor(red: 0.80, green: 0.55, blue: 0.10, alpha: 1),
                backgroundColor: theme.uiBackground,
                clearToken: selectionClearToken,
                scrollCommand: scrollCommand,
                jumpCommand: jumpCommand,
                onSelectionChange: { quote, range in
                    handleSelection(quote: quote, range: range)
                },
                onTapHighlight: { item in
                    activeHighlight = item
                    clearSelection()
                },
                onTapBody: {
                    if selectedQuote != nil {
                        clearSelection()
                    } else if activeHighlight != nil {
                        activeHighlight = nil
                    } else {
                        chromeVisible.toggle()
                    }
                },
                onScrollFraction: { fraction in
                    handleScrollFraction(fraction)
                })
            .padding(.horizontal, DS.Spacing.page)
        }
    }

    /// 本章高亮的显示范围（原文锚点经 segments 映射，供点按命中）。
    private func chapterHighlightRanges(
        segments: [(original: NSRange, display: NSRange)]
    ) -> [(item: HighlightItem, range: NSRange)] {
        var occupied: [NSRange] = []
        var result: [(HighlightItem, NSRange)] = []
        for item in highlights where item.chapterId == resolvedChapterId {
            guard let range = resolvedRange(for: item, occupied: occupied)
            else { continue }
            occupied.append(range)
            for piece in displayPieces(forOriginal: range, segments: segments) {
                result.append((item, piece))
            }
        }
        return result
    }

    // MARK: 感想 / 高亮抽屉（条目点按跳回原文位置）

    private var notesSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("我的感想")
                    .font(DS.FontToken.title)
                    .foregroundStyle(theme.text)
                if !notes.isEmpty {
                    Text("\(notes.count) 条")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
                Button {
                    showNotes = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        openNoteEditor(quote: nil)
                    }
                } label: {
                    Label("写感想", systemImage: "square.and.pencil")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.text)
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            if notes.isEmpty {
                Text(notesEmptyText)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                    .padding(.horizontal, 20)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(notes) { note in
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    if let quote = note.quote, !quote.isEmpty {
                                        Text(quote)
                                            .font(.system(size: 13, design: .serif))
                                            .foregroundStyle(theme.secondaryText)
                                            .lineLimit(2)
                                    }
                                    Text(note.body)
                                        .font(DS.FontToken.body)
                                        .foregroundStyle(theme.text)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                Button {
                                    deleteNote(note)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13))
                                        .foregroundStyle(theme.secondaryText)
                                }
                                .buttonStyle(PressableStyle())
                                .accessibilityLabel("删除这条感想")
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.surface,
                                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                             style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let quote = note.quote, !quote.isEmpty {
                                    showNotes = false
                                    jumpToQuote(quote)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(theme.background.ignoresSafeArea())
        .preferredColorScheme(theme.isNight ? .dark : .light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var notesEmptyText: String {
        if !store.isLoggedIn { return "登录后感想跟着账号走。选中一句写感想，或点右上角写一句。" }
        return "选中一句写感想，或点右上角写一句，留给明天的自己。"
    }

    private var highlightsSheet: some View {
        let chapterHighlights = highlights.filter { $0.chapterId == resolvedChapterId }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("本章高亮")
                    .font(DS.FontToken.title)
                    .foregroundStyle(theme.text)
                if !chapterHighlights.isEmpty {
                    Text("\(chapterHighlights.count) 条")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            if chapterHighlights.isEmpty {
                Text("长按选中一句，点颜色就高亮上了。")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                    .padding(.horizontal, 20)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(chapterHighlights) { highlight in
                            HStack(alignment: .top, spacing: 10) {
                                Circle()
                                    .fill(HighlightPalette.color(for: highlight.color, night: theme.isNight))
                                    .frame(width: 12, height: 12)
                                    .overlay(Circle().stroke(theme.separator, lineWidth: 1))
                                    .padding(.top, 3)
                                Text(highlight.quote)
                                    .font(.system(size: 14, design: .serif))
                                    .foregroundStyle(theme.text)
                                    .lineLimit(3)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                Button {
                                    deleteHighlight(highlight)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13))
                                        .foregroundStyle(theme.secondaryText)
                                }
                                .buttonStyle(PressableStyle())
                                .accessibilityLabel("删除这条高亮")
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.surface,
                                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                             style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                showHighlights = false
                                jumpToQuote(highlight.quote)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(theme.background.ignoresSafeArea())
        .preferredColorScheme(theme.isNight ? .dark : .light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// 从高亮/笔记列表跳回原文位置：白话模式下引文不在屏上，
    /// 先切回原文，等正文重排完再跳。
    private func jumpToQuote(_ quote: String) {
        if effectiveMode == .plain {
            textModeRaw = ReadingTextMode.original.rawValue
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                jumpCommand = (jumpCommand.token + 1, quote)
            }
        } else {
            jumpCommand = (jumpCommand.token + 1, quote)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 2) {
            Divider().overlay(theme.separator)
            // 章内进度可拖（YouVersion 式 scrub）：拖动即滚正文。
            HStack(spacing: 10) {
                Text(chapterProgressText)
                    .font(DS.FontToken.caption)
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
                Slider(
                    value: Binding(
                        get: { scrollFraction },
                        set: { newValue in
                            scrollFraction = newValue
                            scrollCommand = (scrollCommand.token + 1, newValue)
                        }),
                    in: 0...1)
                .tint(DS.ColorToken.brandRed)
                .accessibilityLabel("本章进度，可拖动")
                Text("\(Int((scrollFraction * 100).rounded()))%")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.text)
                    .frame(width: 40, alignment: .trailing)
            }
            .padding(.horizontal, DS.Spacing.page)
            HStack {
                Button {
                    if let previousItem { switchChapter(to: previousItem) }
                } label: {
                    Label(previousItem?.title ?? "上一章", systemImage: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                }
                .disabled(previousItem == nil)
                .opacity(previousItem == nil ? 0.35 : 1)
                .accessibilityLabel("上一章")

                Spacer()
                Text("全书 \(progressPercent)%")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(theme.secondaryText)
                    .accessibilityLabel("全书已读 \(progressPercent)%")
                Spacer()

                Button {
                    if let nextItem { switchChapter(to: nextItem) }
                } label: {
                    HStack(spacing: 4) {
                        Text(nextItem?.title ?? "下一章")
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
                .disabled(nextItem == nil)
                .opacity(nextItem == nil ? 0.35 : 1)
                .accessibilityLabel("下一章")
            }
            .foregroundStyle(theme.text)
            .padding(.horizontal, DS.Spacing.page)
            .padding(.bottom, 10)
        }
        .background(theme.background)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// 选中文字操作条：点颜色立即高亮（已有高亮则改色），另有笔记/复制/分享。
    @ViewBuilder
    private var selectionBar: some View {
        if let quote = selectedQuote {
            actionBar(
                quote: quote,
                currentColor: selectedExistingHighlight?.color,
                onColor: { color in
                    selectedColor = color
                    if let existing = selectedExistingHighlight {
                        recolorHighlight(existing, color: color)
                    } else {
                        saveHighlight(quote: quote, color: color, range: selectionRange)
                    }
                },
                onNote: {
                    let trimmed = quote.trimmingCharacters(in: .whitespacesAndNewlines)
                    clearSelection()
                    openNoteEditor(quote: trimmed)
                },
                onDelete: selectedExistingHighlight.map { existing in
                    { deleteHighlight(existing); clearSelection() }
                },
                onClose: { clearSelection() })
        }
    }

    /// 点已有高亮操作条：改色/笔记/复制/分享/删除。
    @ViewBuilder
    private var highlightBar: some View {
        if let item = activeHighlight, selectedQuote == nil {
            // 列表里可能已被删/改色，以最新数据为准。
            let current = highlights.first { $0.id == item.id } ?? item
            actionBar(
                quote: current.quote,
                currentColor: current.color,
                onColor: { color in recolorHighlight(current, color: color) },
                onNote: {
                    let quote = current.quote
                    activeHighlight = nil
                    openNoteEditor(quote: quote)
                },
                onDelete: {
                    deleteHighlight(current)
                    activeHighlight = nil
                },
                onClose: { activeHighlight = nil })
        }
    }

    private func actionBar(quote: String,
                           currentColor: String?,
                           onColor: @escaping (String) -> Void,
                           onNote: @escaping () -> Void,
                           onDelete: (() -> Void)?,
                           onClose: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(quote.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(theme.secondaryText)
                .lineLimit(2)
            HStack(spacing: 10) {
                ForEach(HighlightPalette.options) { option in
                    Button {
                        onColor(option.name)
                    } label: {
                        Circle()
                            .fill(theme.isNight ? option.nightColor : option.color)
                            .frame(width: 28, height: 28)
                            .overlay(
                                Circle().stroke(
                                    currentColor == option.name
                                        ? theme.text : theme.separator,
                                    lineWidth: currentColor == option.name ? 2 : 1))
                            .overlay {
                                if currentColor == option.name {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(theme.isNight
                                            ? Color.white
                                            : Color(red: 0.16, green: 0.13, blue: 0.08))
                                }
                            }
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("高亮为\(option.name)色")
                    .accessibilityAddTraits(
                        currentColor == option.name ? [.isSelected] : [])
                }
                Spacer(minLength: 0)
                barIconButton("square.and.pencil", label: "写笔记", action: onNote)
                barIconButton("doc.on.doc", label: "复制选中文字") {
                    UIPasteboard.general.string =
                        quote.trimmingCharacters(in: .whitespacesAndNewlines)
                    toast = "已复制"
                }
                barIconButton("square.and.arrow.up", label: "把选中句子做成卡片分享") {
                    Task { @MainActor in shareCard(sentence: quote) }
                }
                if let onDelete {
                    barIconButton("trash", label: "取消高亮", action: onDelete)
                }
                barIconButton("xmark", label: "关闭", action: onClose)
            }
        }
        .padding(14)
        .background(theme.surface,
                    in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                         style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .stroke(theme.separator, lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func barIconButton(_ icon: String, label: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(theme.background, in: Circle())
                .foregroundStyle(theme.text)
                .overlay(Circle().stroke(theme.separator, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast, selectedQuote == nil {
            Text(toast)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.background)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(theme.text, in: Capsule())
                .shadow(color: .black.opacity(0.15), radius: 12, y: 3)
                .padding(.bottom, 16)
                .transition(.opacity)
                .accessibilityLabel(toast)
        }
    }

    // MARK: 加载与切章

    @MainActor
    private func loadInitial() async {
        guard !didInitialLoad else { return }
        didInitialLoad = true
        if !resolvedChapterId.isEmpty { recordRead() }
        updateProgressPercent()
        if isLocal {
            loadLocalUserData()
            return
        }
        await loadToc()
        if resolvedChapterId.isEmpty {
            // 第一章入口：目录首章即当前章。
            guard let first = metas.first else {
                isLoading = false
                loadFailed = true
                return
            }
            resolvedChapterId = first.id
            resolvedChapterTitle = first.title
            recordRead()
            updateProgressPercent()
        }
        if original == nil {
            await loadChapterContent()
        } else {
            await loadUserData()
        }
    }

    @MainActor
    private func retryLoad() async {
        if metas.isEmpty { await loadToc() }
        if resolvedChapterId.isEmpty, let first = metas.first {
            resolvedChapterId = first.id
            resolvedChapterTitle = first.title
        }
        await loadChapterContent()
    }

    @MainActor
    private func loadToc() async {
        guard !isLocal, metas.isEmpty else { return }
        if let fetched = try? await APIClient.shared.chapters(bookId: bookId, script: scriptRaw) {
            metas = fetched.sorted { $0.sort < $1.sort }
            updateProgressPercent()
        }
    }

    @MainActor
    private func loadChapterContent() async {
        if isLocal {
            loadLocalUserData()
            return
        }
        guard !resolvedChapterId.isEmpty else { return }
        let chapterId = resolvedChapterId
        isLoading = true
        loadFailed = false
        defer {
            if resolvedChapterId == chapterId { isLoading = false }
        }
        do {
            let detail = try await APIClient.shared.chapter(bookId: bookId,
                                                             chapterId: chapterId,
                                                             script: scriptRaw)
            guard resolvedChapterId == chapterId else { return }
            original = detail.original
            plain = detail.plain
            if !detail.title.isEmpty { resolvedChapterTitle = detail.title }
            recordRead()
        } catch {
            if !Task.isCancelled, resolvedChapterId == chapterId {
                loadFailed = true
            }
        }
        await loadUserData()
    }

    private func switchChapter(to item: TocItem) {
        guard item.id != resolvedChapterId else { return }
        speech.stop()
        clearSelection()
        resolvedChapterId = item.id
        resolvedChapterTitle = item.title
        highlights = []
        notes = []
        activeHighlight = nil
        scrollFraction = 0
        scrollCommand = (scrollCommand.token + 1, 0)
        updateProgressPercent()
        recordRead()
        if isLocal {
            if let chapter = localChapters.first(where: { $0.id == item.id }) {
                original = chapter.original
                plain = chapter.plain
            }
            loadLocalUserData()
        } else {
            original = nil
            plain = nil
            loadFailed = false
            Task { @MainActor in await loadChapterContent() }
        }
    }

    private func recordRead() {
        // 最近阅读是记录数据：未登录不记。
        guard store.isLoggedIn, !resolvedChapterId.isEmpty else { return }
        store.recordRead(bookId: bookId, bookTitle: bookTitle,
                         chapterId: resolvedChapterId,
                         chapterTitle: resolvedChapterTitle)
    }

    // MARK: 高亮 / 笔记数据

    @MainActor
    private func loadUserData() async {
        if isLocal {
            loadLocalUserData()
            return
        }
        let chapterId = resolvedChapterId
        guard store.isLoggedIn, !chapterId.isEmpty else {
            highlights = []
            notes = []
            return
        }
        // 两个请求并行；任一失败保留现状（乐观更新的数据不被冲掉）。
        async let highlightsTask = try? await APIClient.shared.highlights(
            bookId: bookId, chapterId: chapterId)
        async let notesTask = try? await APIClient.shared.notes(
            bookId: bookId, chapterId: chapterId)
        let remoteHighlights = await highlightsTask
        let remoteNotes = await notesTask
        guard resolvedChapterId == chapterId else { return }
        if let remoteHighlights {
            // 后端若忽略查询参数返回全部，这里再按书/章过滤一遍；同句去重。
            var seen = Set<String>()
            highlights = remoteHighlights.compactMap { item in
                let dedupeKey = item.id.isEmpty
                    ? "\(item.quote)|\(item.startOffset ?? -1)" : item.id
                guard !item.quote.isEmpty,
                      item.bookId.isEmpty || item.bookId == bookId,
                      item.chapterId.isEmpty || item.chapterId == chapterId,
                      seen.insert(dedupeKey).inserted
                else { return nil }
                return HighlightItem(id: item.id.isEmpty ? UUID().uuidString : item.id,
                                     backendId: item.id, bookId: bookId,
                                     chapterId: chapterId,
                                     quote: item.quote, color: item.color,
                                     startOffset: item.startOffset,
                                     endOffset: item.endOffset)
            }
        }
        if let remoteNotes {
            var seen = Set<String>()
            notes = remoteNotes.compactMap { item in
                guard !item.body.isEmpty,
                      item.bookId.isEmpty || item.bookId == bookId,
                      item.chapterId.isEmpty || item.chapterId == chapterId
                else { return nil }
                if !item.id.isEmpty, !seen.insert(item.id).inserted { return nil }
                return NoteItem(id: item.id.isEmpty ? UUID().uuidString : item.id,
                                backendId: item.id, bookId: bookId,
                                chapterId: chapterId, body: item.body,
                                quote: item.quote)
            }
        }
    }

    private func loadLocalUserData() {
        guard store.isLoggedIn else {
            highlights = []
            notes = []
            return
        }
        highlights = ReadingLocalStore.loadHighlights().filter {
            $0.bookId == bookId && $0.chapterId == resolvedChapterId
        }
        notes = ReadingLocalStore.loadNotes().filter {
            $0.bookId == bookId && $0.chapterId == resolvedChapterId
        }
    }

    private func persistLocalHighlights() {
        var all = ReadingLocalStore.loadHighlights().filter {
            !($0.bookId == bookId && $0.chapterId == resolvedChapterId)
        }
        all.append(contentsOf: highlights)
        ReadingLocalStore.saveHighlights(all)
    }

    private func persistLocalNotes() {
        var all = ReadingLocalStore.loadNotes().filter {
            !($0.bookId == bookId && $0.chapterId == resolvedChapterId)
        }
        all.append(contentsOf: notes)
        ReadingLocalStore.saveNotes(all)
    }

    /// 登录成功后：刷新本章数据，并续上未登录时暂存的意图。
    @MainActor
    private func afterLogin() async {
        recordRead()
        await loadUserData()
        if let quote = pendingQuote {
            pendingQuote = nil
            let range = pendingRange
            pendingRange = nil
            saveHighlight(quote: quote, color: pendingColor, range: range)
        }
        if pendingNoteSave {
            pendingNoteSave = false
            showNoteEditor = true
        }
    }

    private func requireLogin(_ message: String) {
        loginPrompt = message
    }

    /// 写笔记入口：未登录先弹登录（引文暂存，登录后自动打开编辑器），
    /// 不打开编辑器、不本地保存。
    private func openNoteEditor(quote: String?) {
        noteQuote = quote
        guard store.isLoggedIn else {
            pendingNoteSave = true
            requireLogin("登录后感想跟着账号走，换手机也不丢。")
            return
        }
        showNoteEditor = true
    }

    private func handleAPIError(_ error: Error, fallback: String) {
        if (error as? APIClient.APIError) == .unauthorized {
            store.refreshLoginState()
            requireLogin("登录状态过期了，重新登录后继续。")
        } else {
            toast = (error as? LocalizedError)?.errorDescription ?? fallback
        }
    }

    // MARK: 选中与高亮

    private func handleSelection(quote: String?, range: NSRange?) {
        if let quote,
           !quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            selectedQuote = quote
            selectionRange = range
            activeHighlight = nil
            chromeVisible = true
        } else {
            selectedQuote = nil
            selectionRange = nil
        }
    }

    private func clearSelection() {
        selectedQuote = nil
        selectionRange = nil
        selectionClearToken += 1
    }

    private func saveHighlight(quote: String, color: String, range: NSRange? = nil) {
        let trimmed = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !resolvedChapterId.isEmpty else { return }
        if let existing = selectedExistingHighlight {
            // 同一处已有高亮：直接改色，不再挡回。
            recolorHighlight(existing, color: color)
            clearSelection()
            return
        }
        guard store.isLoggedIn else {
            // 暂存选句，登录成功后自动保存（见 afterLogin）；未登录不落盘。
            pendingQuote = trimmed
            pendingRange = range
            pendingColor = color
            clearSelection()
            requireLogin("登录后高亮跟着账号走，换手机也不丢。")
            return
        }
        if isLocal {
            highlights.append(HighlightItem(id: UUID().uuidString, bookId: bookId,
                                           chapterId: resolvedChapterId,
                                           quote: trimmed, color: color,
                                           startOffset: range?.location,
                                           endOffset: range.map { $0.location + $0.length }))
            persistLocalHighlights()
            toast = "已高亮"
            clearSelection()
            return
        }
        let chapterId = resolvedChapterId
        let tempId = UUID().uuidString
        highlights.append(HighlightItem(id: tempId, bookId: bookId,
                                       chapterId: chapterId,
                                       quote: trimmed, color: color,
                                       startOffset: range?.location,
                                       endOffset: range.map { $0.location + $0.length }))
        clearSelection()
        Task { @MainActor in
            do {
                let created = try await APIClient.shared.addHighlight(
                    bookId: bookId, chapterId: chapterId,
                    quote: trimmed, color: color,
                    startOffset: range?.location,
                    endOffset: range.map { $0.location + $0.length })
                // 后端只回 ok 时 backendId 留空，删除时靠 quote 标识。
                if let index = highlights.firstIndex(where: { $0.id == tempId }) {
                    highlights[index].backendId = created?.id ?? ""
                }
                toast = "已高亮"
            } catch {
                highlights.removeAll { $0.id == tempId }
                handleAPIError(error, fallback: "高亮没存上，再试一次。")
            }
        }
    }

    /// 已有高亮改色：本地乐观更新，远程 PATCH 同步，失败回滚。
    private func recolorHighlight(_ highlight: HighlightItem, color: String) {
        guard store.isLoggedIn else {
            requireLogin("登录后高亮跟着账号走，换手机也不丢。")
            return
        }
        guard highlight.color != color else { return }
        let oldColor = highlight.color
        if let index = highlights.firstIndex(where: { $0.id == highlight.id }) {
            highlights[index].color = color
        }
        if activeHighlight?.id == highlight.id {
            activeHighlight?.color = color
        }
        if isLocal {
            persistLocalHighlights()
            toast = "已换颜色"
            return
        }
        guard !highlight.backendId.isEmpty else {
            toast = "已换颜色"
            return
        }
        Task { @MainActor in
            do {
                try await APIClient.shared.recolorHighlight(
                    id: highlight.backendId, color: color)
                toast = "已换颜色"
            } catch {
                if let index = highlights.firstIndex(where: { $0.id == highlight.id }) {
                    highlights[index].color = oldColor
                }
                handleAPIError(error, fallback: "颜色没换上，再试一次。")
            }
        }
    }

    private func deleteHighlight(_ highlight: HighlightItem) {
        guard store.isLoggedIn else {
            requireLogin("登录后高亮跟着账号走，换手机也不丢。")
            return
        }
        highlights.removeAll { $0.id == highlight.id && $0.quote == highlight.quote }
        if isLocal {
            persistLocalHighlights()
            toast = "已取消高亮"
            return
        }
        Task { @MainActor in
            do {
                try await APIClient.shared.deleteHighlight(
                    APIClient.Highlight(id: highlight.backendId, bookId: bookId,
                                        chapterId: highlight.chapterId,
                                        quote: highlight.quote,
                                        color: highlight.color,
                                        startOffset: highlight.startOffset,
                                        endOffset: highlight.endOffset))
                toast = "已取消高亮"
            } catch {
                if !highlights.contains(highlight) { highlights.append(highlight) }
                handleAPIError(error, fallback: "高亮没删掉，再试一次。")
            }
        }
    }

    // MARK: 笔记

    private func saveNote() {
        let body = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !resolvedChapterId.isEmpty else { return }
        guard store.isLoggedIn else {
            // 草稿保留，登录后自动重新打开编辑器（见 afterLogin）；未登录不落盘。
            pendingNoteSave = true
            showNoteEditor = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                requireLogin("登录后感想跟着账号走，换手机也不丢。")
            }
            return
        }
        if isLocal {
            notes.append(NoteItem(id: UUID().uuidString, bookId: bookId,
                                  chapterId: resolvedChapterId, body: body,
                                  quote: noteQuote))
            persistLocalNotes()
            noteDraft = ""
            noteQuote = nil
            showNoteEditor = false
            toast = "感想已记下"
            return
        }
        let chapterId = resolvedChapterId
        let tempId = UUID().uuidString
        let anchoredQuote = noteQuote
        notes.append(NoteItem(id: tempId, bookId: bookId,
                              chapterId: chapterId, body: body,
                              quote: anchoredQuote))
        noteDraft = ""
        noteQuote = nil
        showNoteEditor = false
        Task { @MainActor in
            do {
                let created = try await APIClient.shared.addNote(
                    bookId: bookId, chapterId: chapterId, body: body,
                    quote: anchoredQuote)
                if let index = notes.firstIndex(where: { $0.id == tempId }) {
                    notes[index].backendId = created?.id ?? ""
                }
                toast = "感想已记下"
            } catch {
                notes.removeAll { $0.id == tempId }
                handleAPIError(error, fallback: "感想没存上，再试一次。")
            }
        }
    }

    private func deleteNote(_ note: NoteItem) {
        guard store.isLoggedIn else {
            requireLogin("登录后感想跟着账号走，换手机也不丢。")
            return
        }
        notes.removeAll { $0.id == note.id && $0.body == note.body }
        if isLocal {
            persistLocalNotes()
            toast = "已删除"
            return
        }
        Task { @MainActor in
            do {
                try await APIClient.shared.deleteNote(
                    APIClient.ReadingNote(id: note.backendId, bookId: bookId,
                                          chapterId: note.chapterId,
                                          body: note.body))
                toast = "已删除"
            } catch {
                if !notes.contains(note) { notes.append(note) }
                handleAPIError(error, fallback: "感想没删掉，再试一次。")
            }
        }
    }

    /// 喜欢本章（只有爱心一个入口）：未登录弹登录，不本地保存。
    private func toggleLike() {
        guard !resolvedChapterId.isEmpty else { return }
        guard store.isLoggedIn else {
            requireLogin("登录后点喜欢，喜欢的章节跟着账号走。")
            return
        }
        let adding = !store.favorites.contains(resolvedChapterId)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            store.toggleFavorite(resolvedChapterId)
        }
        // 同步展示信息（chapterId -> "书名|章名|bookId"），离线/Profile 也能显示。
        if adding {
            store.favoriteMeta[resolvedChapterId] =
                "\(bookTitle)|\(resolvedChapterTitle)|\(bookId)"
        } else {
            store.favoriteMeta.removeValue(forKey: resolvedChapterId)
        }
        toast = adding ? "已喜欢" : "已取消喜欢"
    }

    // MARK: 滚动进度

    /// UITextView 滚动回调：只在百分比变化时写 @State，避免逐帧重渲染。
    private func handleScrollFraction(_ fraction: Double) {
        let clamped = min(max(fraction, 0), 1)
        let count = tocItems.count
        let overall: Double
        if count > 0, let index = currentIndex {
            overall = min(max((Double(index) + clamped) / Double(count), 0), 1)
        } else {
            overall = clamped
        }
        let percent = Int((overall * 100).rounded())
        if percent != progressPercent {
            progressPercent = percent
        }
        // 底部进度条跟随：按 1% 步进更新，避免拖拽时与回调打架。
        if abs(clamped - scrollFraction) >= 0.01 {
            scrollFraction = clamped
        }
    }

    private func updateProgressPercent() {
        progressPercent = Int((overallProgress * 100).rounded())
    }

    // MARK: 分享卡片

    @MainActor
    private func shareCard(sentence: String) {
        let text = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            toast = "这一章还没有可分享的句子"
            return
        }
        let card = ShareCardView(sentence: text,
                                 bookTitle: bookTitle,
                                 chapterTitle: resolvedChapterTitle)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        guard let image = renderer.uiImage else {
            toast = "分享卡没生成出来，再试一次"
            return
        }
        clearSelection()
        sharePayload = SharePayload(
            image: image,
            text: "【咕咕噜噜经典】《\(bookTitle)》\(resolvedChapterTitle)：\(text)")
    }
}

// MARK: - 分享卡片

private struct SharePayload: Identifiable {
    let id = UUID()
    let image: UIImage
    let text: String
}

/// 分享卡片图：句子 + 书名章节 + 卜卜（固定米黄纸面，不随阅读主题变）。
private struct ShareCardView: View {
    let sentence: String
    let bookTitle: String
    let chapterTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("卜")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Color(red: 0.45, green: 0.12, blue: 0.14),
                                in: RoundedRectangle(cornerRadius: 7,
                                                     style: .continuous))
                Text("咕咕噜噜 · 经典")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.48, green: 0.41, blue: 0.30))
                Spacer()
            }
            Spacer(minLength: 24)
            Text(sentence)
                .font(.system(size: 26, weight: .medium, design: .serif))
                .foregroundStyle(Color(red: 0.16, green: 0.13, blue: 0.08))
                .lineSpacing(12)
                .lineLimit(8)
                .minimumScaleFactor(0.55)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 24)
            Rectangle()
                .fill(Color(red: 0.45, green: 0.36, blue: 0.22).opacity(0.35))
                .frame(width: 44, height: 2)
            Text("《\(bookTitle)》\(chapterTitle)")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(Color(red: 0.23, green: 0.18, blue: 0.12))
                .padding(.top, 14)
            Text("咕咕噜噜 · 每日读一点经典")
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0.48, green: 0.41, blue: 0.30))
                .padding(.top, 5)
        }
        .padding(36)
        .frame(width: 360, height: 450, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(red: 0.976, green: 0.949, blue: 0.882),
                         Color(red: 0.941, green: 0.890, blue: 0.780)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing)
        )
    }
}

/// 系统分享面板（图片 + 文案）。
private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController,
                                context: Context) {}
}

// MARK: - 阅读设置面板（Aa）

private struct ReadingSettingsView: View {
    @Binding var fontSize: Double
    @Binding var lineSpacing: Double
    @Binding var themeRaw: String
    @Binding var scriptRaw: String
    @Binding var textModeRaw: String
    /// 本章白话是否已生成；没有时不给假开关。
    let hasPlain: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ReadingTheme {
        (ReadingTheme(rawValue: themeRaw) ?? .system)
            .resolved(dark: colorScheme == .dark)
    }

    private let fontPresets: [(label: String, size: Double)] = [
        ("小", 16), ("中", 19), ("大", 22), ("特大", 26),
    ]
    private let spacingPresets: [(label: String, value: Double)] = [
        ("紧凑", 5), ("标准", 10), ("宽松", 16),
    ]

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("阅读设置")
                    .font(DS.FontToken.title)
                    .foregroundStyle(theme.text)
                Spacer()
                Button("完成") { dismiss() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.text)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("简繁")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                HStack(spacing: 10) {
                    presetButton(label: "简体", selected: scriptRaw != "trad") {
                        scriptRaw = "simp"
                    }
                    presetButton(label: "繁体原文", selected: scriptRaw == "trad") {
                        scriptRaw = "trad"
                    }
                }
                Text(scriptRaw == "trad"
                     ? "正在看古籍原文的繁体字。"
                     : "书库原文多为繁体，已转成简体给你看；要看原文切到繁体。")
                    .font(DS.FontToken.caption)
                    .foregroundStyle(theme.secondaryText)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("原文 / 白话")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                if hasPlain {
                    HStack(spacing: 10) {
                        ForEach(ReadingTextMode.allCases, id: \.rawValue) { mode in
                            presetButton(label: mode.title,
                                         selected: textModeRaw == mode.rawValue) {
                                textModeRaw = mode.rawValue
                            }
                        }
                    }
                    Text(textModeRaw == ReadingTextMode.plain.rawValue
                         ? "白话模式下不能选字高亮（高亮锚在原文上），切回原文或对照即可。"
                         : "对照是逐段交替：一段原文紧跟它对应的白话；白话只看现代汉语译文。")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                } else {
                    Text("本章白话生成中，先看原文；生成好后这里可以切白话和对照。")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("字号")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                HStack(spacing: 10) {
                    ForEach(Array(fontPresets.enumerated()), id: \.offset) { _, preset in
                        presetButton(label: preset.label,
                                     selected: abs(fontSize - preset.size) < 0.5) {
                            fontSize = preset.size
                        }
                    }
                }
                HStack(spacing: 12) {
                    Text("A")
                        .font(.system(size: 13, design: .serif))
                        .foregroundStyle(theme.secondaryText)
                    Slider(value: $fontSize, in: 15...28, step: 1)
                        .accessibilityLabel("字号")
                    Text("A")
                        .font(.system(size: 21, design: .serif))
                        .foregroundStyle(theme.secondaryText)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("行距")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                HStack(spacing: 10) {
                    ForEach(Array(spacingPresets.enumerated()), id: \.offset) { _, preset in
                        presetButton(label: preset.label,
                                     selected: abs(lineSpacing - preset.value) < 0.5) {
                            lineSpacing = preset.value
                        }
                    }
                }
                Slider(value: $lineSpacing, in: 2...22, step: 1)
                    .accessibilityLabel("行距")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("背景")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                HStack(spacing: 10) {
                    ForEach(ReadingTheme.allCases, id: \.rawValue) { option in
                        Button {
                            themeRaw = option.rawValue
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(option.resolved(dark: colorScheme == .dark).background)
                                        .frame(width: 58, height: 44)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12,
                                                             style: .continuous)
                                                .stroke(themeRaw == option.rawValue
                                                            ? theme.text
                                                            : theme.separator,
                                                        lineWidth: themeRaw == option.rawValue ? 2 : 1))
                                    Text("道")
                                        .font(.system(size: 17, design: .serif))
                                        .foregroundStyle(option.resolved(dark: colorScheme == .dark).text)
                                }
                                Text(option.title)
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(themeRaw == option.rawValue
                                                        ? theme.text
                                                        : theme.secondaryText)
                            }
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("背景\(option.title)")
                        .accessibilityAddTraits(
                            themeRaw == option.rawValue ? [.isSelected] : [])
                    }
                    Spacer()
                }
            }

            Text(scriptRaw == "trad"
                 ? "道可道，非常道。名可名，非常名。眾人皆醉我獨醒。"
                 : "道可道，非常道。名可名，非常名。众人皆醉我独醒。")
                .font(.system(size: CGFloat(fontSize), design: .serif))
                .foregroundStyle(theme.text)
                .lineSpacing(CGFloat(lineSpacing))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(theme.background,
                            in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                 style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous)
                        .stroke(theme.separator, lineWidth: 1))
                .accessibilityHidden(true)
        }
        .padding(20)
        }
        .background(theme.background.ignoresSafeArea())
        .preferredColorScheme(theme.isNight ? .dark : .light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func presetButton(label: String, selected: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 14, weight: selected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(selected ? theme.text : theme.surface,
                            in: Capsule())
                .foregroundStyle(selected ? theme.background : theme.text)
                .overlay(Capsule().stroke(theme.separator, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// MARK: - 目录抽屉

private struct ChapterTocView: View {
    let bookTitle: String
    let items: [TocItem]
    let currentId: String
    let theme: ReadingTheme
    var onSelect: (TocItem) -> Void
    var onRetry: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var tocQuery = ""

    private var visibleItems: [(index: Int, item: TocItem)] {
        let query = tocQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let indexed = Array(items.enumerated()).map { (index: $0.offset, item: $0.element) }
        guard !query.isEmpty else { return indexed }
        return indexed.filter { $0.item.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("目录")
                        .font(DS.FontToken.title)
                        .foregroundStyle(theme.text)
                    Text(items.isEmpty ? bookTitle : "\(bookTitle) · 共 \(items.count) 章")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(theme.secondaryText)
                }
                .accessibilityLabel("关闭目录")
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            if !items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundStyle(theme.secondaryText)
                    TextField("搜章名", text: $tocQuery)
                        .font(.system(size: 15))
                        .foregroundStyle(theme.text)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                    if !tocQuery.isEmpty {
                        Button {
                            tocQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(theme.secondaryText)
                        }
                        .accessibilityLabel("清除搜索")
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(theme.surface, in: Capsule())
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }

            if items.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("目录正在路上…")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(theme.secondaryText)
                    Button("重试") { onRetry() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.text)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(visibleItems, id: \.item.id) { entry in
                                tocRow(index: entry.index, item: entry.item)
                                    .id(entry.item.id)
                                if entry.index < items.count - 1 {
                                    Divider()
                                        .overlay(theme.separator)
                                        .padding(.leading, 52)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 24)
                    }
                    .task {
                        // 打开目录直接定位到当前章。
                        try? await Task.sleep(nanoseconds: 80_000_000)
                        if items.contains(where: { $0.id == currentId }) {
                            proxy.scrollTo(currentId, anchor: .center)
                        }
                    }
                    .overlay {
                        if visibleItems.isEmpty {
                            Text("没搜到这一章，换个词试试。")
                                .font(DS.FontToken.sub)
                                .foregroundStyle(theme.secondaryText)
                        }
                    }
                }
            }
        }
        .background(theme.background.ignoresSafeArea())
        .preferredColorScheme(theme.isNight ? .dark : .light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func tocRow(index: Int, item: TocItem) -> some View {
        let isCurrent = item.id == currentId
        return Button {
            onSelect(item)
        } label: {
            HStack(spacing: 12) {
                Text("\(index + 1)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.secondaryText)
                    .frame(width: 28, alignment: .trailing)
                Text(item.title)
                    .font(.system(size: 15, weight: isCurrent ? .bold : .regular))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DS.ColorToken.brandRed)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isCurrent ? theme.surface : Color.clear,
                        in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                             style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("第 \(index + 1) 章，\(item.title)\(isCurrent ? "，当前章" : "")")
        .accessibilityAddTraits(isCurrent ? [.isSelected] : [])
    }
}

// MARK: - 写感想

private struct NoteEditorView: View {
    @Binding var draft: String
    let chapterTitle: String
    let quote: String?
    let theme: ReadingTheme
    var onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editorFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("写感想")
                        .font(DS.FontToken.title)
                        .foregroundStyle(theme.text)
                    Text(chapterTitle)
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .font(.system(size: 15))
                    .foregroundStyle(theme.secondaryText)
                Button("保存") { onSave() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.text)
                    .disabled(draft.trimmingCharacters(
                        in: .whitespacesAndNewlines).isEmpty)
                    .opacity(draft.trimmingCharacters(
                        in: .whitespacesAndNewlines).isEmpty ? 0.35 : 1)
            }

            if let quote, !quote.isEmpty {
                Text(quote)
                    .font(.system(size: 14, design: .serif))
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(3)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.surface,
                                in: RoundedRectangle(cornerRadius: DS.Radius.small,
                                                     style: .continuous))
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(DS.ColorToken.brandRed)
                            .frame(width: 3)
                            .padding(.vertical, 6)
                    }
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $draft)
                    .font(DS.FontToken.body)
                    .foregroundStyle(theme.text)
                    .scrollContentBackground(.hidden)
                    .focused($editorFocused)
                    .accessibilityLabel("感想内容")
                if draft.isEmpty {
                    Text("这一章，哪一句留在了心里？")
                        .font(DS.FontToken.body)
                        .foregroundStyle(theme.secondaryText)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
            .padding(10)
            .frame(minHeight: 180)
            .background(theme.surface,
                        in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                             style: .continuous))

            Text("感想只属于你自己，不公开。")
                .font(DS.FontToken.caption)
                .foregroundStyle(theme.secondaryText)
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(theme.background.ignoresSafeArea())
        .preferredColorScheme(theme.isNight ? .dark : .light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { editorFocused = true }
    }
}

// MARK: - 整章正文（单个可滚动 UITextView）

/// YouVersion 式阅读面：整章一个 UITextView，TextKit 按视口增量布局，
/// 长章滚动不卡；跨段选字、点高亮命中、滚动进度、进度拖拽都走原生。
/// 点正文（非高亮、非选区）切换顶底工具栏；点高亮弹改色/笔记/删除条；
/// 长按选字走底部操作条，系统菜单只留复制，避免双菜单。
private struct ChapterTextView: UIViewRepresentable {
    let attributedText: NSAttributedString
    /// 原文段映射（原文范围 <-> 显示范围）：对照逐段交替时
    /// 选区只认原文段，并换回原文偏移存锚点；白话模式为空。
    let segments: [(original: NSRange, display: NSRange)]
    let highlightRanges: [(item: HighlightItem, range: NSRange)]
    let tintColor: UIColor
    let backgroundColor: UIColor
    /// 递增即清除选区（保存高亮/切章/点关闭时）。
    let clearToken: Int
    /// 底部进度条拖拽指令：token 变化时滚到 fraction。
    let scrollCommand: (token: Int, fraction: Double)
    /// 跳转指令：token 变化时滚到 quote 处并闪一下。
    let jumpCommand: (token: Int, quote: String)
    var onSelectionChange: (String?, NSRange?) -> Void
    var onTapHighlight: (HighlightItem) -> Void
    var onTapBody: () -> Void
    var onScrollFraction: (Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = false
        textView.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 32, right: 0)
        textView.textContainer.lineFragmentPadding = 0
        textView.delegate = context.coordinator
        textView.attributedText = attributedText
        textView.tintColor = tintColor
        textView.backgroundColor = backgroundColor
        context.coordinator.lastText = attributedText
        context.coordinator.lastClearToken = clearToken
        context.coordinator.lastScrollToken = scrollCommand.token
        context.coordinator.lastJumpToken = jumpCommand.token

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = context.coordinator
        textView.addGestureRecognizer(tap)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        textView.tintColor = tintColor
        textView.backgroundColor = backgroundColor

        // 只在内容真变了才替换（字号/背景/简繁/高亮变化），
        // 并尽量保住滚动位置锚点（首个可见字符）。
        if coordinator.lastText !== attributedText,
           !coordinator.lastText.isEqual(to: attributedText) {
            let anchor = coordinator.firstVisibleCharacterIndex(in: textView)
            let selected = textView.selectedRange
            textView.attributedText = attributedText
            coordinator.lastText = attributedText
            if selected.length > 0,
               selected.location + selected.length <= attributedText.length {
                textView.selectedRange = selected
            }
            if let anchor {
                coordinator.scrollCharacterToTop(anchor, in: textView)
            }
        }

        if coordinator.lastClearToken != clearToken {
            coordinator.lastClearToken = clearToken
            if textView.selectedRange.length > 0 {
                textView.selectedRange = NSRange(
                    location: textView.selectedRange.location, length: 0)
            }
        }

        if coordinator.lastScrollToken != scrollCommand.token {
            coordinator.lastScrollToken = scrollCommand.token
            coordinator.scroll(toFraction: scrollCommand.fraction, in: textView)
        }

        if coordinator.lastJumpToken != jumpCommand.token {
            coordinator.lastJumpToken = jumpCommand.token
            coordinator.jump(toQuote: jumpCommand.quote, in: textView)
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: ChapterTextView
        var lastText = NSAttributedString()
        var lastClearToken = 0
        var lastScrollToken = 0
        var lastJumpToken = 0
        private var lastReportedFraction = -1.0

        init(_ parent: ChapterTextView) { self.parent = parent }

        // MARK: 选区

        func textViewDidChangeSelection(_ textView: UITextView) {
            let range = textView.selectedRange
            guard range.length > 0, range.location != NSNotFound else {
                parent.onSelectionChange(nil, nil)
                return
            }
            // 选区与原文段求交：只取原文部分，换回原文偏移；
            // 纯选白话不触发高亮操作条（复制仍走系统菜单）。
            var originalStart: Int?
            var originalEnd: Int?
            var quote = ""
            let nsText = textView.text as NSString
            for segment in parent.segments {
                let hit = NSIntersectionRange(segment.display, range)
                guard hit.length > 0 else { continue }
                let mapped = segment.original.location
                    + (hit.location - segment.display.location)
                if originalStart == nil { originalStart = mapped }
                originalEnd = mapped + hit.length
                quote += nsText.substring(with: hit)
            }
            guard let start = originalStart, let end = originalEnd,
                  end > start else {
                parent.onSelectionChange(nil, nil)
                return
            }
            parent.onSelectionChange(
                quote, NSRange(location: start, length: end - start))
        }

        /// 系统菜单只留复制，高亮/笔记/分享走底部操作条（防双菜单）。
        func textView(_ textView: UITextView,
                      editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            let copy = UIAction(title: "复制",
                                image: UIImage(systemName: "doc.on.doc")) { _ in
                UIPasteboard.general.string =
                    (textView.text as NSString).substring(with: range)
            }
            return UIMenu(children: [copy])
        }

        // MARK: 点按：高亮命中 vs 切换工具栏

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            // 有选区时点按只取消选区（原生行为），不切换工具栏。
            if textView.selectedRange.length > 0 { return }
            let point = gesture.location(in: textView)
            if let index = characterIndex(at: point, in: textView),
               let hit = parent.highlightRanges.first(where: {
                   NSLocationInRange(index, $0.range)
               }) {
                parent.onTapHighlight(hit.item)
                return
            }
            parent.onTapBody()
        }

        /// 与系统长按选字/双击选词共存：只认单击且不吞手势。
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }

        private func characterIndex(at point: CGPoint,
                                    in textView: UITextView) -> Int? {
            let layoutManager = textView.layoutManager
            let adjusted = CGPoint(
                x: point.x - textView.textContainerInset.left,
                y: point.y - textView.textContainerInset.top)
            let glyphIndex = layoutManager.glyphIndex(
                for: adjusted, in: textView.textContainer)
            let glyphRect = layoutManager.boundingRect(
                forGlyphRange: NSRange(location: glyphIndex, length: 1),
                in: textView.textContainer)
            // 点在字形附近才算命中，点空白不误判高亮。
            guard glyphRect.insetBy(dx: -6, dy: -4).contains(adjusted) else {
                return nil
            }
            return layoutManager.characterIndexForGlyph(at: glyphIndex)
        }

        // MARK: 滚动进度 / 跳转

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let maxOffset = scrollView.contentSize.height - scrollView.bounds.height
            let fraction = maxOffset <= 0
                ? 1.0
                : min(max(Double(scrollView.contentOffset.y / maxOffset), 0), 1)
            if abs(fraction - lastReportedFraction) >= 0.002 {
                lastReportedFraction = fraction
                parent.onScrollFraction(fraction)
            }
        }

        func scroll(toFraction fraction: Double, in textView: UITextView) {
            textView.layoutIfNeeded()
            let maxOffset = max(textView.contentSize.height - textView.bounds.height, 0)
            let y = CGFloat(min(max(fraction, 0), 1)) * maxOffset
            textView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
        }

        func jump(toQuote quote: String, in textView: UITextView) {
            let nsText = textView.text as NSString
            var range = nsText.range(of: quote)
            if range.location == NSNotFound {
                // 简繁不一致时转一遍再找。
                let converted = ChapterView.convertScript(quote, toSimplified: true)
                range = nsText.range(of: converted)
            }
            if range.location == NSNotFound {
                let converted = ChapterView.convertScript(quote, toSimplified: false)
                range = nsText.range(of: converted)
            }
            guard range.location != NSNotFound else { return }
            textView.scrollRangeToVisible(range)
            // 闪一下选区让人找到位置，随后清掉。
            textView.selectedRange = range
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak textView] in
                guard let textView,
                      textView.selectedRange == range else { return }
                textView.selectedRange = NSRange(location: range.location, length: 0)
            }
        }

        func firstVisibleCharacterIndex(in textView: UITextView) -> Int? {
            let point = CGPoint(x: 4, y: textView.contentOffset.y + 12)
            return characterIndex(at: point, in: textView)
        }

        func scrollCharacterToTop(_ index: Int, in textView: UITextView) {
            guard index < textView.textStorage.length else { return }
            let glyphRange = textView.layoutManager.glyphRange(
                forCharacterRange: NSRange(location: index, length: 1),
                actualCharacterRange: nil)
            let rect = textView.layoutManager.boundingRect(
                forGlyphRange: glyphRange, in: textView.textContainer)
            let y = rect.minY + textView.textContainerInset.top - 12
            let maxOffset = max(textView.contentSize.height - textView.bounds.height, 0)
            textView.contentOffset = CGPoint(x: 0, y: min(max(y, 0), maxOffset))
        }
    }
}
