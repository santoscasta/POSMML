import WebKit

final class LocalWeb: NSObject, WKURLSchemeHandler {
    static let home = URL(string: "posmml://app/")!
    static func trusted(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == home.scheme && url.host == home.host && url.port == nil
            && url.user == nil && url.password == nil
    }

    // Resolve named bundle resources directly. The simulator may canonicalize
    // the containing app directory differently from the URL returned by Bundle.
    static func resource(for url: URL) -> URL? {
        guard trusted(url) else { return nil }
        switch url.path {
        case "", "/", "/index.html":
            return Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web")
        case "/logo-myminileo.jpg":
            return Bundle.main.url(forResource: "logo-myminileo", withExtension: "jpg", subdirectory: "Web")
        default:
            guard url.path.range(of: #"^/assets/[a-zA-Z0-9_-]+\.(css|js|woff2)$"#,
                                 options: .regularExpression) != nil else { return nil }
            return Bundle.main.url(forResource: url.lastPathComponent, withExtension: nil, subdirectory: "Web/assets")
        }
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        let types = ["html": "text/html", "css": "text/css", "js": "text/javascript",
                     "woff2": "font/woff2", "jpg": "image/jpeg"]
        guard let url = task.request.url, let file = Self.resource(for: url),
              let mime = types[file.pathExtension], let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count,
                                    textEncodingName: mime.hasPrefix("text/") ? "utf-8" : nil))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
