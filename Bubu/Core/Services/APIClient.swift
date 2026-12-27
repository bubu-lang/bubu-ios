import Foundation
import Security

/// 后端 API 客户端：https://snaptiksave.pro（Cloudflare Workers + D1）。
/// 约定（见 bubu-backend/src/index.ts）：
/// - 鉴权 Authorization: Bearer <session token>，token 存 Keychain；
/// - 错误统一 { error: { code, message } }，message 可直接展示；
/// - 网络层：async/await、20 秒超时、GET 失败重试 2 次（指数退避）。
struct APIClient {
    static let shared = APIClient()

    var baseURL = URL(string: "https://snaptiksave.pro")!
    var session: URLSession = .shared

    // MARK: 响应模型

    struct DailyVerse: Decodable {
        let id: String
        let date: String
        let text: String
        let source: String
        let likeCount: Int
        /// 该句所在书/章节（后端 /daily 返回；老数据可能没有，nil 时不显示「阅读整篇」）。
        let bookId: String?
        let chapterId: String?
        let bookTitle: String?
        let chapterTitle: String?

        enum CodingKeys: String, CodingKey {
            case id, date, text, source
            case likeCount = "like_count"
            case bookId, chapterId, bookTitle, chapterTitle
            case bookIdSnake = "book_id"
            case chapterIdSnake = "chapter_id"
            case bookTitleSnake = "book_title"
            case chapterTitleSnake = "chapter_title"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            date = try c.decode(String.self, forKey: .date)
            text = try c.decode(String.self, forKey: .text)
            source = try c.decode(String.self, forKey: .source)
            likeCount = try c.decode(Int.self, forKey: .likeCount)
            // 书/章字段兼容 camelCase 与 snake_case 两种后端写法。
            bookId = try c.decodeIfPresent(String.self, forKey: .bookId)
                ?? c.decodeIfPresent(String.self, forKey: .bookIdSnake)
            chapterId = try c.decodeIfPresent(String.self, forKey: .chapterId)
                ?? c.decodeIfPresent(String.self, forKey: .chapterIdSnake)
            bookTitle = try c.decodeIfPresent(String.self, forKey: .bookTitle)
                ?? c.decodeIfPresent(String.self, forKey: .bookTitleSnake)
            chapterTitle = try c.decodeIfPresent(String.self, forKey: .chapterTitle)
                ?? c.decodeIfPresent(String.self, forKey: .chapterTitleSnake)
        }
    }

    struct DailyResponse: Decodable { let daily: DailyVerse }
    struct OkResponse: Decodable { let ok: Bool }
    struct AuthResponse: Decodable { let token: String; let userId: String }
    struct CheckinResponse: Decodable { let ok: Bool; let days: Int }
    struct LuckResponse: Decodable { let value: Int }

    struct DivinationResponse: Decodable {
        let chart: JSONValue
        let interpretation: String
        let cached: Bool
    }

    /// 盘面是后端任意 JSON，先原样接住再格式化展示。
    enum JSONValue: Decodable {
        case string(String)
        case number(Double)
        case bool(Bool)
        case object([String: JSONValue])
        case array([JSONValue])
        case null

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if c.decodeNil() { self = .null }
            else if let v = try? c.decode(Bool.self) { self = .bool(v) }
            else if let v = try? c.decode(Double.self) { self = .number(v) }
            else if let v = try? c.decode(String.self) { self = .string(v) }
            else if let v = try? c.decode([String: JSONValue].self) { self = .object(v) }
            else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
            else { self = .null }
        }

        /// 盘面展示文本：对象逐行「键：值」，嵌套缩进。
        var displayText: String { lines(indent: 0).joined(separator: "\n") }

