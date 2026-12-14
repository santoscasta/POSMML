import XCTest
import WebKit
@testable import POSMML

final class POSMMLTests: XCTestCase {
    func testNativeRequest() throws {
        let request = try POSAPI.request(["path": "/api/checkout", "method": "POST",
            "headers": ["authorization": "Bearer test", "cookie": "private", "x-request-id": "123"],
            "text": "{\"operationId\":123}"])
        XCTAssertEqual(request.url?.absoluteString, "https://posmml-dev-development.up.railway.app/api/checkout")
        XCTAssertEqual(request.value(forHTTPHeaderField: "authorization"), "Bearer test")
        XCTAssertNil(request.value(forHTTPHeaderField: "cookie"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Request-ID"), "123")
        XCTAssertEqual(request.httpBody, Data("{\"operationId\":123}".utf8))
        for path in ["https://example.org/api", "//example.org", "/auth", "/api/../auth", "/api/%2e%2e/auth"] {
            XCTAssertThrowsError(try POSAPI.request(["path": path, "method": "GET", "headers": [String: String]()]))
        }
        XCTAssertFalse(LocalWeb.trusted(URL(string: "posmml://app.example.org/")))
        XCTAssertFalse(LocalWeb.trusted(URL(string: "https://app/")))
    }

    @MainActor
    func testPackagedLogin() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let host = try XCTUnwrap(scene.windows.compactMap { $0.rootViewController as? POSViewController }.first)
        let web = try XCTUnwrap(host.webView)
        for _ in 0..<150 {
            if let ready = try? await web.evaluateJavaScript("document.querySelector('input[type=password]') !== null") as? Bool, ready {
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let status = try await web.evaluateJavaScript("""
            [document.body.innerText.includes('Acceso a POS MML'),
             document.querySelectorAll('input').length === 2,
             !!window.webkit.messageHandlers.posScan, !!window.webkit.messageHandlers.posPrint,
             !!window.webkit.messageHandlers.posAPI, crypto.randomUUID().length === 36,
             document.documentElement.scrollWidth <= window.innerWidth, !!window.localStorage].every(Boolean)
            """)
        XCTAssertEqual(status as? Bool, true)
        // Exercise the real WebKit reply path with a deliberately invalid, offline request.
        let rejected = try await web.callAsyncJavaScript("""
            try { await webkit.messageHandlers.posAPI.postMessage({path:'/auth',method:'GET',headers:{}}); return false; }
            catch { return true; }
            """, arguments: [:], in: nil, in: .page)
        XCTAssertEqual(rejected as? Bool, true)
    }
}
