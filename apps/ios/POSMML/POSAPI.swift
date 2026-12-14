import Foundation

// Only relative POS endpoints can cross the bridge. No cookies, disk cache or redirects.
final class POSAPI: NSObject, URLSessionTaskDelegate {
    #if DEBUG
    static let origin = "https://posmml-dev-development.up.railway.app"
    #else
    static let origin = "https://posmml-production.up.railway.app"
    #endif

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 60
        return URLSession(configuration: config)
    }()

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    static func request(_ message: Any) throws -> URLRequest {
        guard let input = message as? [String: Any],
              let path = input["path"] as? String, path.hasPrefix("/api/"),
              let url = URL(string: origin + path), url.fragment == nil,
              let decoded = url.path.removingPercentEncoding,
              !decoded.contains("\\"), !decoded.split(separator: "/").contains(".."),
              let method = input["method"] as? String, ["GET", "POST", "DELETE"].contains(method),
              let headers = input["headers"] as? [String: String] else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        let allowed = ["authorization", "content-type", "x-file-name", "x-request-id", "x-pos-client-id"]
        for (key, value) in headers where allowed.contains(key.lowercased()) {
            guard !value.contains("\r"), !value.contains("\n") else { throw URLError(.badURL) }
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let text = input["text"] as? String {
            request.httpBody = Data(text.utf8)
        } else if let base64 = input["base64"] as? String {
            guard let data = Data(base64Encoded: base64) else { throw URLError(.cannotDecodeRawData) }
            request.httpBody = data
        }
        return request
    }

    func send(_ message: Any) async throws -> [String: Any] {
        let request = try Self.request(message)
        let (data, response) = try await session.data(for: request, delegate: self)
        guard let http = response as? HTTPURLResponse, !(300..<400).contains(http.statusCode),
              let body = String(data: data, encoding: .utf8) else { throw URLError(.badServerResponse) }
        var headers = ["Content-Type": http.mimeType ?? "application/json"]
        headers["X-Request-ID"] = http.value(forHTTPHeaderField: "X-Request-ID")
        return ["status": http.statusCode, "body": body, "headers": headers]
    }
}
