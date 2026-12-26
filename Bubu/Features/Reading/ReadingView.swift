import SwiftUI
import AVFoundation

/// 经典页：卜卜的「Bible」——书目列表 + 继续读，点进阅读页。
@MainActor
final class ReadingViewModel: ObservableObject {
    @Published var query: String = ""
    var filteredBooks: [Book] {
        guard !query.isEmpty else { return SeedData.books }
        return SeedData.books.filter {
            $0.title.contains(query) || $0.author.contains(query) || $0.intro.contains(query)
        }
    }
}

/// 书封色块配色（按书 id 确定性取色）。
enum BookCover {
    static let palette: [(Color, Color)] = [
        (Color(red: 0.07, green: 0.07, blue: 0.07), .white),
        (Color(red: 0.91, green: 0.88, blue: 0.80), Color(red: 0.12, green: 0.10, blue: 0.08)),
        (Color(red: 0.45, green: 0.12, blue: 0.14), .white),
        (Color(red: 0.13, green: 0.25, blue: 0.23), .white),
        (Color(red: 0.16, green: 0.22, blue: 0.38), .white),
        (Color(red: 0.55, green: 0.42, blue: 0.24), .white),
    ]

    static func colors(for book: Book) -> (Color, Color) {
        let hash = book.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[hash % palette.count]
    }
}

struct BookCoverView: View {
    let book: Book
    var width: CGFloat = 44
    var height: CGFloat = 58

