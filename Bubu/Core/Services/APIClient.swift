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
        /// 我是否已点赞（带登录态请求 /daily 时后端返回；未登录 nil）。
        let liked: Bool?

        enum CodingKeys: String, CodingKey {
            case id, date, text, source
            case likeCount = "like_count"
            case bookId, chapterId, bookTitle, chapterTitle
            case bookIdSnake = "book_id"
            case chapterIdSnake = "chapter_id"
            case bookTitleSnake = "book_title"
            case chapterTitleSnake = "chapter_title"
            case liked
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
            liked = try c.decodeIfPresent(Bool.self, forKey: .liked)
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
                // 后端盘面是 [{label,value}]，渲染成「命宫：…」而不是 label/value 键名。
                let labeled = items.compactMap { item -> String? in
                    guard case .object(let dict) = item,
                          case .string(let label)? = dict["label"],
                          let value = dict["value"] else { return nil }
                    return pad + label + "：" + value.inlineText
                }
                if labeled.count == items.count, !items.isEmpty {
                    return labeled
                }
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
                    // 204/空 body 的成功响应按 {} 解（FlexibleOkResponse 可接）。
                    let payload = data.isEmpty ? Data("{}".utf8) : data
                    return try JSONDecoder().decode(T.self, from: payload)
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
        // 带登录态拿 liked，心形状态与后端一致；未登录后端照常返回每日一卜。
        let r: DailyResponse = try await request("daily", auth: isLoggedIn)
        return r.daily
    }

    func likeDaily(id: String) async throws {
        let _: OkResponse = try await request("daily/like", method: "POST",
                                              body: ["dailyId": id], auth: true)
    }

    func unlikeDaily(id: String) async throws {
        let _: OkResponse = try await request("daily/like", method: "DELETE",
                                              body: ["dailyId": id], auth: true)
    }

    /// 昵称同步到账号（PATCH /me，见 updateProfile）。
    func updateNickname(_ nickname: String) async throws {
        try await updateProfile(nickname: nickname)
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
        let myChoice: String?
        enum CodingKeys: String, CodingKey { case id, question, answer, votes, myChoice
            case optionsJson = "options_json"; case revealAt = "reveal_at" }
        var options: [String] {
            (try? JSONDecoder().decode([String].self, from: Data(optionsJson.utf8))) ?? []
        }
        func voteCount(_ option: String) -> Int { votes.first { $0.choice == option }?.n ?? 0 }
    }
    struct BattlesResponse: Decodable { let battles: [Battle] }

    /// 收藏一条：kind=chapter 是章节收藏；kind=daily 是每日一卜点赞
    /// （点赞即收藏，build 8），daily 带 text/source 供「我喜欢的」直接展示。
    struct Favorite: Decodable, Identifiable, Hashable {
        let id: String; let kind: String; let refId: String
        let bookId: String?; let bookTitle: String?; let chapterTitle: String?
        let text: String?; let source: String?
        enum CodingKeys: String, CodingKey {
            case id, kind, bookId, bookTitle, chapterTitle, text, source
            case refId = "ref_id"
        }
    }
    struct PlanProgressResponse: Decodable { let progress: [String: [Int]] }
    struct FavoritesResponse: Decodable { let favorites: [Favorite] }

    struct MeStats: Decodable {
        let favorites: Int; let checkins: Int; let readings: Int; let luck: Int
        init(favorites: Int, checkins: Int, readings: Int, luck: Int) {
            self.favorites = favorites
            self.checkins = checkins
            self.readings = readings
            self.luck = luck
        }
        enum CodingKeys: String, CodingKey { case favorites, checkins, readings, luck }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            favorites = try c.decodeIfPresent(Int.self, forKey: .favorites) ?? 0
            checkins = try c.decodeIfPresent(Int.self, forKey: .checkins) ?? 0
            readings = try c.decodeIfPresent(Int.self, forKey: .readings) ?? 0
            luck = try c.decodeIfPresent(Int.self, forKey: .luck) ?? 0
        }
    }

    /// GET /me 的 user（build 8）：avatarUrl 可能是 https 地址或
    /// "preset:<id>" 预设头像；profileSet=false 表示还没设置资料，
    /// 首次登录要弹资料引导。布尔字段容错 Bool / 0-1 两种后端写法。
    struct MeUser: Decodable {
        let id: String
        let nickname: String?
        let avatarUrl: String?
        let inviteCode: String?
        let profileSet: Bool?

        enum CodingKeys: String, CodingKey {
            case id, nickname, avatarUrl, inviteCode, profileSet
            case avatarUrlSnake = "avatar_url"
            case inviteCodeSnake = "invite_code"
            case profileSetSnake = "profile_set"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
            avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
                ?? c.decodeIfPresent(String.self, forKey: .avatarUrlSnake)
            inviteCode = try c.decodeIfPresent(String.self, forKey: .inviteCode)
                ?? c.decodeIfPresent(String.self, forKey: .inviteCodeSnake)
            profileSet = APIClient.flexibleBool(c, [.profileSet, .profileSetSnake])
        }
    }

    /// GET /me 全量（build 8）：user + stats + checkinDates + birthProfile。
    /// 登录后 Store 以此全量覆盖本地，不与旧本地数据合并。
    struct MeResponse: Decodable {
        let user: MeUser
        let stats: MeStats
        let checkinDates: [String]
        let birthProfile: BirthProfileDTO?

        enum CodingKeys: String, CodingKey {
            case user, stats, checkinDates, birthProfile
            case checkinDatesSnake = "checkin_dates"
            case birthProfileSnake = "birth_profile"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            user = try c.decode(MeUser.self, forKey: .user)
            stats = try c.decodeIfPresent(MeStats.self, forKey: .stats)
                ?? MeStats(favorites: 0, checkins: 0, readings: 0, luck: 0)
            checkinDates = try c.decodeIfPresent([String].self, forKey: .checkinDates)
                ?? c.decodeIfPresent([String].self, forKey: .checkinDatesSnake) ?? []
            birthProfile = try c.decodeIfPresent(BirthProfileDTO.self, forKey: .birthProfile)
                ?? c.decodeIfPresent(BirthProfileDTO.self, forKey: .birthProfileSnake)
        }
    }

    struct ReadingRecord: Decodable, Identifiable, Hashable {
        let id: String; let school: String; let interpretation: String?; let createdAt: Int
        enum CodingKeys: String, CodingKey { case id, school, interpretation
            case createdAt = "created_at" }
    }
    struct ReadingsResponse: Decodable { let readings: [ReadingRecord] }

    /// script: "simp" 简体（默认）/ "trad" 繁体原文，后端 OpenCC 转换+缓存。
    func books(script: String = "simp") async throws -> [RemoteBook] {
        let r: BooksResponse = try await request("books?script=\(script)"); return r.books
    }
    func chapters(bookId: String, script: String = "simp") async throws -> [ChapterMeta] {
        let r: ChaptersResponse = try await request(
            "books/\(bookId)/chapters?script=\(script)"); return r.chapters
    }
    func chapter(bookId: String, chapterId: String,
                 script: String = "simp") async throws -> ChapterDetail {
        let r: ChapterResponse = try await request(
            "books/\(bookId)/chapters/\(chapterId)?script=\(script)")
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
        // 带登录态拿 myChoice，重进擂台也知道自己站了哪边。
        let r: BattlesResponse = try await request("battles", auth: isLoggedIn)
        return r.battles
    }
    func voteBattle(id: String, choice: String) async throws {
        let _: OkResponse = try await request("battles/\(id)/vote", method: "POST",
                                              body: ["choice": choice], auth: true)
    }
    func favorites() async throws -> [Favorite] {
        let script = UserDefaults.standard.string(forKey: "reading.script") ?? "simp"
        let r: FavoritesResponse = try await request(
            "favorites?script=\(script)", auth: true)
        return r.favorites
    }
    func planProgress() async throws -> [String: [Int]] {
        let r: PlanProgressResponse = try await request("plans/progress", auth: true)
        return r.progress
    }
    func savePlanProgress(_ progress: [String: [Int]]) async throws {
        let _: OkResponse = try await request(
            "plans/progress", method: "POST",
            body: ["progress": progress], auth: true)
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

    /// 容错布尔：Bool 原样、Int 0/1 转布尔、缺失给 nil。
    private static func flexibleBool<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>, _ keys: [K]
    ) -> Bool? {
        for key in keys {
            if let value = (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? nil {
                return value
            }
            if let value = (try? container.decodeIfPresent(Int.self, forKey: key)) ?? nil {
                return value != 0
            }
        }
        return nil
    }

    /// 容错字符串：String 原样、Int 转字符串、缺失给空串。
    private static func flexibleString<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>, _ keys: [K]
    ) -> String {
        for key in keys {
            if let value = (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil, !value.isEmpty {
                return value
            }
            if let value = (try? container.decodeIfPresent(Int.self, forKey: key)) ?? nil {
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
        /// 整章原文 UTF-16 偏移锚点（同句多处分别高亮）；旧数据 nil。
        let startOffset: Int?
        let endOffset: Int?

        enum CodingKeys: String, CodingKey {
            case id, quote, color
            case bookId, chapterId
            case bookIdSnake = "book_id"
            case chapterIdSnake = "chapter_id"
            case startOffset, endOffset
            case startOffsetSnake = "start_offset"
            case endOffsetSnake = "end_offset"
        }

        init(id: String, bookId: String, chapterId: String, quote: String, color: String,
             startOffset: Int? = nil, endOffset: Int? = nil) {
            self.id = id
            self.bookId = bookId
            self.chapterId = chapterId
            self.quote = quote
            self.color = color
            self.startOffset = startOffset
            self.endOffset = endOffset
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            bookId = APIClient.flexibleString(c, [.bookId, .bookIdSnake])
            chapterId = APIClient.flexibleString(c, [.chapterId, .chapterIdSnake])
            quote = (try? c.decodeIfPresent(String.self, forKey: .quote)) ?? nil ?? ""
            let decodedColor = (try? c.decodeIfPresent(String.self, forKey: .color)) ?? nil
            color = (decodedColor?.isEmpty == false) ? decodedColor! : "yellow"
            startOffset = (try? c.decodeIfPresent(Int.self, forKey: .startOffset)) ?? nil
                ?? ((try? c.decodeIfPresent(Int.self, forKey: .startOffsetSnake)) ?? nil)
            endOffset = (try? c.decodeIfPresent(Int.self, forKey: .endOffset)) ?? nil
                ?? ((try? c.decodeIfPresent(Int.self, forKey: .endOffsetSnake)) ?? nil)
        }
    }
    struct HighlightsResponse: Decodable { let highlights: [Highlight] }
    /// POST /highlights 返回：{highlight:{…}} / 裸对象 / {ok:true} 三种都接。
    struct HighlightResponse: Decodable {
        let highlight: Highlight?
        enum CodingKeys: String, CodingKey { case highlight }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let nested = (try? c.decodeIfPresent(Highlight.self, forKey: .highlight)) ?? nil, !nested.quote.isEmpty {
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
        /// 锚定的选区引文（选中文字写笔记时带上）；章级感想 nil。
        let quote: String?

        enum CodingKeys: String, CodingKey {
            case id, body, quote
            case bookId, chapterId
            case bookIdSnake = "book_id"
            case chapterIdSnake = "chapter_id"
        }

        init(id: String, bookId: String, chapterId: String, body: String,
             quote: String? = nil) {
            self.id = id
            self.bookId = bookId
            self.chapterId = chapterId
            self.body = body
            self.quote = quote
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            bookId = APIClient.flexibleString(c, [.bookId, .bookIdSnake])
            chapterId = APIClient.flexibleString(c, [.chapterId, .chapterIdSnake])
            body = (try? c.decodeIfPresent(String.self, forKey: .body)) ?? nil ?? ""
            quote = (try? c.decodeIfPresent(String.self, forKey: .quote)) ?? nil
        }
    }
    struct NotesResponse: Decodable { let notes: [ReadingNote] }
    struct NoteResponse: Decodable {
        let note: ReadingNote?
        enum CodingKeys: String, CodingKey { case note }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let nested = (try? c.decodeIfPresent(ReadingNote.self, forKey: .note)) ?? nil, !nested.body.isEmpty {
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
            if let nested = (try? c.decodeIfPresent(Bookmark.self, forKey: .bookmark)) ?? nil, !nested.chapterId.isEmpty {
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
                      quote: String, color: String,
                      startOffset: Int? = nil, endOffset: Int? = nil) async throws -> Highlight? {
        var body: [String: Any] = ["bookId": bookId, "chapterId": chapterId,
                                   "quote": quote, "color": color]
        if let startOffset { body["startOffset"] = startOffset }
        if let endOffset { body["endOffset"] = endOffset }
        let r: HighlightResponse = try await request(
            "highlights", method: "POST", body: body, auth: true)
        return r.highlight
    }

    /// 已有高亮改色（PATCH /highlights/:id）。
    func recolorHighlight(id: String, color: String) async throws {
        let _: OkResponse = try await request(
            "highlights/\(id)", method: "PATCH", body: ["color": color], auth: true)
    }

    func deleteHighlight(_ highlight: Highlight) async throws {
        var body: [String: Any] = ["bookId": highlight.bookId,
                                   "chapterId": highlight.chapterId,
                                   "quote": highlight.quote]
        if !highlight.id.isEmpty { body["id"] = highlight.id }
        if let startOffset = highlight.startOffset { body["startOffset"] = startOffset }
        let _: OkResponse = try await request("highlights", method: "DELETE",
                                              body: body, auth: true)
    }

    func notes(bookId: String, chapterId: String) async throws -> [ReadingNote] {
        let path = "notes?bookId=\(queryValue(bookId))&chapterId=\(queryValue(chapterId))"
        let r: NotesResponse = try await request(path, auth: true)
        return r.notes
    }

    func addNote(bookId: String, chapterId: String, body: String,
                 quote: String? = nil) async throws -> ReadingNote? {
        var payload: [String: Any] = ["bookId": bookId, "chapterId": chapterId, "body": body]
        if let quote, !quote.isEmpty { payload["quote"] = quote }
        let r: NoteResponse = try await request(
            "notes", method: "POST", body: payload, auth: true)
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

    // MARK: 账号资料 / 通知 / 好友 / 搜索 / 合盘记录（build 8）
    //
    // 后端契约（与后端并行实现，按此写）：
    // - GET /me -> {user:{id,nickname,avatarUrl,inviteCode,profileSet},
    //               stats, checkinDates, birthProfile}
    // - PATCH /me {nickname, avatarUrl}
    // - POST /me/avatar {imageBase64, contentType} -> {avatarUrl}
    // - GET/PUT /me/birth-profile
    // - GET /notifications {notifications:[{id,kind,title,body,createdAt,refId,read}]}
    // - GET /friends {friends:[{userId,nickname,avatarUrl,status,direction}]}
    // - POST /friends {inviteCode}；POST /friends/:id/accept；DELETE /friends/:id
    // - GET /compat-records；GET /search?q= {books,plans,schools}
    // 解码一律容错（camelCase/snake_case、Bool/0-1、id 数字/字符串），
    // 后端字段细节微调时前端不至于整页解码失败。

    /// 生日档案 DTO（GET/PUT /me/birth-profile，/me 里也带一份）。
    /// hourBranch 本地是「未时」式字符串；后端若用时辰序号（0-11，
    /// 与占卜 input 的 hourBranch 一致）也能解。PUT 时两个都带，
    /// 后端取自己认的那个。
    struct BirthProfileDTO: Codable {
        var useLunar: Bool
        var year: Int
        var month: Int
        var day: Int
        var isLeapMonth: Bool
        var hourBranch: String
        var birthplace: String

        init(profile: BirthProfile) {
            useLunar = profile.useLunar
            year = profile.year
            month = profile.month
            day = profile.day
            isLeapMonth = profile.isLeapMonth
            hourBranch = profile.hourBranch
            birthplace = profile.birthplace
        }

        func toBirthProfile() -> BirthProfile {
            BirthProfile(useLunar: useLunar, year: year, month: month, day: day,
                         isLeapMonth: isLeapMonth, hourBranch: hourBranch,
                         birthplace: birthplace)
        }

        /// 时辰序号 0-11（子时=0）；认不出给未时 7，与占卜提交兜底一致。
        var hourBranchIndex: Int {
            Calc.branches.firstIndex { hourBranch.hasPrefix($0) } ?? 7
        }

        enum CodingKeys: String, CodingKey {
            case useLunar, year, month, day, isLeapMonth, hourBranch, birthplace
            case useLunarSnake = "use_lunar"
            case isLeapMonthSnake = "is_leap_month"
            case hourBranchSnake = "hour_branch"
            case hourBranchIndex
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            useLunar = APIClient.flexibleBool(c, [.useLunar, .useLunarSnake]) ?? true
            year = try c.decodeIfPresent(Int.self, forKey: .year) ?? 1998
            month = try c.decodeIfPresent(Int.self, forKey: .month) ?? 1
            day = try c.decodeIfPresent(Int.self, forKey: .day) ?? 1
            isLeapMonth = APIClient.flexibleBool(c, [.isLeapMonth, .isLeapMonthSnake]) ?? false
            if let text = try c.decodeIfPresent(String.self, forKey: .hourBranch)
                ?? c.decodeIfPresent(String.self, forKey: .hourBranchSnake),
               !text.isEmpty {
                // 后端可能存「未」单字，补成「未时」与本地 BirthInputView 选项一致。
                hourBranch = text.hasSuffix("时") ? text : text + "时"
            } else if let index = try c.decodeIfPresent(Int.self, forKey: .hourBranch)
                ?? c.decodeIfPresent(Int.self, forKey: .hourBranchIndex),
                      Calc.branches.indices.contains(index) {
                hourBranch = Calc.branches[index] + "时"
            } else {
                hourBranch = "未时"
            }
            birthplace = try c.decodeIfPresent(String.self, forKey: .birthplace) ?? ""
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(useLunar, forKey: .useLunar)
            try c.encode(year, forKey: .year)
            try c.encode(month, forKey: .month)
            try c.encode(day, forKey: .day)
            try c.encode(isLeapMonth, forKey: .isLeapMonth)
            try c.encode(hourBranch, forKey: .hourBranch)
            try c.encode(hourBranchIndex, forKey: .hourBranchIndex)
            try c.encode(birthplace, forKey: .birthplace)
        }

        /// PUT 请求体（与 encode 同字段，request() 走 [String: Any]）。
        var requestBody: [String: Any] {
            ["useLunar": useLunar, "year": year, "month": month, "day": day,
             "isLeapMonth": isLeapMonth, "hourBranch": hourBranch,
             "hourBranchIndex": hourBranchIndex, "birthplace": birthplace]
        }
    }

    /// GET /me/birth-profile 返回：{birthProfile:{…}} / {profile:{…}} / 裸对象都接。
    struct BirthProfileResponse: Decodable {
        let birthProfile: BirthProfileDTO?
        enum CodingKeys: String, CodingKey { case birthProfile, profile }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let nested = (try? c.decodeIfPresent(BirthProfileDTO.self, forKey: .birthProfile)) ?? nil {
                birthProfile = nested
            } else if let nested = (try? c.decodeIfPresent(BirthProfileDTO.self, forKey: .profile)) ?? nil {
                birthProfile = nested
            } else {
                birthProfile = try? BirthProfileDTO(from: decoder)
            }
        }
    }

    /// 通知中心一条。createdAt 兼容 epoch 秒/毫秒与 ISO8601 字符串。
    struct NotificationItem: Decodable, Identifiable, Hashable {
        let id: String
        let kind: String
        let title: String
        let body: String
        let createdAt: Date?
        let refId: String?
        let read: Bool

        enum CodingKeys: String, CodingKey {
            case id, kind, title, body, createdAt, refId, read
            case createdAtSnake = "created_at"
            case refIdSnake = "ref_id"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            kind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? nil ?? ""
            title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? nil ?? ""
            body = (try? c.decodeIfPresent(String.self, forKey: .body)) ?? nil ?? ""
            if let epoch = (try? c.decodeIfPresent(Double.self, forKey: .createdAt)) ?? nil
                ?? ((try? c.decodeIfPresent(Double.self, forKey: .createdAtSnake)) ?? nil) {
                createdAt = Date(timeIntervalSince1970:
                    epoch > 10_000_000_000 ? epoch / 1000 : epoch)
            } else if let text = (try? c.decodeIfPresent(String.self, forKey: .createdAt)) ?? nil
                ?? ((try? c.decodeIfPresent(String.self, forKey: .createdAtSnake)) ?? nil) {
                createdAt = ISO8601DateFormatter().date(from: text)
            } else {
                createdAt = nil
            }
            let ref = APIClient.flexibleString(c, [.refId, .refIdSnake])
            refId = ref.isEmpty ? nil : ref
            read = APIClient.flexibleBool(c, [.read]) ?? false
        }
    }
    struct NotificationsResponse: Decodable { let notifications: [NotificationItem] }

    /// 好友一条：status=accepted 已是好友 / pending 待处理；
    /// direction=incoming 对方加我（可接受/拒绝）/ outgoing 我加对方。
    struct Friend: Decodable, Identifiable, Hashable {
        let userId: String
        let nickname: String?
        let avatarUrl: String?
        let status: String
        let direction: String?
        var id: String { userId }
        var isAccepted: Bool { status == "accepted" }
        var isPending: Bool { status == "pending" }
        var isIncoming: Bool { direction == "incoming" }

        enum CodingKeys: String, CodingKey {
            case userId, id, nickname, avatarUrl, status, direction
            case userIdSnake = "user_id"
            case avatarUrlSnake = "avatar_url"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            userId = APIClient.flexibleString(c, [.userId, .userIdSnake, .id])
            nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
            avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
                ?? c.decodeIfPresent(String.self, forKey: .avatarUrlSnake)
            status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil ?? ""
            direction = try c.decodeIfPresent(String.self, forKey: .direction)
        }
    }
    struct FriendsResponse: Decodable { let friends: [Friend] }

    /// 合盘记录一条（GET /compat-records）。
    struct CompatRecord: Decodable, Identifiable, Hashable {
        let id: String
        let partnerName: String?
        let interpretation: String?
        let createdAt: Date?

        enum CodingKeys: String, CodingKey {
            case id, partnerName, interpretation, createdAt
            case partnerNameSnake = "partner_name"
            case name
            case createdAtSnake = "created_at"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            let pn1: String? = (try? c.decodeIfPresent(String.self, forKey: .partnerName)) ?? nil
            let pn2: String? = (try? c.decodeIfPresent(String.self, forKey: .partnerNameSnake)) ?? nil
            let pn3: String? = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? nil
            partnerName = pn1 ?? pn2 ?? pn3
            interpretation = (try? c.decodeIfPresent(String.self, forKey: .interpretation)) ?? nil
            if let epoch = (try? c.decodeIfPresent(Double.self, forKey: .createdAt)) ?? nil
                ?? ((try? c.decodeIfPresent(Double.self, forKey: .createdAtSnake)) ?? nil) {
                createdAt = Date(timeIntervalSince1970:
                    epoch > 10_000_000_000 ? epoch / 1000 : epoch)
            } else if let text = (try? c.decodeIfPresent(String.self, forKey: .createdAt)) ?? nil
                ?? ((try? c.decodeIfPresent(String.self, forKey: .createdAtSnake)) ?? nil) {
                createdAt = ISO8601DateFormatter().date(from: text)
            } else {
                createdAt = nil
            }
        }
    }
    /// {records:[…]} / {compatRecords:[…]} 两种外壳都接。
    struct CompatRecordsResponse: Decodable {
        let records: [CompatRecord]
        enum CodingKeys: String, CodingKey { case records, compatRecords }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            records = (try? c.decodeIfPresent([CompatRecord].self, forKey: .records)) ?? nil
                ?? ((try? c.decodeIfPresent([CompatRecord].self, forKey: .compatRecords)) ?? nil)
                ?? []
        }
    }

    /// 搜索结果（GET /search?q=）：书 / 计划 / 流派。
    /// 用轻量模型接，字段缺失不整页失败；UI 再映射到详情页模型。
    struct SearchBook: Decodable, Identifiable, Hashable {
        let id: String; let title: String
        let author: String?; let intro: String?; let category: String?
        enum CodingKeys: String, CodingKey { case id, title, author, intro, category }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? nil ?? ""
            author = try c.decodeIfPresent(String.self, forKey: .author)
            intro = try c.decodeIfPresent(String.self, forKey: .intro)
            category = try c.decodeIfPresent(String.self, forKey: .category)
        }
        var remoteBook: RemoteBook {
            RemoteBook(id: id, title: title, category: category ?? "",
                       author: author, intro: intro, coverColor: nil)
        }
    }
    struct SearchPlan: Decodable, Identifiable, Hashable {
        let id: String; let title: String
        let subtitle: String?; let category: String?; let days: Int?
        enum CodingKeys: String, CodingKey { case id, title, subtitle, category, days }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? nil ?? ""
            subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
            category = try c.decodeIfPresent(String.self, forKey: .category)
            days = try c.decodeIfPresent(Int.self, forKey: .days)
        }
        var remotePlan: RemotePlan {
            RemotePlan(id: id, title: title, subtitle: subtitle,
                       category: category ?? "", days: days ?? 0, contentJson: nil)
        }
    }
    struct SearchSchool: Decodable, Identifiable, Hashable {
        let id: String; let name: String
        let tagline: String?; let region: String?
        enum CodingKeys: String, CodingKey { case id, name, tagline, region }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = APIClient.flexibleString(c, [.id])
            name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? nil ?? ""
            tagline = try c.decodeIfPresent(String.self, forKey: .tagline)
            region = try c.decodeIfPresent(String.self, forKey: .region)
        }
        /// 优先本地 21 派完整信息（tagline/inputHint），后端新流派用返回字段兜底。
        var school: School {
            SeedData.schools.first { $0.id == id }
                ?? School(id: id, name: name, region: region ?? "",
                          tagline: tagline ?? "", inputHint: "")
        }
    }
    struct SearchResults: Decodable {
        let books: [SearchBook]
        let plans: [SearchPlan]
        let schools: [SearchSchool]
        enum CodingKeys: String, CodingKey { case books, plans, schools }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            books = (try? c.decodeIfPresent([SearchBook].self, forKey: .books)) ?? nil ?? []
            plans = (try? c.decodeIfPresent([SearchPlan].self, forKey: .plans)) ?? nil ?? []
            schools = (try? c.decodeIfPresent([SearchSchool].self, forKey: .schools)) ?? nil ?? []
        }
        var isEmpty: Bool { books.isEmpty && plans.isEmpty && schools.isEmpty }
    }

    /// POST /me/avatar 返回 {avatarUrl}（容错 avatar_url / url）。
    struct AvatarUploadResponse: Decodable {
        let avatarUrl: String?
        enum CodingKeys: String, CodingKey { case avatarUrl, url
            case avatarUrlSnake = "avatar_url" }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
                ?? c.decodeIfPresent(String.self, forKey: .avatarUrlSnake)
                ?? c.decodeIfPresent(String.self, forKey: .url)
        }
    }

    /// 只关心成功与否的响应：{ok:true} / 裸对象都接，HTTP 2xx 即成功。
    struct FlexibleOkResponse: Decodable {
        let ok: Bool?
        enum CodingKeys: String, CodingKey { case ok }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            ok = APIClient.flexibleBool(c, [.ok])
        }
    }

    /// PATCH /me：只带要改的字段（nickname / avatarUrl，avatarUrl 可为
    /// https 地址或 "preset:<id>" 预设头像标识）。
    func updateProfile(nickname: String? = nil, avatarUrl: String? = nil) async throws {
        var body: [String: Any] = [:]
        if let nickname { body["nickname"] = nickname }
        if let avatarUrl { body["avatarUrl"] = avatarUrl }
        guard !body.isEmpty else { return }
        let _: FlexibleOkResponse = try await request(
            "me", method: "PATCH", body: body, auth: true)
    }

    /// 上传头像图片（base64），返回后端存好的 avatarUrl。
    func uploadAvatar(imageData: Data, contentType: String) async throws -> String {
        let r: AvatarUploadResponse = try await request(
            "me/avatar", method: "POST",
            body: ["imageBase64": imageData.base64EncodedString(),
                   "contentType": contentType],
            auth: true)
        guard let url = r.avatarUrl, !url.isEmpty else { throw APIError.decoding }
        return url
    }

    func birthProfile() async throws -> BirthProfileDTO? {
        let r: BirthProfileResponse = try await request("me/birth-profile", auth: true)
        return r.birthProfile
    }

    func saveBirthProfile(_ dto: BirthProfileDTO) async throws {
        let _: FlexibleOkResponse = try await request(
            "me/birth-profile", method: "PUT", body: dto.requestBody, auth: true)
    }

    func notifications() async throws -> [NotificationItem] {
        let r: NotificationsResponse = try await request("notifications", auth: true)
        return r.notifications
    }

    func friends() async throws -> [Friend] {
        let r: FriendsResponse = try await request("friends", auth: true)
        return r.friends
    }

    /// 输入邀请码加好友（对方接受前是 pending / outgoing）。
    func addFriend(inviteCode: String) async throws {
        let _: FlexibleOkResponse = try await request(
            "friends", method: "POST", body: ["inviteCode": inviteCode], auth: true)
    }

    func acceptFriend(id: String) async throws {
        let _: FlexibleOkResponse = try await request(
            "friends/\(pathValue(id))/accept", method: "POST", body: [:], auth: true)
    }

    /// 删除好友 / 拒绝待处理请求，同一个接口。
    func removeFriend(id: String) async throws {
        let _: FlexibleOkResponse = try await request(
            "friends/\(pathValue(id))", method: "DELETE", auth: true)
    }

    func compatRecords() async throws -> [CompatRecord] {
        let r: CompatRecordsResponse = try await request("compat-records", auth: true)
        return r.records
    }

    func search(_ query: String) async throws -> SearchResults {
        try await request("search?q=\(queryValue(query))", auth: isLoggedIn)
    }

    /// path 段转义（好友 id 等）。
    private func pathValue(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    // MARK: 注销 / 拉黑举报 / 意见反馈（build 9）
    //
    // 后端契约（与后端并行实现，按此写）：
    // - DELETE /me 注销账号（删全部数据）
    // - POST /users/:id/block、DELETE /users/:id/block、GET /blocks
    // - POST /users/:id/report {reason}
    // - POST /feedback {content, contact?, appVersion}（未登录可反馈）
    // - 隐私政策 / 用户协议是网页：/privacy、/terms（Safari 打开，不走这里）

    /// 已拉黑一条（GET /blocks）。外壳与字段名容错：
    /// {blocks:[…]} / {blocked:[…]} / {users:[…]}，userId / id 都认。
    struct BlockedUser: Decodable, Identifiable, Hashable {
        let userId: String
        let nickname: String?
        let avatarUrl: String?
        var id: String { userId }

        enum CodingKeys: String, CodingKey {
            case userId, id, nickname, avatarUrl
            case userIdSnake = "user_id"
            case avatarUrlSnake = "avatar_url"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            userId = APIClient.flexibleString(c, [.userId, .userIdSnake, .id])
            nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
            avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
                ?? c.decodeIfPresent(String.self, forKey: .avatarUrlSnake)
        }
    }
    struct BlocksResponse: Decodable {
        let blocks: [BlockedUser]
        enum CodingKeys: String, CodingKey { case blocks, blocked, users }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            blocks = (try? c.decodeIfPresent([BlockedUser].self, forKey: .blocks)) ?? nil
                ?? ((try? c.decodeIfPresent([BlockedUser].self, forKey: .blocked)) ?? nil)
                ?? ((try? c.decodeIfPresent([BlockedUser].self, forKey: .users)) ?? nil)
                ?? []
        }
    }

    /// 注销账号（DELETE /me）：后端删全部数据。成功后调用方复用
    /// Store.logout() 做本地全清回未登录。
    func deleteAccount() async throws {
        let _: FlexibleOkResponse = try await request(
            "me", method: "DELETE", auth: true)
    }

    func blockUser(id: String) async throws {
        let _: FlexibleOkResponse = try await request(
            "users/\(pathValue(id))/block", method: "POST", body: [:], auth: true)
    }

    func unblockUser(id: String) async throws {
        let _: FlexibleOkResponse = try await request(
            "users/\(pathValue(id))/block", method: "DELETE", auth: true)
    }

    func reportUser(id: String, reason: String) async throws {
        let _: FlexibleOkResponse = try await request(
            "users/\(pathValue(id))/report", method: "POST",
            body: ["reason": reason], auth: true)
    }

    func blocks() async throws -> [BlockedUser] {
        let r: BlocksResponse = try await request("blocks", auth: true)
        return r.blocks
    }

    /// 意见反馈：未登录也能交；登录态带上 token 方便后端关联账号。
    func submitFeedback(content: String, contact: String?) async throws {
        var body: [String: Any] = ["content": content,
                                   "appVersion": Self.appVersion]
        if let contact, !contact.isEmpty { body["contact"] = contact }
        let _: FlexibleOkResponse = try await request(
            "feedback", method: "POST", body: body, auth: isLoggedIn)
    }

    /// "1.0.0 (9)" 式版本号，读 Bundle，不写死。
    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "9"
        return "\(short) (\(build))"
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
