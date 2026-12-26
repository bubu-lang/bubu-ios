import SwiftUI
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

/// 阅读页：远程章节拉原文（plain 为空不显示白话段），本地 Seed 章节直接显示不拉接口。
/// 进入即 recordRead（继续读卡真记录）；收藏同步后端并写 favoriteMeta 供离线展示。
struct ChapterView: View {
    private let bookId: String
    private let bookTitle: String
    /// 本地章节原文/白话（非 nil 即本地兜底，不拉接口）；远程为 nil，靠接口填充。
    private let localOriginal: String?
    private let localPlain: String?

    @EnvironmentObject private var store: BubuStore
    @State private var original: String?
    @State private var plain: String?
    @State private var isLoading: Bool
    @State private var loadFailed = false
    /// 实际章节 id/标题：chapterId 传空时（道德经第一章入口）加载时解析为首章后回填。
    @State private var resolvedChapterId: String
    @State private var resolvedChapterTitle: String
    @State private var note: String = ""
    @State private var speaking = false
    private let synthesizer = AVSpeechSynthesizer()

    private init(bookId: String, bookTitle: String,
                 chapterId: String, chapterTitle: String,
                 localOriginal: String?, localPlain: String?) {
        self.bookId = bookId
        self.bookTitle = bookTitle
        self.localOriginal = localOriginal
        self.localPlain = localPlain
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
                  localOriginal: chapter.original, localPlain: chapter.plain)
    }

    /// 远程章节（章节目录点进）。
    init(book: APIClient.RemoteBook, chapter: APIClient.ChapterMeta) {
        self.init(bookId: book.id, bookTitle: book.title,
                  chapterId: chapter.id, chapterTitle: chapter.title,
                  localOriginal: nil, localPlain: nil)
    }

    /// 按 id 直达远程章节（继续读卡 / 收藏 meta）。chapterId 传空表示该书第一章，加载时解析。
    init(bookId: String, bookTitle: String, chapterId: String, chapterTitle: String) {
        self.init(bookId: bookId, bookTitle: bookTitle,
                  chapterId: chapterId, chapterTitle: chapterTitle,
                  localOriginal: nil, localPlain: nil)
    }

    private var originalText: String { original ?? "" }
    private var isFavorite: Bool {
        !resolvedChapterId.isEmpty && store.favorites.contains(resolvedChapterId)
    }

    /// 原文首句高亮（黄底），其余正常——YouVersion 划线感。
    private func highlightedOriginal(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        if let dot = text.firstIndex(of: "。") {
            let head = String(text[...dot])
            if let range = attributed.range(of: head) {
                attributed[range].backgroundColor = DS.ColorToken.highlight
            }
        }
        return attributed
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(bookTitle) · \(resolvedChapterTitle)")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    if isLoading && original == nil {
                        LoadingView(message: "正在打开这一章…")
                    } else if loadFailed && original == nil {
                        EmptyStateView(icon: "wifi.exclamationmark",
                                       title: "没打开这一章",
                                       message: "网络不顺，稍后再试。",
                                       actionTitle: "重试") {
                            Task { await load() }
                        }
                    } else if let original {
                        Text(highlightedOriginal(original))
                            .font(DS.FontToken.reading)
                            .lineSpacing(19 * 0.9)
                            .fixedSize(horizontal: false, vertical: true)
                        if let plain,
                           !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(plain)
                                .font(.system(size: 15))
                                .foregroundStyle(DS.ColorToken.textSecondary)
                                .lineSpacing(6)
                                .padding(.top, 10)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard(padding: 20)
                .riseIn(0)

                HStack(spacing: 12) {
                    Button {
                        toggleSpeech()
                    } label: {
                        Label(speaking ? "停止" : "听这一章",
                              systemImage: speaking ? "stop.fill" : "play.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Color.primary, in: Capsule())
                            .foregroundStyle(DS.ColorToken.onAccent)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(originalText.isEmpty)
                    .accessibilityLabel(speaking ? "停止朗读" : "听这一章")

                    ShareLink(item: "【卜卜经典】《\(bookTitle)》\(resolvedChapterTitle)：\(originalText)") {
                        Label("分享", systemImage: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(DS.ColorToken.card, in: Capsule())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .overlay(Capsule().stroke(DS.ColorToken.separator, lineWidth: 1))
                    }
                    .disabled(originalText.isEmpty)
                    .accessibilityLabel("分享本章原文")

                    Button {
                        toggleFavorite()
                    } label: {
                        Image(systemName: isFavorite ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 16))
                            .frame(width: 44, height: 44)
                            .background(DS.ColorToken.card, in: Circle())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .overlay(Circle().stroke(DS.ColorToken.separator, lineWidth: 1))
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(resolvedChapterId.isEmpty)
                    .accessibilityLabel(isFavorite ? "取消收藏" : "收藏本章")
                }
                .riseIn(1)

                VStack(alignment: .leading, spacing: 8) {
                    Text("我的感想")
                        .font(DS.FontToken.title)
                    TextEditor(text: $note)
                        .font(DS.FontToken.body)
                        .frame(minHeight: 72)
                        .scrollContentBackground(.hidden)
                        .accessibilityLabel("写下感想")
                    if note.isEmpty {
                        Text("写一句，留给明天的自己。")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                    }
                }
                .dsCard()
                .riseIn(2)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(resolvedChapterTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onDisappear { synthesizer.stopSpeaking(at: .immediate) }
    }

    @MainActor
    private func load() async {
        // 进入即记阅读记录（章节 id 已知时）；本地章节到此为止，不拉接口。
        if !resolvedChapterId.isEmpty { recordRead() }
        guard localOriginal == nil, original == nil else { return }
        isLoading = true
        loadFailed = false
        defer { isLoading = false }
        do {
            var chapterId = resolvedChapterId
            if chapterId.isEmpty {
                // 第一章入口：先拉目录取首章，再拉原文。
                let metas = try await APIClient.shared.chapters(bookId: bookId)
                guard let first = metas.sorted(by: { $0.sort < $1.sort }).first else {
                    throw URLError(.badServerResponse)
                }
                chapterId = first.id
                resolvedChapterId = first.id
                resolvedChapterTitle = first.title
            }
            let detail = try await APIClient.shared.chapter(bookId: bookId,
                                                             chapterId: chapterId)
            original = detail.original
            plain = detail.plain
            if !detail.title.isEmpty { resolvedChapterTitle = detail.title }
            recordRead()
        } catch {
            if !Task.isCancelled { loadFailed = true }
        }
    }

    private func recordRead() {
        guard !resolvedChapterId.isEmpty else { return }
        store.recordRead(bookId: bookId, bookTitle: bookTitle,
                         chapterId: resolvedChapterId,
                         chapterTitle: resolvedChapterTitle)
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

    private func toggleSpeech() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            speaking = false
        } else {
            guard !originalText.isEmpty else { return }
            let utterance = AVSpeechUtterance(string: originalText)
            utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
            utterance.rate = 0.46
            synthesizer.speak(utterance)
            speaking = true
        }
    }
}
