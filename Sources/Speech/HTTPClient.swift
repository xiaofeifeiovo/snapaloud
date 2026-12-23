import Foundation

struct ServiceError: LocalizedError, Equatable {
    var message: String
    var isRetryable = false

    var errorDescription: String? { message }
}

/// 闲置过的 HTTP/3 连接偶尔会卡死：请求发不出去，也不报错，只能等到超时。
/// 所以闲置一会儿之后换新会话，重新建立连接；连续的请求照常复用。
final class SessionPool: @unchecked Sendable {
    final class Lease {
        let session: URLSession
        fileprivate var active = 0
        fileprivate var lastUsed = Date.distantPast

        fileprivate init() {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.waitsForConnectivity = false
            session = URLSession(configuration: configuration)
        }
    }

    private let idleLimit: TimeInterval
    private let lock = NSLock()
    private var current: Lease?

    init(idleLimit: TimeInterval) { self.idleLimit = idleLimit }

    /// 每次调用都要对应一次 `finish`。
    func begin(now: Date = Date()) -> Lease {
        lock.withLock {
            let lease: Lease
            if let current, now.timeIntervalSince(current.lastUsed) <= idleLimit {
                lease = current
            } else {
                retire()
                lease = Lease()
                current = lease
            }
            lease.active += 1
            lease.lastUsed = now
            return lease
        }
    }

    /// 从请求结束开始算闲置时间。失败或取消过的会话不再用于新请求。
    func finish(_ lease: Lease, succeeded: Bool, now: Date = Date()) {
        lock.withLock {
            lease.active -= 1
            if lease !== current {
                if lease.active == 0 { lease.session.invalidateAndCancel() }
            } else if succeeded {
                lease.lastUsed = now
            } else {
                retire()
            }
        }
    }

    /// 在已作废的会话上发请求会崩溃，所以等它的请求都结束再作废。
    private func retire() {
        if let current, current.active == 0 { current.session.invalidateAndCancel() }
        current = nil
    }
}

enum HTTPClient {
    private static let pool = SessionPool(idleLimit: 10)

    static func endpoint(_ baseURL: String, path: String) throws -> URL {
        var base = baseURL.trimmed
        while base.hasSuffix("/") { base.removeLast() }
        if base.hasSuffix(path) { base.removeLast(path.count) }
        guard let url = URL(string: base + path), let host = url.host,
              url.scheme == "https" || (url.scheme == "http" && isLocal(host)) else {
            throw ServiceError(message: "Base URL 无效，需要以 https:// 开头（本机服务可以用 http://）")
        }
        return url
    }

    private static func isLocal(_ host: String) -> Bool {
        host == "localhost" || host == "127.0.0.1" || host == "::1" || host.hasSuffix(".local")
    }

    static func postJSON(_ url: URL, apiKey: String, body: [String: Any], timeout: TimeInterval) throws -> URLRequest {
        let key = apiKey.trimmed
        guard !key.isEmpty else { throw ServiceError(message: "还没有填写 API Key") }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// 网络错误、限流和服务端错误最多重试 2 次。超时不重试，否则要等上好几分钟。
    static func send(_ request: URLRequest, retries: Int = 2) async throws -> (Data, HTTPURLResponse) {
        var attempt = 0
        while true {
            do {
                return try await sendOnce(request)
            } catch let error as ServiceError where error.isRetryable && attempt < retries {
                attempt += 1
                try await Task.sleep(nanoseconds: UInt64(attempt) * 700_000_000)
            }
        }
    }

    private static func sendOnce(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        var succeeded = false
        let lease = pool.begin()
        do {
            defer { pool.finish(lease, succeeded: succeeded) }
            (data, response) = try await lease.session.data(for: request)
            succeeded = true
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            if error.code == .timedOut { throw ServiceError(message: "接口超过 \(Int(request.timeoutInterval)) 秒没有响应") }
            let permanent: Set<URLError.Code> = [.badURL, .unsupportedURL, .appTransportSecurityRequiresSecureConnection]
            throw ServiceError(message: "网络请求失败：\(error.localizedDescription)", isRetryable: !permanent.contains(error.code))
        }
        guard let http = response as? HTTPURLResponse else { throw ServiceError(message: "接口没有返回有效响应") }
        guard (200..<300).contains(http.statusCode) else {
            throw ServiceError(message: describe(status: http.statusCode, body: data),
                               isRetryable: http.statusCode == 429 || http.statusCode >= 500)
        }
        return (data, http)
    }

    static func describe(status: Int, body: Data) -> String {
        let detail = errorDetail(in: body)
        let suffix = detail.isEmpty ? "" : "：\(detail)"
        switch status {
        case 401, 403: return "API Key 无效或没有权限（\(status)）\(suffix)"
        case 402: return "账户余额不足（402）\(suffix)"
        case 404: return "接口地址或模型不存在（404）\(suffix)"
        case 429: return "请求太频繁或额度用完（429）\(suffix)"
        default: return "接口返回 \(status)\(suffix)"
        }
    }

    static func errorDetail(in body: Data) -> String {
        var text = String(decoding: body.prefix(2000), as: UTF8.self)
        if let root = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
            if let error = root["error"] as? [String: Any], let message = error["message"] as? String {
                text = message
            } else if let message = root["message"] as? String ?? root["error"] as? String {
                text = message
            }
        }
        text = text.trimmed
        return text.count > 200 ? String(text.prefix(200)) + "…" : text
    }
}
