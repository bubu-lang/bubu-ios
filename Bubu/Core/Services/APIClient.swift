import Foundation

/// 后端 API 客户端：排盘计算、AI 解读、账号同步走自有后端（计划部署在 Cloudflare）。
/// 网络层规范：async/await、15 秒超时、失败重试 2 次（指数退避）、错误统一映射为 APIError。
struct APIClient {
    var baseURL = URL(string: "https://api.example.com")!
    var session: URLSession = .shared

    struct ReadingRequest: Encodable {
        let kind: String
        let payload: [String: String]
    }

    struct ReadingResponse: Decodable {
        let chart: String
        let title: String
        let summary: String
        let points: [String]
        let advice: String
    }

    enum APIError: LocalizedError, Equatable {
        case offline
        case timeout
        case server(status: Int)
        case decoding
        case unknown

        var errorDescription: String? {
            switch self {
            case .offline: return "网络不通，检查一下连接再卜。"
            case .timeout: return "等太久了，再试一次。"
            case .server(let status): return "服务器开小差了（\(status)），稍后再试。"
            case .decoding: return "结果没读懂，再试一次。"
            case .unknown: return "出了点问题，再试一次。"
            }
        }

        var isRetryable: Bool {
            switch self {
            case .timeout, .server: return true
            default: return false
            }
        }
    }

    func reading(kind: String, payload: [String: String]) async throws -> ReadingResponse {
        var request = URLRequest(url: baseURL.appendingPathComponent("reading"))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(ReadingRequest(kind: kind, payload: payload))

        var lastError: APIError = .unknown
        for attempt in 0..<3 {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: UInt64(attempt) * 500_000_000)
            }
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw APIError.unknown }
                guard http.statusCode == 200 else { throw APIError.server(status: http.statusCode) }
                do {
                    return try JSONDecoder().decode(ReadingResponse.self, from: data)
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
}
