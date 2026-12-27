import SwiftUI
import UIKit
import AVFoundation

/// 经典页展示用书目：远程书（/books 真数据）与本地 Seed 兜底书统一成一种行模型，
/// 详情页再按 remote / local 分流（远程拉章节接口，本地直接用 Seed 章节）。
struct ReadingDisplayBook: Identifiable {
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
    @Published var query: String = ""
    @Published private(set) var books: [ReadingDisplayBook] = []
    @Published private(set) var isLoading = true
    @Published private(set) var isOffline = false

    private var didLoad = false
    private var isFetching = false

    var filteredBooks: [ReadingDisplayBook] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return books }
        let lowered = keyword.lowercased()
        return books.filter {
            $0.title.contains(keyword)
                || $0.author.lowercased().contains(lowered)
                || $0.intro.contains(keyword)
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
        let remote = try? await APIClient.shared.books()
        isFetching = false
        // 视图消失导致的取消不算失败：保持加载态，下次出现重新拉。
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

    /// 本地 Seed 书（Profile 收藏列表仍在用此签名）。
    init(book: Book, width: CGFloat = 44, height: CGFloat = 58) {
        self.init(title: book.title, coverID: book.id, width: width, height: height)
    }

    /// 远程书（/books 真数据）。
    init(book: APIClient.RemoteBook, width: CGFloat = 44, height: CGFloat = 58) {
        self.init(title: book.title, coverID: book.id, width: width, height: height)
    }

    var body: some View {
        let colors = BookCover.colors(forID: coverID)
        Text(title)
            .font(.system(size: width * 0.3, weight: .semibold, design: .serif))
            .foregroundStyle(colors.1)
            .multilineTextAlignment(.center)
            .lineLimit(4)
            .minimumScaleFactor(0.5)
            .padding(4)
            .frame(width: width, height: height)
            .background(colors.0,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct ReadingView: View {
    @EnvironmentObject private var store: BubuStore
    @StateObject private var viewModel = ReadingViewModel()
    private let layers = ["卜书", "静心", "哲学"]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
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
                    .riseIn(0)

                    SearchField(text: $viewModel.query, prompt: "搜书名、作者、简介")
                        .riseIn(1)

                    if viewModel.query.isEmpty {
                        continueCard.riseIn(2)
                    }

                    if viewModel.isLoading && viewModel.books.isEmpty {
                        LoadingView(message: "正在翻书架…")
                            .dsCard()
                    } else if viewModel.filteredBooks.isEmpty {
                        EmptyStateView(icon: "book.closed",
                                       title: "没找到这本书",
                                       message: "换个书名或作者试试。")
                            .dsCard()
                    } else {
                        ForEach(Array(layers.enumerated()), id: \.offset) { layerIndex, layer in
                            let books = viewModel.filteredBooks.filter { $0.layer == layer }
                            if !books.isEmpty {
                                LazyVStack(alignment: .leading, spacing: 0) {
                                    SectionHeader(title: layer)
                                        .padding(.top, 10)
                                        .padding(.bottom, 6)
                                    ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                                        NavigationLink {
                                            destination(for: book)
                                        } label: {
                                            bookRow(book)
                                        }
                                        .buttonStyle(PressableStyle())
                                        if index < books.count - 1 {
                                            Divider()
                                                .overlay(DS.ColorToken.separator)
                                                .padding(.leading, 60)
                                        }
                                    }
                                }
                                .riseIn(3 + layerIndex)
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

    private func bookRow(_ book: ReadingDisplayBook) -> some View {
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

    // MARK: 继续读（真记录，不造假进度）

    private var lastRead: (bookId: String, bookTitle: String,
                           chapterId: String, chapterTitle: String)? {
        guard let bookId = store.lastRead["bookId"], !bookId.isEmpty,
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
            .buttonStyle(PressableStyle())
            .accessibilityLabel("继续读\(last.bookTitle)\(last.chapterTitle)")
        } else {
            NavigationLink {
                firstChapterDestination
            } label: {
                continueLabel(eyebrow: "开始读",
                              headline: "道德经 · 第一章",
                              sub: "道可道，非常道。")
            }
            .buttonStyle(PressableStyle())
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
            LazyVStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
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
                .riseIn(0)

                LazyVStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "章节")
                        .padding(.bottom, 4)
                    chapterList
                }
                .dsCard()
                .riseIn(1)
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
            ForEach(Array(book.chapters.enumerated()), id: \.element.id) { index, chapter in
                NavigationLink {
                    ChapterView(book: book, chapter: chapter)
                } label: {
                    chapterRow(title: chapter.title,
                               isFavorite: store.favorites.contains(chapter.id))
                }
                .buttonStyle(PressableStyle())
                if index < book.chapters.count - 1 {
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
                ForEach(Array(chapters.enumerated()), id: \.element.id) { index, chapter in
                    NavigationLink {
                        ChapterView(book: book, chapter: chapter)
                    } label: {
                        chapterRow(title: chapter.title,
                                   isFavorite: store.favorites.contains(chapter.id))
                    }
                    .buttonStyle(PressableStyle())
                    if index < chapters.count - 1 {
                        Divider().overlay(DS.ColorToken.separator)
                    }
                }
            }
        }
    }

    private func chapterRow(title: String, isFavorite: Bool) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(DS.FontToken.body)
                .foregroundStyle(DS.ColorToken.textPrimary)
                .lineLimit(1)
            Spacer()
            if isFavorite {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 13))
                    .accessibilityLabel("已收藏")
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
            let metas = try await APIClient.shared.chapters(bookId: book.id)
            chapters = metas.sorted { $0.sort < $1.sort }
        } catch {
            if !Task.isCancelled { chaptersFailed = true }
        }
    }
}

/// 阅读页（build 6 大修，参考 YouVersion）：
/// 字号/行距/背景（白·米黄·夜间）设置持久化，目录抽屉，上一章/下一章，
/// 进度百分比，点按上下半屏翻页，选中文字高亮（UITextView 桥接），
/// 笔记/感想，分享卡片图，书签。远程章节拉后端原文并同步高亮/笔记/书签；
/// 本地 Seed 章节不拉接口，高亮/笔记/书签存本机 UserDefaults。
/// 进入即 recordRead（继续读卡真记录）；收藏同步后端并写 favoriteMeta 供离线展示。

// MARK: - 阅读主题与高亮色

enum ReadingTheme: String, CaseIterable {
    case white
    case sepia
    case night

    var title: String {
        switch self {
        case .white: return "白"
        case .sepia: return "米黄"
        case .night: return "夜间"
        }
    }

    var isNight: Bool { self == .night }

    var background: Color {
        switch self {
        case .white: return .white
        case .sepia: return Color(red: 0.965, green: 0.929, blue: 0.847)
        case .night: return Color(red: 0.07, green: 0.07, blue: 0.08)
        }
    }

    /// 卡片 / 按钮底（比页面底略深或略浅一档）。
    var surface: Color {
        switch self {
        case .white: return Color.black.opacity(0.045)
        case .sepia: return Color(red: 0.99, green: 0.973, blue: 0.91)
        case .night: return Color(red: 0.135, green: 0.135, blue: 0.145)
        }
    }

    var text: Color {
        switch self {
        case .white: return Color(red: 0.09, green: 0.09, blue: 0.09)
        case .sepia: return Color(red: 0.23, green: 0.18, blue: 0.12)
        case .night: return Color(red: 0.85, green: 0.82, blue: 0.76)
        }
    }

    var secondaryText: Color {
        switch self {
        case .white: return Color(red: 0.45, green: 0.45, blue: 0.47)
        case .sepia: return Color(red: 0.48, green: 0.41, blue: 0.30)
        case .night: return Color(red: 0.56, green: 0.54, blue: 0.50)
        }
    }

    var separator: Color {
        switch self {
        case .white: return Color.black.opacity(0.08)
        case .sepia: return Color(red: 0.45, green: 0.36, blue: 0.22).opacity(0.18)
        case .night: return Color.white.opacity(0.10)
        }
    }

    /// UITextView 正文色（与 text 对应）。
    var uiText: UIColor {
        switch self {
        case .white: return UIColor(red: 0.09, green: 0.09, blue: 0.09, alpha: 1)
        case .sepia: return UIColor(red: 0.23, green: 0.18, blue: 0.12, alpha: 1)
        case .night: return UIColor(red: 0.85, green: 0.82, blue: 0.76, alpha: 1)
        }
    }
}

private struct HighlightColorOption: Identifiable {
    let name: String
    let uiColor: UIColor
    let color: Color
    var id: String { name }
}

private enum HighlightPalette {
    static let options: [HighlightColorOption] = [
        HighlightColorOption(
            name: "yellow",
            uiColor: UIColor(red: 1.0, green: 0.914, blue: 0.643, alpha: 1),
            color: Color(red: 1.0, green: 0.914, blue: 0.643)),
        HighlightColorOption(
            name: "green",
            uiColor: UIColor(red: 0.80, green: 0.92, blue: 0.75, alpha: 1),
            color: Color(red: 0.80, green: 0.92, blue: 0.75)),
        HighlightColorOption(
            name: "pink",
            uiColor: UIColor(red: 0.98, green: 0.83, blue: 0.88, alpha: 1),
            color: Color(red: 0.98, green: 0.83, blue: 0.88)),
        HighlightColorOption(
            name: "blue",
            uiColor: UIColor(red: 0.78, green: 0.89, blue: 0.96, alpha: 1),
            color: Color(red: 0.78, green: 0.89, blue: 0.96)),
    ]

    static func uiColor(for name: String) -> UIColor {
        options.first { $0.name == name }?.uiColor ?? options[0].uiColor
    }

    static func color(for name: String) -> Color {
        options.first { $0.name == name }?.color ?? options[0].color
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
}

private struct NoteItem: Identifiable, Codable, Equatable {
    var id: String
    var backendId: String = ""
    var bookId: String
    var chapterId: String
    var body: String
}

private struct TocItem: Identifiable, Equatable {
    let id: String
    let title: String
}

/// 本地 Seed 章节的高亮/笔记/书签存本机（远程章节走后端，不进这里）。
private enum ReadingLocalStore {
    private static let highlightsKey = "reading.localHighlights"
    private static let notesKey = "reading.localNotes"
    private static let bookmarksKey = "reading.localBookmarks"

    static func loadHighlights() -> [HighlightItem] { load(highlightsKey) ?? [] }
    static func saveHighlights(_ items: [HighlightItem]) { save(items, highlightsKey) }
    static func loadNotes() -> [NoteItem] { load(notesKey) ?? [] }
    static func saveNotes(_ items: [NoteItem]) { save(items, notesKey) }
    /// bookId -> 已书签 chapterId 列表。
    static func loadBookmarks() -> [String: [String]] { load(bookmarksKey) ?? [:] }
    static func saveBookmarks(_ value: [String: [String]]) { save(value, bookmarksKey) }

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
    @AppStorage("reading.theme") private var themeRaw: String = ReadingTheme.white.rawValue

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
    @State private var bookmarkedChapterIds: Set<String> = []
    /// chapterId -> 后端书签 id（DELETE 时一并带上，拉不到时为空）。
    @State private var bookmarkIds: [String: String] = [:]

    @State private var selectedQuote: String?
    @State private var activeSelectionParagraph: Int?
    @State private var selectedColor = "yellow"
    @State private var selectionClearToken = 0
    @State private var selectionClearedAt: Date?
    /// 未登录时暂存的高亮/笔记/书签意图，登录成功后自动续上。
    @State private var pendingQuote: String?
    @State private var pendingColor = "yellow"
    @State private var pendingNoteSave = false
    @State private var pendingBookmark = false

    @State private var showSettings = false
    @State private var showToc = false
    @State private var showNoteEditor = false
    @State private var showLogin = false
    @State private var noteDraft = ""
    @State private var loginPrompt: String?
    @State private var toast: String?
    @State private var sharePayload: SharePayload?

    @State private var scrollProxy: ScrollViewProxy?
    @State private var viewportHeight: CGFloat = 0
    @State private var scrollFraction: Double = 0
    @State private var progressPercent = 0
    /// 引用盒子放 @State 里跨 struct 重建持久化，改其属性不触发重渲染。
    @State private var metricsBox = ReadingMetricsBox()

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

    /// 本地 Seed 章节（Profile 收藏列表仍在用此签名）。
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

    /// 按 id 直达远程章节（继续读卡 / 收藏 meta）。chapterId 传空表示该书第一章，加载时解析。
    init(bookId: String, bookTitle: String, chapterId: String, chapterTitle: String) {
        self.init(bookId: bookId, bookTitle: bookTitle,
                  chapterId: chapterId, chapterTitle: chapterTitle,
                  localChapters: [],
                  localOriginal: nil, localPlain: nil)
    }

    private var isLocal: Bool { !localChapters.isEmpty }
    private var theme: ReadingTheme { ReadingTheme(rawValue: themeRaw) ?? .white }
    private var originalText: String { original ?? "" }
    private var isFavorite: Bool {
        !resolvedChapterId.isEmpty && store.favorites.contains(resolvedChapterId)
    }
    private var isBookmarked: Bool {
        !resolvedChapterId.isEmpty && bookmarkedChapterIds.contains(resolvedChapterId)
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

    private var paragraphs: [String] {
        Self.splitParagraphs(originalText)
    }

    private var firstSentence: String {
        let sentences = Self.splitSentences(
            originalText.trimmingCharacters(in: .whitespacesAndNewlines))
        let sentence = sentences.first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return String(sentence.prefix(120))
    }

    private var selectedExistingHighlight: HighlightItem? {
        guard let quote = selectedQuote?.trimmingCharacters(in: .whitespacesAndNewlines),
              !quote.isEmpty else { return nil }
        return highlights.first {
            $0.chapterId == resolvedChapterId
                && $0.quote.trimmingCharacters(in: .whitespacesAndNewlines) == quote
        }
    }

    // MARK: 文本切分

    /// 按换行分段；超长段再按句切成 ~240 字一块，
    /// 保证翻页锚点密度，也让选中高亮落在单块内可回显。
    static func splitParagraphs(_ text: String) -> [String] {
        var result: [String] = []
        for raw in text.components(separatedBy: "\n") {
            let paragraph = raw.trimmingCharacters(in: .whitespaces)
            if paragraph.isEmpty { continue }
            if paragraph.count <= 420 {
                result.append(paragraph)
                continue
            }
            var chunk = ""
            for sentence in splitSentences(paragraph) {
                if !chunk.isEmpty, chunk.count + sentence.count > 240 {
                    result.append(chunk)
                    chunk = sentence
                } else {
                    chunk += sentence
                }
            }
            if !chunk.isEmpty { result.append(chunk) }
        }
        return result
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

    /// 段落富文本：宋体字号/行距/主题色 + 已保存高亮背景色（按 quote 匹配全部出现处）。
    private func attributedParagraph(_ text: String, isFirst: Bool) -> NSAttributedString {
        let size = CGFloat(fontSize)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = CGFloat(lineSpacing)
        style.alignment = .justified
        style.firstLineHeadIndent = isFirst ? 0 : size * 2
        let baseFont = UIFont.systemFont(ofSize: size)
        let font: UIFont
        if let descriptor = baseFont.fontDescriptor.withDesign(.serif) {
            font = UIFont(descriptor: descriptor, size: size)
        } else {
            font = baseFont
        }
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: theme.uiText,
            .paragraphStyle: style,
        ])
        let nsText = text as NSString
        // 高亮底色浅，夜间模式下高亮处文字改深色保证可读。
        let highlightTextColor = UIColor(red: 0.16, green: 0.13, blue: 0.08, alpha: 1)
        for highlight in highlights where highlight.chapterId == resolvedChapterId {
            guard !highlight.quote.isEmpty else { continue }
            var searchRange = NSRange(location: 0, length: nsText.length)
            while searchRange.length > 0 {
                let found = nsText.range(of: highlight.quote, options: [], range: searchRange)
                if found.location == NSNotFound { break }
                result.addAttributes([
                    .backgroundColor: HighlightPalette.uiColor(for: highlight.color),
                    .foregroundColor: highlightTextColor,
                ], range: found)
                let next = found.location + max(found.length, 1)
                if next >= nsText.length { break }
                searchRange = NSRange(location: next, length: nsText.length - next)
            }
        }
        return result
    }

    // MARK: 页面

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                        .id("readingTop")
                    chapterContent
                    actionRow
                    notesSection
                    highlightsSection
                    chapterEndNav
                    Color.clear
                        .frame(height: 1)
                        .id("readingEnd")
                }
                .padding(.horizontal, DS.Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 28)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: ReadingMetricsKey.self,
                            value: ReadingMetrics(
                                contentFrame: geo.frame(in: .named("readingScroll")),
                                paragraphFrames: [:]))
                    }
                )
            }
            .coordinateSpace(.named("readingScroll"))
            .onPreferenceChange(ReadingMetricsKey.self) { metrics in
                handleMetrics(metrics)
            }
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { viewportHeight = geo.size.height }
                        .onChange(of: geo.size) { _, newSize in
                            viewportHeight = newSize.height
                        }
                }
            )
            .onAppear { scrollProxy = proxy }
        }
        .background(theme.background.ignoresSafeArea())
        .overlay(alignment: .top) { progressBar }
        .overlay(alignment: .bottom) { selectionBar }
        .overlay(alignment: .bottom) { toastView }
        .animation(.spring(response: 0.35, dampingFraction: 0.85),
                   value: selectedQuote)
        .animation(.easeInOut(duration: 0.2), value: toast)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .navigationTitle(resolvedChapterTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(theme.isNight ? .dark : .light, for: .navigationBar)
        .toolbar { readingToolbar }
        .sheet(isPresented: $showSettings) {
            ReadingSettingsView(fontSize: $fontSize,
                                lineSpacing: $lineSpacing,
                                themeRaw: $themeRaw)
        }
        .sheet(isPresented: $showToc) {
            ChapterTocView(bookTitle: bookTitle,
                           items: tocItems,
                           currentId: resolvedChapterId,
                           bookmarkedChapterIds: bookmarkedChapterIds,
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
                           theme: theme,
                           onSave: { saveNote() })
        }
        .sheet(isPresented: $showLogin) {
            LoginView()
        }
        .sheet(item: $sharePayload) { payload in
            ActivityView(items: [payload.image, payload.text])
        }
        .alert("先登录", isPresented: Binding(
            get: { loginPrompt != nil },
            set: { if !$0 { loginPrompt = nil } }
        )) {
            Button("去登录") {
                loginPrompt = nil
                // 等 alert 收起再弹 sheet，避免呈现冲突被吞。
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
        .onChange(of: store.isLoggedIn) { _, loggedIn in
            if loggedIn {
                Task { @MainActor in
                    // 等登录 sheet 收起，再续暂存意图（可能要重开笔记编辑器）。
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    await afterLogin()
                }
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
                toggleBookmark()
            } label: {
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
            }
            .foregroundStyle(isBookmarked ? DS.ColorToken.brandRed : theme.text)
            .disabled(resolvedChapterId.isEmpty)
            .accessibilityLabel(isBookmarked ? "取消书签" : "加书签")

            Button {
                showNoteEditor = true
            } label: {
                Image(systemName: "square.and.pencil")
            }
            .foregroundStyle(theme.text)
            .accessibilityLabel("写感想")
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
                if isBookmarked {
                    Label("已加书签", systemImage: "bookmark.fill")
                        .foregroundStyle(DS.ColorToken.brandRed)
                }
                if isLocal {
                    Text("离线样本")
                }
            }
            .font(DS.FontToken.caption)
            .foregroundStyle(theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .simultaneousGesture(tapPageGesture)
    }

    /// 非正文区域（标题/白话）的点按翻页：按全局坐标分上下半屏。
    private var tapPageGesture: some Gesture {
        SpatialTapGesture(coordinateSpace: .global)
            .onEnded { value in
                pageByTap(down: value.location.y > UIScreen.main.bounds.height / 2)
            }
    }

    @ViewBuilder
    private var chapterContent: some View {
        if isLoading && original == nil {
            LoadingView(message: "正在打开这一章…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        } else if loadFailed && original == nil {
            EmptyStateView(icon: "wifi.exclamationmark",
                           title: "没打开这一章",
                           message: "网络不顺，稍后再试。",
                           actionTitle: "重试") {
                Task { @MainActor in await retryLoad() }
            }
            .foregroundStyle(theme.text)
        } else if original != nil {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, paragraph in
                    SelectableTextView(
                        paragraphIndex: index,
                        attributedText: attributedParagraph(paragraph, isFirst: index == 0),
                        tintColor: theme.isNight
                            ? UIColor(red: 0.95, green: 0.75, blue: 0.35, alpha: 1)
                            : UIColor(red: 0.80, green: 0.55, blue: 0.10, alpha: 1),
                        clearToken: selectionClearToken,
                        isActiveSelection: activeSelectionParagraph == index,
                        onSelectionChange: { paragraphIndex, quote in
                            handleSelection(paragraphIndex: paragraphIndex, quote: quote)
                        },
                        onHighlight: { quote in
                            saveHighlight(quote: quote, color: selectedColor)
                        },
                        onShare: { quote in
                            Task { @MainActor in shareCard(sentence: quote) }
                        },
                        onTapPage: { down in
                            pageByTap(down: down)
                        })
                    .id("para-\(index)")
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: ReadingMetricsKey.self,
                                value: ReadingMetrics(
                                    contentFrame: nil,
                                    paragraphFrames: [
                                        index: geo.frame(in: .named("readingScroll"))
                                    ]))
                        }
                    )
                }
                if let plain,
                   !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Divider()
                        .overlay(theme.separator)
                        .padding(.vertical, 4)
                    Text("白话")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                    Text(plain)
                        .font(.system(size: max(CGFloat(fontSize) - 3, 13)))
                        .foregroundStyle(theme.secondaryText)
                        .lineSpacing(CGFloat(lineSpacing) * 0.7)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentShape(Rectangle())
                        .simultaneousGesture(tapPageGesture)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            Button {
                speech.toggle(text: originalText)
            } label: {
                Label(speech.speaking ? "停止" : "听这一章",
                      systemImage: speech.speaking ? "stop.fill" : "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(theme.text, in: Capsule())
                    .foregroundStyle(theme.background)
            }
            .buttonStyle(PressableStyle())
            .disabled(originalText.isEmpty)
            .accessibilityLabel(speech.speaking ? "停止朗读" : "听这一章")

            Button {
                Task { @MainActor in shareCard(sentence: firstSentence) }
            } label: {
                Label("分享卡片", systemImage: "square.and.arrow.up")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(theme.surface, in: Capsule())
                    .foregroundStyle(theme.text)
                    .overlay(Capsule().stroke(theme.separator, lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
            .disabled(originalText.isEmpty)
            .accessibilityLabel("把本章首句做成卡片分享")

            Button {
                toggleFavorite()
            } label: {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 16))
                    .frame(width: 44, height: 44)
                    .background(theme.surface, in: Circle())
                    .foregroundStyle(isFavorite ? DS.ColorToken.brandRed : theme.text)
                    .overlay(Circle().stroke(theme.separator, lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
            .disabled(resolvedChapterId.isEmpty)
            .accessibilityLabel(isFavorite ? "取消收藏" : "收藏本章")
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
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
                    showNoteEditor = true
                } label: {
                    Label("写感想", systemImage: "square.and.pencil")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.text)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("写感想")
            }
            if notes.isEmpty {
                Text(notesEmptyText)
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
            } else {
                ForEach(notes) { note in
                    HStack(alignment: .top, spacing: 10) {
                        Text(note.body)
                            .font(DS.FontToken.body)
                            .foregroundStyle(theme.text)
                            .fixedSize(horizontal: false, vertical: true)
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
                }
            }
        }
    }

    private var notesEmptyText: String {
        if isLocal { return "离线样本的感想存在本机。写一句，留给明天的自己。" }
        if !store.isLoggedIn { return "登录后感想跟着账号走。写一句，留给明天的自己。" }
        return "写一句，留给明天的自己。"
    }

    @ViewBuilder
    private var highlightsSection: some View {
        let chapterHighlights = highlights.filter { $0.chapterId == resolvedChapterId }
        if !chapterHighlights.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("本章高亮")
                    .font(DS.FontToken.title)
                    .foregroundStyle(theme.text)
                ForEach(chapterHighlights) { highlight in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(HighlightPalette.color(for: highlight.color))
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
                }
            }
        }
    }

    private var chapterEndNav: some View {
        HStack(spacing: 12) {
            if let previousItem {
                Button {
                    switchChapter(to: previousItem)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("上一章")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(theme.secondaryText)
                            Text(previousItem.title)
                                .font(.system(size: 14, weight: .semibold))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(theme.text)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.surface,
                                in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                                     style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("上一章，\(previousItem.title)")
            }
            if let nextItem {
                Button {
                    switchChapter(to: nextItem)
                } label: {
                    HStack(spacing: 6) {
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("下一章")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(theme.secondaryText)
                            Text(nextItem.title)
                                .font(.system(size: 14, weight: .semibold))
                                .lineLimit(1)
                        }
                        Image(systemName: "chevron.right")
                    }
                    .foregroundStyle(theme.text)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .background(theme.surface,
                                in: RoundedRectangle(cornerRadius: DS.Radius.card,
                                                     style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("下一章，\(nextItem.title)")
            }
            if previousItem == nil && nextItem == nil && !tocItems.isEmpty {
                Text("只有这一章")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(theme.secondaryText)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider().overlay(theme.separator)
            HStack {
                Button {
                    if let previousItem { switchChapter(to: previousItem) }
                } label: {
                    Label("上一章", systemImage: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                }
                .disabled(previousItem == nil)
                .opacity(previousItem == nil ? 0.35 : 1)
                .accessibilityLabel("上一章")

                Spacer()
                VStack(spacing: 1) {
                    Text("\(progressPercent)%")
                        .font(.system(size: 14, weight: .bold))
                    Text(chapterProgressText)
                        .font(DS.FontToken.caption)
                        .foregroundStyle(theme.secondaryText)
                }
                .accessibilityLabel("已读 \(progressPercent)%，\(chapterProgressText)")
                Spacer()

                Button {
                    if let nextItem { switchChapter(to: nextItem) }
                } label: {
                    HStack(spacing: 4) {
                        Text("下一章")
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
            .padding(.vertical, 10)
            .background(theme.background)
        }
    }

    @ViewBuilder
    private var selectionBar: some View {
        if let quote = selectedQuote {
            VStack(alignment: .leading, spacing: 10) {
                Text(quote.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(2)
                HStack(spacing: 12) {
                    ForEach(HighlightPalette.options) { option in
                        Button {
                            selectedColor = option.name
                        } label: {
                            Circle()
                                .fill(option.color)
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle().stroke(
                                        selectedColor == option.name
                                            ? theme.text : theme.separator,
                                        lineWidth: selectedColor == option.name ? 2 : 1))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("高亮颜色")
                        .accessibilityAddTraits(
                            selectedColor == option.name ? [.isSelected] : [])
                    }
                    Spacer(minLength: 0)
                    if let existing = selectedExistingHighlight {
                        Button {
                            deleteHighlight(existing)
                            clearSelection()
                        } label: {
                            Label("取消高亮", systemImage: "highlighter")
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 14)
                                .frame(height: 38)
                                .background(theme.surface, in: Capsule())
                                .foregroundStyle(theme.text)
                                .overlay(Capsule().stroke(theme.separator, lineWidth: 1))
                        }
                        .buttonStyle(PressableStyle())
                    } else {
                        Button {
                            saveHighlight(quote: quote, color: selectedColor)
                        } label: {
                            Label("高亮", systemImage: "highlighter")
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 16)
                                .frame(height: 38)
                                .background(theme.text, in: Capsule())
                                .foregroundStyle(theme.background)
                        }
                        .buttonStyle(PressableStyle())
                    }
                    Button {
                        Task { @MainActor in shareCard(sentence: quote) }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 38, height: 38)
                            .background(theme.surface, in: Circle())
                            .foregroundStyle(theme.text)
                            .overlay(Circle().stroke(theme.separator, lineWidth: 1))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("把选中句子做成卡片分享")
                    Button {
                        clearSelection()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 38, height: 38)
                            .foregroundStyle(theme.secondaryText)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("取消选中")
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
        if let fetched = try? await APIClient.shared.chapters(bookId: bookId) {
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
                                                             chapterId: chapterId)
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
        metricsBox.paragraphFrames = [:]
        metricsBox.contentFrame = .zero
        scrollFraction = 0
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
        // 内容替换后滚回章首（等一帧让新内容布局）。
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.3)) {
                scrollProxy?.scrollTo("readingTop", anchor: .top)
            }
        }
    }

    private func recordRead() {
        guard !resolvedChapterId.isEmpty else { return }
        store.recordRead(bookId: bookId, bookTitle: bookTitle,
                         chapterId: resolvedChapterId,
                         chapterTitle: resolvedChapterTitle)
    }

    // MARK: 高亮 / 笔记 / 书签数据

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
            bookmarkedChapterIds = []
            bookmarkIds = [:]
            return
        }
        // 三个请求并行；任一失败保留现状（乐观更新的数据不被冲掉）。
        async let highlightsTask = try? await APIClient.shared.highlights(
            bookId: bookId, chapterId: chapterId)
        async let notesTask = try? await APIClient.shared.notes(
            bookId: bookId, chapterId: chapterId)
        async let bookmarksTask = try? await APIClient.shared.bookmarks(bookId: bookId)
        let remoteHighlights = await highlightsTask
        let remoteNotes = await notesTask
        let remoteBookmarks = await bookmarksTask
        guard resolvedChapterId == chapterId else { return }
        if let remoteHighlights {
            // 后端若忽略查询参数返回全部，这里再按书/章过滤一遍；同句去重。
            var seen = Set<String>()
            highlights = remoteHighlights.compactMap { item in
                guard !item.quote.isEmpty,
                      item.bookId.isEmpty || item.bookId == bookId,
                      item.chapterId.isEmpty || item.chapterId == chapterId,
                      seen.insert(item.quote).inserted
                else { return nil }
                return HighlightItem(id: item.id.isEmpty ? UUID().uuidString : item.id,
                                     backendId: item.id, bookId: bookId,
                                     chapterId: chapterId,
                                     quote: item.quote, color: item.color)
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
                                chapterId: chapterId, body: item.body)
            }
        }
        if let remoteBookmarks {
            let mine = remoteBookmarks.filter {
                ($0.bookId.isEmpty || $0.bookId == bookId) && !$0.chapterId.isEmpty
            }
            bookmarkedChapterIds = Set(mine.map(\.chapterId))
            bookmarkIds = Dictionary(
                mine.filter { !$0.id.isEmpty }.map { ($0.chapterId, $0.id) },
                uniquingKeysWith: { first, _ in first })
        }
    }

    private func loadLocalUserData() {
        highlights = ReadingLocalStore.loadHighlights().filter {
            $0.bookId == bookId && $0.chapterId == resolvedChapterId
        }
        notes = ReadingLocalStore.loadNotes().filter {
            $0.bookId == bookId && $0.chapterId == resolvedChapterId
        }
        bookmarkedChapterIds = Set(ReadingLocalStore.loadBookmarks()[bookId] ?? [])
        bookmarkIds = [:]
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

    private func persistLocalBookmarks() {
        var all = ReadingLocalStore.loadBookmarks()
        all[bookId] = Array(bookmarkedChapterIds).sorted()
        ReadingLocalStore.saveBookmarks(all)
    }

    /// 登录成功后：刷新本章数据，并续上未登录时暂存的意图。
    @MainActor
    private func afterLogin() async {
        await loadUserData()
        if let quote = pendingQuote {
            pendingQuote = nil
            saveHighlight(quote: quote, color: pendingColor)
        }
        if pendingBookmark {
            pendingBookmark = false
            if !isBookmarked { toggleBookmark() }
        }
        if pendingNoteSave {
            pendingNoteSave = false
            if !noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                showNoteEditor = true
            }
        }
    }

    private func requireLogin(_ message: String) {
        loginPrompt = message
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

    private func handleSelection(paragraphIndex: Int, quote: String?) {
        if let quote,
           !quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            activeSelectionParagraph = paragraphIndex
            selectedQuote = quote
        } else if activeSelectionParagraph == paragraphIndex {
            if selectedQuote != nil { selectionClearedAt = Date() }
            selectedQuote = nil
            activeSelectionParagraph = nil
        }
    }

    private func clearSelection() {
        if selectedQuote != nil { selectionClearedAt = Date() }
        selectedQuote = nil
        activeSelectionParagraph = nil
        selectionClearToken += 1
    }

    private func saveHighlight(quote: String, color: String) {
        let trimmed = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !resolvedChapterId.isEmpty else { return }
        if highlights.contains(where: {
            $0.chapterId == resolvedChapterId
                && $0.quote.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed
        }) {
            toast = "这句已经高亮过了"
            clearSelection()
            return
        }
        if isLocal {
            highlights.append(HighlightItem(id: UUID().uuidString, bookId: bookId,
                                           chapterId: resolvedChapterId,
                                           quote: trimmed, color: color))
            persistLocalHighlights()
            toast = "已高亮"
            clearSelection()
            return
        }
        guard store.isLoggedIn else {
            // 暂存选句，登录成功后自动保存（见 afterLogin）。
            pendingQuote = trimmed
            pendingColor = color
            clearSelection()
            requireLogin("登录后高亮跟着账号走，换手机也不丢。")
            return
        }
        let chapterId = resolvedChapterId
        let tempId = UUID().uuidString
        highlights.append(HighlightItem(id: tempId, bookId: bookId,
                                       chapterId: chapterId,
                                       quote: trimmed, color: color))
        clearSelection()
        Task { @MainActor in
            do {
                let created = try await APIClient.shared.addHighlight(
                    bookId: bookId, chapterId: chapterId,
                    quote: trimmed, color: color)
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

    private func deleteHighlight(_ highlight: HighlightItem) {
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
                                        color: highlight.color))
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
        if isLocal {
            notes.append(NoteItem(id: UUID().uuidString, bookId: bookId,
                                  chapterId: resolvedChapterId, body: body))
            persistLocalNotes()
            noteDraft = ""
            showNoteEditor = false
            toast = "感想已记下"
            return
        }
        guard store.isLoggedIn else {
            // 草稿保留，登录后自动重新打开编辑器（见 afterLogin）。
            pendingNoteSave = true
            showNoteEditor = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                requireLogin("登录后感想跟着账号走，换手机也不丢。")
            }
            return
        }
        let chapterId = resolvedChapterId
        let tempId = UUID().uuidString
        notes.append(NoteItem(id: tempId, bookId: bookId,
                              chapterId: chapterId, body: body))
        noteDraft = ""
        showNoteEditor = false
        Task { @MainActor in
            do {
                let created = try await APIClient.shared.addNote(
                    bookId: bookId, chapterId: chapterId, body: body)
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

    // MARK: 书签与收藏

    private func toggleBookmark() {
        guard !resolvedChapterId.isEmpty else { return }
        let chapterId = resolvedChapterId
        let adding = !bookmarkedChapterIds.contains(chapterId)
        if isLocal {
            if adding {
                bookmarkedChapterIds.insert(chapterId)
            } else {
                bookmarkedChapterIds.remove(chapterId)
            }
            persistLocalBookmarks()
            toast = adding ? "已加书签" : "已取消书签"
            return
        }
        guard store.isLoggedIn else {
            pendingBookmark = true
            requireLogin("登录后书签跟着账号走，换手机也不丢。")
            return
        }
        // 乐观更新，失败回滚。
        if adding {
            bookmarkedChapterIds.insert(chapterId)
        } else {
            bookmarkedChapterIds.remove(chapterId)
        }
        let existingId = bookmarkIds[chapterId] ?? ""
        Task { @MainActor in
            do {
                if adding {
                    let created = try await APIClient.shared.addBookmark(
                        bookId: bookId, chapterId: chapterId)
                    if let created, !created.id.isEmpty {
                        bookmarkIds[chapterId] = created.id
                    }
                    toast = "已加书签"
                } else {
                    try await APIClient.shared.deleteBookmark(
                        bookId: bookId, chapterId: chapterId, id: existingId)
                    bookmarkIds.removeValue(forKey: chapterId)
                    toast = "已取消书签"
                }
            } catch {
                if adding {
                    bookmarkedChapterIds.remove(chapterId)
                } else {
                    bookmarkedChapterIds.insert(chapterId)
                }
                handleAPIError(error, fallback: "书签没存上，再试一次。")
            }
        }
    }

    private func toggleFavorite() {
        guard !resolvedChapterId.isEmpty else { return }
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
    }

    // MARK: 翻页与进度

    private func handleMetrics(_ metrics: ReadingMetrics) {
        metricsBox.paragraphFrames = metrics.paragraphFrames
        if let frame = metrics.contentFrame {
            metricsBox.contentFrame = frame
        }
        guard viewportHeight > 0, metricsBox.contentFrame.height > 0 else { return }
        let maxOffset = metricsBox.contentFrame.height - viewportHeight
        let fraction: Double
        if maxOffset <= 0 {
            fraction = 1
        } else {
            fraction = min(max(Double(-metricsBox.contentFrame.minY / maxOffset), 0), 1)
        }
        // 只在百分比变化时写 @State，避免滚动时整页逐帧重渲染。
        let count = tocItems.count
        let overall: Double
        if count > 0, let index = currentIndex {
            overall = min(max((Double(index) + fraction) / Double(count), 0), 1)
        } else {
            overall = fraction
        }
        let percent = Int((overall * 100).rounded())
        if percent != progressPercent {
            progressPercent = percent
            scrollFraction = fraction
        }
    }

    private func updateProgressPercent() {
        progressPercent = Int((overallProgress * 100).rounded())
    }

    /// 点按翻页：下半屏滚一屏、上半屏回滚一屏。
    /// 有选区时点按只取消选区；选区刚取消的 0.35 秒内不翻页（防误触）。
    private func pageByTap(down: Bool) {
        if selectedQuote != nil {
            clearSelection()
            return
        }
        if let clearedAt = selectionClearedAt,
           Date().timeIntervalSince(clearedAt) < 0.35 {
            return
        }
        scrollPage(down: down)
    }

    private func scrollPage(down: Bool) {
        guard let proxy = scrollProxy, viewportHeight > 0 else { return }
        let frames = metricsBox.paragraphFrames
        let targetId: String
        let anchor: UnitPoint
        if down {
            // 第一个落在屏下约 0.82 屏处的段落，滚到屏顶即翻一屏。
            let threshold = viewportHeight * 0.82
            if let candidate = frames
                .filter({ $0.value.minY > threshold })
                .min(by: { $0.value.minY < $1.value.minY }) {
                targetId = "para-\(candidate.key)"
                anchor = .top
            } else {
                targetId = "readingEnd"
                anchor = .bottom
            }
        } else {
            let threshold = -viewportHeight * 0.82
            if let candidate = frames
                .filter({ $0.value.minY <= threshold })
                .max(by: { $0.value.minY < $1.value.minY }) {
                targetId = "para-\(candidate.key)"
                anchor = .top
            } else {
                targetId = "readingTop"
                anchor = .top
            }
        }
        withAnimation(.easeInOut(duration: 0.35)) {
            proxy.scrollTo(targetId, anchor: anchor)
        }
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
            text: "【卜卜经典】《\(bookTitle)》\(resolvedChapterTitle)：\(text)")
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
                Text("卜卜 · 经典")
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
            Text("卜卜好运 · 每日读一点经典")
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
    @Environment(\.dismiss) private var dismiss

    private var theme: ReadingTheme { ReadingTheme(rawValue: themeRaw) ?? .white }

    private let fontPresets: [(label: String, size: Double)] = [
        ("小", 16), ("中", 19), ("大", 22), ("特大", 26),
    ]
    private let spacingPresets: [(label: String, value: Double)] = [
        ("紧凑", 5), ("标准", 10), ("宽松", 16),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("阅读设置")
                    .font(DS.FontToken.title)
                Spacer()
                Button("完成") { dismiss() }
                    .font(.system(size: 15, weight: .semibold))
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("字号")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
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
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Slider(value: $fontSize, in: 15...28, step: 1)
                        .accessibilityLabel("字号")
                    Text("A")
                        .font(.system(size: 21, design: .serif))
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("行距")
                    .font(DS.FontToken.sub)
                    .foregroundStyle(DS.ColorToken.textSecondary)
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
                    .foregroundStyle(DS.ColorToken.textSecondary)
                HStack(spacing: 14) {
                    ForEach(ReadingTheme.allCases, id: \.rawValue) { option in
                        Button {
                            themeRaw = option.rawValue
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(option.background)
                                        .frame(width: 64, height: 48)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12,
                                                             style: .continuous)
                                                .stroke(themeRaw == option.rawValue
                                                            ? Color.primary
                                                            : Color.primary.opacity(0.15),
                                                        lineWidth: themeRaw == option.rawValue ? 2 : 1))
                                    Text("道")
                                        .font(.system(size: 17, design: .serif))
                                        .foregroundStyle(option.text)
                                }
                                Text(option.title)
                                    .font(DS.FontToken.caption)
                                    .foregroundStyle(themeRaw == option.rawValue
                                                        ? Color.primary
                                                        : DS.ColorToken.textSecondary)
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

            Text("道可道，非常道。名可名，非常名。")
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

            Spacer(minLength: 0)
        }
        .padding(20)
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
                .background(selected ? Color.primary : Color.primary.opacity(0.05),
                            in: Capsule())
                .foregroundStyle(selected ? DS.ColorToken.onAccent : Color.primary)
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
    let bookmarkedChapterIds: Set<String>
    let theme: ReadingTheme
    var onSelect: (TocItem) -> Void
    var onRetry: () -> Void
    @Environment(\.dismiss) private var dismiss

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
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                tocRow(index: index, item: item)
                                    .id(item.id)
                                if index < items.count - 1 {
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
                }
            }
        }
        .background(theme.background.ignoresSafeArea())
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
                if bookmarkedChapterIds.contains(item.id) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(DS.ColorToken.brandRed)
                        .accessibilityLabel("已加书签")
                }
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
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { editorFocused = true }
    }
}

// MARK: - 可选正文（UITextView 桥接）

/// 单段可选文本：长按选字，系统菜单加「高亮 / 分享卡片」，
/// 单击（等双击判定失败后）按上下半屏翻页。自身不滚动，高度自适应，
/// 外层 SwiftUI ScrollView 负责整页滚动。
private struct SelectableTextView: UIViewRepresentable {
    let paragraphIndex: Int
    let attributedText: NSAttributedString
    let tintColor: UIColor
    /// 递增即清除本段选区（保存高亮/切章/点取消时）。
    let clearToken: Int
    /// 当前选区是否在本段；不是则清掉本段残留选区。
    let isActiveSelection: Bool
    var onSelectionChange: (Int, String?) -> Void
    var onHighlight: (String) -> Void
    var onShare: (String) -> Void
    /// true = 点了下半屏（下一页），false = 上半屏（上一页）。
    var onTapPage: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.dataDetectorTypes = []
        textView.adjustsFontForContentSizeCategory = false
        textView.delegate = context.coordinator
        textView.tintColor = tintColor
        textView.attributedText = attributedText

        // 单击翻页要等双击（选词）判定失败，避免双击选词时误翻页。
        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = context.coordinator
        let doubleTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = context.coordinator
        tap.require(toFail: doubleTap)
        textView.addGestureRecognizer(tap)
        textView.addGestureRecognizer(doubleTap)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        if textView.attributedText != attributedText {
            let selected = textView.selectedRange
            textView.attributedText = attributedText
            // 字号/行距/主题变化时尽量保留选区。
            if selected.length > 0,
               selected.location + selected.length <= attributedText.length {
                textView.selectedRange = selected
            }
        }
        if textView.tintColor != tintColor {
            textView.tintColor = tintColor
        }
        if context.coordinator.lastClearToken != clearToken {
            context.coordinator.lastClearToken = clearToken
            if textView.selectedRange.length > 0 {
                textView.selectedRange = NSRange(location: 0, length: 0)
            }
        } else if !isActiveSelection, textView.selectedRange.length > 0 {
            // 选区已移到别的段落，清掉本段残留高亮选区。
            textView.selectedRange = NSRange(location: 0, length: 0)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView,
                      context: Context) -> CGSize? {
        let width = proposal.width ?? (UIScreen.main.bounds.width - 40)
        guard width > 0 else { return nil }
        let size = uiView.sizeThatFits(
            CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(size.height))
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: SelectableTextView
        var lastClearToken: Int

        init(_ parent: SelectableTextView) {
            self.parent = parent
            self.lastClearToken = parent.clearToken
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            let range = textView.selectedRange
            let nsText = (textView.attributedText?.string ?? "") as NSString
            guard range.length > 0,
                  range.location + range.length <= nsText.length else {
                parent.onSelectionChange(parent.paragraphIndex, nil)
                return
            }
            parent.onSelectionChange(parent.paragraphIndex,
                                     nsText.substring(with: range))
        }

        /// 长按选字菜单：系统菜单（拷贝等）前加「高亮 / 分享卡片」。
        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            let nsText = (textView.attributedText?.string ?? "") as NSString
            guard range.length > 0,
                  range.location + range.length <= nsText.length else {
                return UIMenu(children: suggestedActions)
            }
            let quote = nsText.substring(with: range)
            let highlight = UIAction(
                title: "高亮",
                image: UIImage(systemName: "highlighter")) { [weak self] _ in
                self?.parent.onHighlight(quote)
            }
            let share = UIAction(
                title: "分享卡片",
                image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                self?.parent.onShare(quote)
            }
            return UIMenu(children: [highlight, share] + suggestedActions)
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            // 有选区时点按只取消选区（系统行为），不翻页；
            // 父视图还会用 selectedQuote 再挡一层。
            if textView.selectedRange.length > 0 { return }
            let point = gesture.location(in: nil)
            let height = textView.window?.bounds.height
                ?? UIScreen.main.bounds.height
            parent.onTapPage(point.y > height / 2)
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            // 只为让单击等双击判定失败；选词交给 UITextView 自己。
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}

// MARK: - 朗读

private final class SpeechController: NSObject, ObservableObject,
                                     AVSpeechSynthesizerDelegate {
    @Published private(set) var speaking = false
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func toggle(text: String) {
        if synthesizer.isSpeaking {
            stop()
        } else {
            guard !text.isEmpty else { return }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
            utterance.rate = 0.46
            synthesizer.speak(utterance)
            speaking = true
        }
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        speaking = false
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.speaking = false }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.speaking = false }
    }
}

// MARK: - 滚动度量（进度 + 翻页锚点）

private struct ReadingMetrics: Equatable {
    var contentFrame: CGRect?
    var paragraphFrames: [Int: CGRect] = [:]
}

private struct ReadingMetricsKey: PreferenceKey {
    static var defaultValue = ReadingMetrics()

    static func reduce(value: inout ReadingMetrics,
                       nextValue: () -> ReadingMetrics) {
        let next = nextValue()
        if let frame = next.contentFrame {
            value.contentFrame = frame
        }
        value.paragraphFrames.merge(next.paragraphFrames) { _, new in new }
    }
}

/// 段落 frame 存引用盒子，滚动时更新不触发整页重渲染；
/// 只有进度百分比变化时才写 @State。
private final class ReadingMetricsBox {
    var contentFrame: CGRect = .zero
    var paragraphFrames: [Int: CGRect] = [:]
}
