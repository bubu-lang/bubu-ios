import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var store: BubuStore

    private var favoriteChapters: [(Book, Chapter)] {
        SeedData.books.flatMap { book in
            book.chapters.filter { store.favorites.contains($0.id) }.map { (book, $0) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: DS.Spacing.m) {
                        Text("卜")
                            .font(.title.bold())
                            .frame(width: 56, height: 56)
                            .background(DS.ColorToken.accent, in: Circle())
                            .foregroundStyle(DS.ColorToken.onAccent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text(store.nickname).font(.headline)
                            Text("好运值 \(store.luck) · 连卜 \(store.streak) 天")
                                .font(DS.FontToken.caption)
                                .foregroundStyle(DS.ColorToken.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                Section("生日档案") {
                    BirthInputView(profile: $store.profile)
                }

                Section("计划进度") {
                    LabeledContent("7天转运", value: "未开始")
                    LabeledContent("7天八段锦", value: "未开始")
                    LabeledContent("21天道德经", value: "未开始")
                }

                Section("收藏") {
                    if favoriteChapters.isEmpty {
                        EmptyStateView(icon: "bookmark",
                                       title: "还没收藏",
                                       message: "读书时点收藏本章，会收在这里。")
                    } else {
                        ForEach(Array(favoriteChapters.enumerated()), id: \.offset) { _, pair in
                            let book = pair.0
                            let chapter = pair.1
                            NavigationLink {
                                ChapterView(book: book, chapter: chapter)
                            } label: {
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text("《\(book.title)》\(chapter.title)").font(.headline)
                                    Text(chapter.original)
                                        .font(DS.FontToken.caption)
                                        .foregroundStyle(DS.ColorToken.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }

                Section("记录") {
                    LabeledContent("打卡天数", value: "\(store.checkinDays.count) 天")
                    LabeledContent("收藏章节", value: "\(store.favorites.count) 章")
                }

                Section("设置") {
                    HStack {
                        Text("昵称")
                        Spacer()
                        TextField("昵称", text: $store.nickname)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("昵称")
                    }
                    LabeledContent("版本", value: "1.0.0")
                    Text("卜卜仅供娱乐与自我探索，不构成医疗、法律或投资建议。")
                        .font(DS.FontToken.caption)
                        .foregroundStyle(DS.ColorToken.textSecondary)
                }
            }
            .navigationTitle("我的")
        }
    }
}
