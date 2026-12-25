import SwiftUI

@MainActor
final class ReadingViewModel: ObservableObject {
    @Published var query: String = ""
    var filteredBooks: [Book] {
        guard !query.isEmpty else { return SeedData.books }
        return SeedData.books.filter { $0.title.contains(query) || $0.author.contains(query) }
    }
}

struct ReadingView: View {
    @StateObject private var viewModel = ReadingViewModel()
    private let layers = ["卜书", "静心", "哲学"]

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.filteredBooks.isEmpty {
                    EmptyStateView(icon: "book.closed",
                                   title: "没找到这本书",
                                   message: "换个书名或作者试试。")
                } else {
                    List {
                        ForEach(layers, id: \.self) { layer in
                            let books = viewModel.filteredBooks.filter { $0.layer == layer }
                            if !books.isEmpty {
                                Section(layer) {
                                    ForEach(books) { book in
                                        NavigationLink {
                                            BookDetailView(book: book)
                                        } label: {
                                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                                Text("《\(book.title)》").font(.headline)
                                                Text("\(book.author) · \(book.intro)")
                                                    .font(DS.FontToken.caption)
                                                    .foregroundStyle(DS.ColorToken.textSecondary)
                                            }
                                        }
                                        .accessibilityLabel("\(book.title)，\(book.author)，\(book.intro)")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("读书")
            .searchable(text: $viewModel.query, prompt: "搜书名或作者")
        }
    }
}

struct BookDetailView: View {
    let book: Book
    @EnvironmentObject private var store: BubuStore

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text("《\(book.title)》").font(DS.FontToken.display)
                    Text("\(book.layer) · \(book.author)")
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(book.intro)
                }
                .padding(.vertical, DS.Spacing.s)
            }
            Section("章节") {
                ForEach(book.chapters) { chapter in
                    NavigationLink {
                        ChapterView(book: book, chapter: chapter)
                    } label: {
                        HStack {
                            Text(chapter.title)
                            Spacer()
                            if store.favorites.contains(chapter.id) {
                                Image(systemName: "bookmark.fill")
                                    .accessibilityLabel("已收藏")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ChapterView: View {
    let book: Book
    let chapter: Chapter
    @EnvironmentObject private var store: BubuStore
    @State private var note: String = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                Text(chapter.title).font(DS.FontToken.title)
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text("原文")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(chapter.original)
                        .font(.system(.title3, design: .serif))
                        .lineSpacing(6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()

                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text("白话")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                    Text(chapter.plain).font(DS.FontToken.body).lineSpacing(4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()

                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    Text("我的感想").font(.headline)
                    TextEditor(text: $note)
                        .frame(minHeight: 80)
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(DS.ColorToken.separator, lineWidth: 0.5))
                        .accessibilityLabel("写下感想")
                }

                HStack(spacing: DS.Spacing.m) {
                    Button {
                        store.toggleFavorite(chapter.id)
                    } label: {
                        Label(store.favorites.contains(chapter.id) ? "已收藏" : "收藏本章",
                              systemImage: store.favorites.contains(chapter.id) ? "bookmark.fill" : "bookmark")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(store.favorites.contains(chapter.id) ? "取消收藏" : "收藏本章")

                    ShareLink(item: "【卜卜读书】《\(book.title)》\(chapter.title)：\(chapter.original)") {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("分享本章")
                }
            }
            .padding(DS.Spacing.m)
        }
        .navigationTitle(chapter.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