    var body: some View {
        let colors = BookCover.colors(for: book)
        Text(book.title)
            .font(.system(size: width * 0.3, weight: .semibold, design: .serif))
            .foregroundStyle(colors.1)
            .multilineTextAlignment(.center)
            .padding(4)
            .frame(width: width, height: height)
            .background(colors.0,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct ReadingView: View {
    @StateObject private var viewModel = ReadingViewModel()
    private let layers = ["卜书", "静心", "哲学"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                    Text("经典")
                        .font(DS.FontToken.pageTitle)
                        .riseIn(0)

                    SearchField(text: $viewModel.query, prompt: "搜书名、作者")
                        .riseIn(1)

                    if viewModel.query.isEmpty {
                        continueCard.riseIn(2)
                    }

                    if viewModel.filteredBooks.isEmpty {
                        EmptyStateView(icon: "book.closed",
                                       title: "没找到这本书",
                                       message: "换个书名或作者试试。")
                            .dsCard()
                    } else {
                        ForEach(Array(layers.enumerated()), id: \.offset) { layerIndex, layer in
                            let books = viewModel.filteredBooks.filter { $0.layer == layer }
                            if !books.isEmpty {
                                VStack(alignment: .leading, spacing: 0) {
                                    SectionHeader(title: layer)
                                        .padding(.top, 10)
                                        .padding(.bottom, 6)
                                    ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                                        NavigationLink {
                                            BookDetailView(book: book)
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
        }
    }

    private func bookRow(_ book: Book) -> some View {
        HStack(spacing: 16) {
            BookCoverView(book: book)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ColorToken.textPrimary)
                Text("\(book.author) · \(book.intro)")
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
        .accessibilityLabel("\(book.title)，\(book.author)，\(book.intro)")
    }

    private var continueCard: some View {
        let book = SeedData.books.first { $0.id == "daodejing" } ?? SeedData.books[0]
        return NavigationLink {
            ChapterView(book: book, chapter: book.chapters[min(1, book.chapters.count - 1)])
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("继续读")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text("道德经 · 第八章")
                        .font(DS.FontToken.title)
                        .foregroundStyle(DS.ColorToken.textPrimary)
                    Text("上善若水，水善利万物而不争。")
                        .font(.system(size: 14, design: .serif))
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .lineLimit(1)
                    ProgressBar(fraction: 8.0 / 81.0)
                        .padding(.top, 4)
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
        .buttonStyle(PressableStyle())
        .accessibilityLabel("继续读道德经第八章")
    }
}

struct BookDetailView: View {
    let book: Book
    @EnvironmentObject private var store: BubuStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                HStack(spacing: 18) {
                    BookCoverView(book: book, width: 72, height: 96)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(book.title)
                            .font(.system(size: 24, weight: .bold, design: .serif))
                        Text("\(book.layer) · \(book.author)")
                            .font(DS.FontToken.sub)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                        Text(book.intro)
                            .font(DS.FontToken.body)
                            .foregroundStyle(DS.ColorToken.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .dsCard()
                .riseIn(0)

                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "章节")
                        .padding(.bottom, 4)
                    ForEach(Array(book.chapters.enumerated()), id: \.element.id) { index, chapter in
                        NavigationLink {
                            ChapterView(book: book, chapter: chapter)
                        } label: {
                            HStack(spacing: 12) {
                                Text(chapter.title)
                                    .font(DS.FontToken.body)
                                    .foregroundStyle(DS.ColorToken.textPrimary)
                                Spacer()
                                if store.favorites.contains(chapter.id) {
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
                        .buttonStyle(PressableStyle())
                        if index < book.chapters.count - 1 {
                            Divider().overlay(DS.ColorToken.separator)
                        }
                    }
                }
                .dsCard()
                .riseIn(1)
            }
            .padding(.horizontal, DS.Spacing.page)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.ColorToken.background)
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ChapterView: View {
    let book: Book
    let chapter: Chapter
    @EnvironmentObject private var store: BubuStore
    @State private var note: String = ""
    @State private var speaking = false
    private let synthesizer = AVSpeechSynthesizer()

    /// 原文首句高亮（黄底），其余正常——YouVersion 划线感。
    private var highlightedOriginal: AttributedString {
        var text = AttributedString(chapter.original)
        if let dot = chapter.original.firstIndex(of: "。") {
            let head = String(chapter.original[...dot])
            if let range = text.range(of: head) {
                text[range].backgroundColor = DS.ColorToken.highlight
            }
        }
        return text
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.cardGap) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(book.title) · \(chapter.title)")
                        .font(DS.FontToken.sub)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(highlightedOriginal)
                        .font(DS.FontToken.reading)
                        .lineSpacing(19 * 0.9)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(chapter.plain)
                        .font(.system(size: 15))
                        .foregroundStyle(DS.ColorToken.textSecondary)
                        .lineSpacing(6)
                        .padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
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
                    .accessibilityLabel(speaking ? "停止朗读" : "听这一章")

                    ShareLink(item: "【卜卜经典】《\(book.title)》\(chapter.title)：\(chapter.original)") {
                        Label("做分享图", systemImage: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(DS.ColorToken.card, in: Capsule())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .overlay(Capsule().stroke(DS.ColorToken.separator, lineWidth: 1))
                    }
                    .accessibilityLabel("分享本章")

                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                            store.toggleFavorite(chapter.id)
                        }
                    } label: {
                        Image(systemName: store.favorites.contains(chapter.id)
                              ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 16))
                            .frame(width: 44, height: 44)
                            .background(DS.ColorToken.card, in: Circle())
                            .foregroundStyle(DS.ColorToken.textPrimary)
                            .overlay(Circle().stroke(DS.ColorToken.separator, lineWidth: 1))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(store.favorites.contains(chapter.id) ? "取消收藏" : "收藏本章")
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
        .navigationTitle(chapter.title)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { synthesizer.stopSpeaking(at: .immediate) }
    }

    private func toggleSpeech() {
        if speaking {
            synthesizer.stopSpeaking(at: .immediate)
            speaking = false
        } else {
            let utterance = AVSpeechUtterance(string: chapter.original + "。" + chapter.plain)
            utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
            utterance.rate = 0.46
            synthesizer.speak(utterance)
            speaking = true
        }
    }
}
