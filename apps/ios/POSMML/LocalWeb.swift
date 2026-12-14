import WebKit

final class LocalWeb: NSObject, WKURLSchemeHandler {
    static let home = URL(string: "posmml://app/")!
    static func trusted(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == home.scheme && url.host == home.host && url.port == nil
            && url.user == nil && url.password == nil
    }

    // Serve only the packaged entry point, logo and Vite assets.
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, Self.trusted(url),
              let root = Bundle.main.url(forResource: "Web", withExtension: nil) else {
            task.didFailWithError(URLError(.unsupportedURL))
            return
        }
        let path = url.path == "/" ? "/index.html" : url.path
        let file = root.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
        let types = ["html": "text/html", "css": "text/css", "js": "text/javascript",
                     "woff2": "font/woff2", "jpg": "image/jpeg"]
        guard path == "/index.html" || path == "/logo-myminileo.jpg" || path.hasPrefix("/assets/"),
              file.path.hasPrefix(root.path + "/"), let mime = types[file.pathExtension],
              let data = try? Data(contentsOf: file) else {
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