        private func lines(indent: Int) -> [String] {
            let pad = String(repeating: "  ", count: indent)
            switch self {
            case .string(let v): return [pad + v]
            case .number(let v):
                return [pad + (v == v.rounded() ? String(Int(v)) : String(v))]
            case .bool(let v): return [pad + (v ? "是" : "否")]
            case .null: return [pad + "—"]
            case .array(let items):
                if items.allSatisfy({ if case .object = $0 { return false }; return true }) {
                    return [pad + items.map { $0.inlineText }.joined(separator: "、")]
                }
                return items.flatMap { $0.lines(indent: indent) }
            case .object(let dict):
                return dict.keys.sorted().flatMap { key -> [String] in
                    let value = dict[key]!
                    switch value {
                    case .object, .array:
                        return [pad + key + "："] + value.lines(indent: indent + 1)
                    default:
                        return [pad + key + "：" + value.inlineText]
                    }
                }
            }
        }

        private var inlineText: String {
            switch self {
            case .string(let v): return v
            case .number(let v): return v == v.rounded() ? String(Int(v)) : String(v)
            case .bool(let v): return v ? "是" : "否"
            case .null: return "—"
            case .array(let items): return items.map(\.inlineText).joined(separator: "、")
            case .object: return displayText
            }
        }
    }

    enum APIError: LocalizedError, Equatable {
        case offline
        case timeout
        case unauthorized
        case server(status: Int, message: String?)
        case decoding
        case unknown

        var errorDescription: String? {
            switch self {
            case .offline: return "网络不通，检查一下连接再卜。"
            case .timeout: return "等太久了，再试一次。"
            case .unauthorized: return "先登录，登录后才能卜。"
            case .server(let status, let message):
                return message ?? "服务器开小差了（\(status)），稍后再试。"
            case .decoding: return "结果没读懂，再试一次。"
            case .unknown: return "出了点问题，再试一次。"
            }
        }

        var isRetryable: Bool {
            switch self {
            case .timeout: return true
            case .server(let status, _): return status >= 500
            default: return false
            }
        }
    }

    private struct ErrorBody: Decodable {
        struct Inner: Decodable { let code: String; let message: String }
        let error: Inner
    }

    // MARK: 通用请求

    private func request<T: Decodable>(_ path: String,
                                       method: String = "GET",
                                       body: [String: Any]? = nil,
                                       auth: Bool = false) async throws -> T {
        var req = URLRequest(url: URL(string: baseURL.absoluteString + "/" + path) ?? baseURL)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth, let token = Keychain.token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let attempts = method == "GET" ? 3 : 1
        var lastError: APIError = .unknown
        for attempt in 0..<attempts {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: UInt64(attempt) * 500_000_000)
            }
            do {
                let (data, response) = try await session.data(for: req)
                guard let http = response as? HTTPURLResponse else { throw APIError.unknown }
                guard (200..<300).contains(http.statusCode) else {
                    let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error.message
                    if http.statusCode == 401 { throw APIError.unauthorized }
                    throw APIError.server(status: http.statusCode, message: message)
                }
                do {
                    return try JSONDecoder().decode(T.self, from: data)
                } catch {
                    throw APIError.decoding
                }
            } catch let error as APIError {
                lastError = error
                if !error.isRetryable { throw error }
            } catch let error as URLError {
                lastError = error.code == .timedOut ? .timeout : .offline
                if lastError == .offline { throw lastError }
            } catch {
                throw APIError.unknown
            }
        }
        throw lastError
    }

    // MARK: 接口

    func daily() async throws -> DailyVerse {
        let r: DailyResponse = try await request("daily")
        return r.daily
    }

    func likeDaily(id: String) async throws {
        let _: OkResponse = try await request("daily/like", method: "POST",
                                              body: ["dailyId": id], auth: true)
    }

    func checkIn() async throws -> Int {
        let r: CheckinResponse = try await request("checkin", method: "POST",
                                                   body: [:], auth: true)
        return r.days
    }

    func tapLuck() async throws -> Int {
        let r: LuckResponse = try await request("luck/tap", method: "POST",
                                                body: [:], auth: true)
        return r.value
    }

    /// 占卜：后端排盘 + AI 解读。input 含 question 与生日等字段。
    func divination(school: String, input: [String: Any]) async throws -> DivinationResponse {
        try await request("divination/\(school)", method: "POST", body: input, auth: true)
    }

    func sendEmailCode(email: String) async throws {
        let _: OkResponse = try await request("auth/email/send-code", method: "POST",
                                              body: ["email": email])
    }

    func verifyEmail(email: String, code: String) async throws {
        let r: AuthResponse = try await request(
            "auth/email/verify", method: "POST",
            body: ["email": email, "code": code, "device": "ios"])
        Keychain.token = r.token
    }

    /// Apple 登录：identityToken 交后端验签（后端验签待补，前端流程先通）。
    func loginWithApple(identityToken: String) async throws {
        let r: AuthResponse = try await request(
            "auth/apple", method: "POST",
            body: ["identityToken": identityToken, "device": "ios"])
        Keychain.token = r.token
    }


    // MARK: 真数据模型（build 5）

    struct RemoteBook: Decodable, Identifiable, Hashable {
        let id: String; let title: String; let category: String
        let author: String?; let intro: String?; let coverColor: String?
        enum CodingKeys: String, CodingKey { case id, title, category, author, intro
            case coverColor = "cover_color" }
        var layer: String { category == "divination" ? "卜书" : category == "calm" ? "静心" : "哲学" }
    }
    struct BooksResponse: Decodable { let books: [RemoteBook] }

    struct ChapterMeta: Decodable, Identifiable, Hashable {
        let id: String; let title: String; let sort: Int
    }
    struct ChaptersResponse: Decodable { let chapters: [ChapterMeta] }

    struct ChapterDetail: Decodable {
        let id: String; let bookId: String; let title: String
        let original: String; let plain: String?; let sort: Int
        enum CodingKeys: String, CodingKey { case id, title, original, plain, sort
            case bookId = "book_id" }
    }
    struct ChapterResponse: Decodable { let chapter: ChapterDetail }

    struct MediaItem: Decodable, Identifiable, Hashable {
        let id: String; let name: String; let category: String; let categoryZh: String
        let kind: String; let url: String; let license: String?; let attribution: String?
        enum CodingKeys: String, CodingKey { case id, name, category, kind, url, license, attribution
            case categoryZh = "category_zh" }
    }
    struct MediaResponse: Decodable { let media: [MediaItem] }

    struct PlanDay: Decodable, Hashable { let day: Int; let title: String; let body: String }
    struct RemotePlan: Decodable, Identifiable, Hashable {
        let id: String; let title: String; let subtitle: String?
        let category: String; let days: Int; let contentJson: String?
        enum CodingKeys: String, CodingKey { case id, title, subtitle, category, days
            case contentJson = "content_json" }
        var lessons: [PlanDay] {
            guard let contentJson, let data = contentJson.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([PlanDay].self, from: data)
            else { return [] }
            return decoded
        }
    }
    struct PlansResponse: Decodable { let plans: [RemotePlan] }

    struct BattleVote: Decodable, Hashable { let choice: String; let n: Int }
    struct Battle: Decodable, Identifiable, Hashable {
        let id: String; let question: String; let optionsJson: String
        let revealAt: Int; let answer: String?; let votes: [BattleVote]
        enum CodingKeys: String, CodingKey { case id, question, answer, votes
            case optionsJson = "options_json"; case revealAt = "reveal_at" }
        var options: [String] {
            (try? JSONDecoder().decode([String].self, from: Data(optionsJson.utf8))) ?? []
        }
        func voteCount(_ option: String) -> Int { votes.first { $0.choice == option }?.n ?? 0 }
    }
    struct BattlesResponse: Decodable { let battles: [Battle] }

    struct Favorite: Decodable, Identifiable, Hashable {
        let id: String; let kind: String; let refId: String
        enum CodingKeys: String, CodingKey { case id, kind; case refId = "ref_id" }
    }
    struct FavoritesResponse: Decodable { let favorites: [Favorite] }

    struct MeStats: Decodable { let favorites: Int; let checkins: Int; let readings: Int; let luck: Int }
    struct MeUser: Decodable { let id: String; let nickname: String? }
    struct MeResponse: Decodable { let user: MeUser; let stats: MeStats; let checkinDates: [String] }

    struct ReadingRecord: Decodable, Identifiable, Hashable {
        let id: String; let school: String; let interpretation: String?; let createdAt: Int
        enum CodingKeys: String, CodingKey { case id, school, interpretation
            case createdAt = "created_at" }
    }
    struct ReadingsResponse: Decodable { let readings: [ReadingRecord] }

    func books() async throws -> [RemoteBook] {
        let r: BooksResponse = try await request("books"); return r.books
    }
    func chapters(bookId: String) async throws -> [ChapterMeta] {
        let r: ChaptersResponse = try await request("books/\(bookId)/chapters"); return r.chapters
    }
    func chapter(bookId: String, chapterId: String) async throws -> ChapterDetail {
        let r: ChapterResponse = try await request("books/\(bookId)/chapters/\(chapterId)")
        return r.chapter
    }
    func media(category: String? = nil, kind: String? = nil) async throws -> [MediaItem] {
        var path = "media"; var q: [String] = []
        if let category { q.append("category=\(category)") }
        if let kind { q.append("kind=\(kind)") }
        if !q.isEmpty { path += "?" + q.joined(separator: "&") }
        let r: MediaResponse = try await request(path); return r.media
    }
    func plans() async throws -> [RemotePlan] {
        let r: PlansResponse = try await request("plans"); return r.plans
    }
    func battles() async throws -> [Battle] {
        let r: BattlesResponse = try await request("battles"); return r.battles
    }
    func voteBattle(id: String, choice: String) async throws {
        let _: OkResponse = try await request("battles/\(id)/vote", method: "POST",
                                              body: ["choice": choice], auth: true)
    }
    func favorites() async throws -> [Favorite] {
        let r: FavoritesResponse = try await request("favorites", auth: true); return r.favorites
    }
    func addFavorite(kind: String, refId: String) async throws {
        let _: OkResponse = try await request("favorites", method: "POST",
                                              body: ["kind": kind, "refId": refId], auth: true)
    }
    func removeFavorite(kind: String, refId: String) async throws {
        let _: OkResponse = try await request("favorites", method: "DELETE",
                                              body: ["kind": kind, "refId": refId], auth: true)
    }
    func me() async throws -> MeResponse { try await request("me", auth: true) }
    func readings() async throws -> [ReadingRecord] {
        let r: ReadingsResponse = try await request("readings", auth: true); return r.readings
    }

    // MARK: 阅读页：高亮 / 笔记 / 书签（build 6）
    //
    // 契约：POST/GET/DELETE /highlights {bookId,chapterId,quote,color}、
    //       POST/GET/DELETE /notes {bookId,chapterId,body}、
    //       POST/GET/DELETE /bookmarks {bookId,chapterId}，均需登录。
    // 后端与前端并行开发，解码做容错：字段 camelCase / snake_case 都认，
    // id 数字或字符串都认，POST 返回新建对象或 {ok:true} 都认。
    // DELETE 与 /favorites 同风格：同路径 + body 标识要删的那条（带 id 时一并带上）。

    /// 容错字符串：String 原样、Int 转字符串、缺失给空串。
    private static func flexibleString<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>, _ keys: [K]
    ) -> String {
        for key in keys {
            if let value = try? container.decodeIfPresent(String.self, forKey: key),
               let value, !value.isEmpty {
                return value
            }
            if let value = try? container.decodeIfPresent(Int.self, forKey: key),
               let value {
                return String(value)
            }
        }
        return ""
    }

    struct Highlight: Decodable, Identifiable, Hashable {
        let id: String
        let bookId: String
        let chapterId: String
        let quote: String
        let color: String

        enum CodingKeys: String, CodingKey {
            case id, quote, color
            case bookId, chapterId
            case bookIdSnake = "book_id"
            case chapterIdSnake = "chapter_id"
        }

        init(id: String, bookId: String, chapterId: String, quote: String, color: String) {
            self.id = id
            self.bookId = bookId
            self.chapterId = chapterId
            self.quote = quote
            self.color = color
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            bookId = APIClient.flexibleString(c, [.bookId, .bookIdSnake])
            chapterId = APIClient.flexibleString(c, [.chapterId, .chapterIdSnake])
            quote = (try? c.decodeIfPresent(String.self, forKey: .quote)) ?? nil ?? ""
            let decodedColor = (try? c.decodeIfPresent(String.self, forKey: .color)) ?? nil
            color = (decodedColor?.isEmpty == false) ? decodedColor! : "yellow"
        }
    }
    struct HighlightsResponse: Decodable { let highlights: [Highlight] }
    /// POST /highlights 返回：{highlight:{…}} / 裸对象 / {ok:true} 三种都接。
    struct HighlightResponse: Decodable {
        let highlight: Highlight?
        enum CodingKeys: String, CodingKey { case highlight }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let nested = try? c.decodeIfPresent(Highlight.self, forKey: .highlight),
               let nested, !nested.quote.isEmpty {
                highlight = nested
            } else if let flat = try? Highlight(from: decoder), !flat.quote.isEmpty {
                highlight = flat
            } else {
                highlight = nil
            }
        }
    }

    struct ReadingNote: Decodable, Identifiable, Hashable {
        let id: String
        let bookId: String
        let chapterId: String
        let body: String

        enum CodingKeys: String, CodingKey {
            case id, body
            case bookId, chapterId
            case bookIdSnake = "book_id"
            case chapterIdSnake = "chapter_id"
        }

        init(id: String, bookId: String, chapterId: String, body: String) {
            self.id = id
            self.bookId = bookId
            self.chapterId = chapterId
            self.body = body
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            bookId = APIClient.flexibleString(c, [.bookId, .bookIdSnake])
            chapterId = APIClient.flexibleString(c, [.chapterId, .chapterIdSnake])
            body = (try? c.decodeIfPresent(String.self, forKey: .body)) ?? nil ?? ""
        }
    }
    struct NotesResponse: Decodable { let notes: [ReadingNote] }
    struct NoteResponse: Decodable {
        let note: ReadingNote?
        enum CodingKeys: String, CodingKey { case note }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let nested = try? c.decodeIfPresent(ReadingNote.self, forKey: .note),
               let nested, !nested.body.isEmpty {
                note = nested
            } else if let flat = try? ReadingNote(from: decoder), !flat.body.isEmpty {
                note = flat
            } else {
                note = nil
            }
        }
    }

    struct Bookmark: Decodable, Identifiable, Hashable {
        let id: String
        let bookId: String
        let chapterId: String

        enum CodingKeys: String, CodingKey {
            case id
            case bookId, chapterId
            case bookIdSnake = "book_id"
            case chapterIdSnake = "chapter_id"
        }

        init(id: String, bookId: String, chapterId: String) {
            self.id = id
            self.bookId = bookId
            self.chapterId = chapterId
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            bookId = APIClient.flexibleString(c, [.bookId, .bookIdSnake])
            chapterId = APIClient.flexibleString(c, [.chapterId, .chapterIdSnake])
        }
    }
    struct BookmarksResponse: Decodable { let bookmarks: [Bookmark] }
    struct BookmarkResponse: Decodable {
        let bookmark: Bookmark?
        enum CodingKeys: String, CodingKey { case bookmark }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let nested = try? c.decodeIfPresent(Bookmark.self, forKey: .bookmark),
               let nested, !nested.chapterId.isEmpty {
                bookmark = nested
            } else if let flat = try? Bookmark(from: decoder), !flat.chapterId.isEmpty {
                bookmark = flat
            } else {
                bookmark = nil
            }
        }
    }

    /// query 值转义（id 一般是简单字符串，仍做防御）。
    private func queryValue(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// 本章高亮。带 bookId/chapterId 查询参数；后端若忽略参数返回全部，
    /// 调用方再按 bookId/chapterId 过滤一遍，两边都稳。
    func highlights(bookId: String, chapterId: String) async throws -> [Highlight] {
        let path = "highlights?bookId=\(queryValue(bookId))&chapterId=\(queryValue(chapterId))"
        let r: HighlightsResponse = try await request(path, auth: true)
        return r.highlights
    }

    /// 新建高亮。后端只回 {ok:true} 时返回 nil，调用方用本地对象先行展示。
    func addHighlight(bookId: String, chapterId: String,
                      quote: String, color: String) async throws -> Highlight? {
        let r: HighlightResponse = try await request(
            "highlights", method: "POST",
            body: ["bookId": bookId, "chapterId": chapterId,
                   "quote": quote, "color": color],
            auth: true)
        return r.highlight
    }

    func deleteHighlight(_ highlight: Highlight) async throws {
        var body: [String: Any] = ["bookId": highlight.bookId,
                                   "chapterId": highlight.chapterId,
                                   "quote": highlight.quote]
        if !highlight.id.isEmpty { body["id"] = highlight.id }
        let _: OkResponse = try await request("highlights", method: "DELETE",
                                              body: body, auth: true)
    }

    func notes(bookId: String, chapterId: String) async throws -> [ReadingNote] {
        let path = "notes?bookId=\(queryValue(bookId))&chapterId=\(queryValue(chapterId))"
        let r: NotesResponse = try await request(path, auth: true)
        return r.notes
    }

    func addNote(bookId: String, chapterId: String, body: String) async throws -> ReadingNote? {
        let r: NoteResponse = try await request(
            "notes", method: "POST",
            body: ["bookId": bookId, "chapterId": chapterId, "body": body],
            auth: true)
        return r.note
    }

    func deleteNote(_ note: ReadingNote) async throws {
        var body: [String: Any] = ["bookId": note.bookId,
                                   "chapterId": note.chapterId,
                                   "body": note.body]
        if !note.id.isEmpty { body["id"] = note.id }
        let _: OkResponse = try await request("notes", method: "DELETE",
                                              body: body, auth: true)
    }

    /// 本书全部书签（目录里标书签要用整本书的，不只本章）。
    func bookmarks(bookId: String) async throws -> [Bookmark] {
        let r: BookmarksResponse = try await request(
            "bookmarks?bookId=\(queryValue(bookId))", auth: true)
        return r.bookmarks
    }

    func addBookmark(bookId: String, chapterId: String) async throws -> Bookmark? {
        let r: BookmarkResponse = try await request(
            "bookmarks", method: "POST",
            body: ["bookId": bookId, "chapterId": chapterId], auth: true)
        return r.bookmark
    }

    func deleteBookmark(bookId: String, chapterId: String, id: String = "") async throws {
        var body: [String: Any] = ["bookId": bookId, "chapterId": chapterId]
        if !id.isEmpty { body["id"] = id }
        let _: OkResponse = try await request("bookmarks", method: "DELETE",
                                              body: body, auth: true)
    }

    /// 上报 APNs deviceToken（登录后调用，见 NotificationManager）。
    func registerPush(token: String) async throws {
        let _: OkResponse = try await request("push/register", method: "POST",
                                              body: ["token": token, "platform": "ios"],
                                              auth: true)
    }


    // MARK: 解梦 / 择日（build 6）

    struct DreamResponse: Decodable { let interpretation: String }
    func dream(_ text: String) async throws -> String {
        let r: DreamResponse = try await request("dream", method: "POST",
                                                 body: ["dream": text], auth: true)
        return r.interpretation
    }

    struct DatePickDay: Decodable {
        let date: String
        let lunar: String?
        let jianchu: String?
        let score: Int?
        let reason: String?
        let ganzhi: String?
    }
    struct DatePickResponse: Decodable { let days: [DatePickDay] }
    func datePick(purpose: String) async throws -> [DatePickDay] {
        let q = purpose.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? purpose
        let r: DatePickResponse = try await request("datepick?purpose=\(q)")
        return r.days
    }

    func logout() { Keychain.token = nil }
    var isLoggedIn: Bool { Keychain.token != nil }
}

/// Session token 存 Keychain（不进 UserDefaults）。
enum Keychain {
    private static let service = "com.lang.bubu.session"
    private static let account = "session-token"

    static var token: String? {
        get {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
            ]
            var item: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
                  let data = item as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
            ]
            SecItemDelete(query as CFDictionary)
            guard let newValue, let data = newValue.data(using: .utf8) else { return }
            var attrs = query
            attrs[kSecValueData as String] = data
            attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(attrs as CFDictionary, nil)
        }
    }
}
