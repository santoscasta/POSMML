import XCTest
import WebKit
@testable import POSMML

final class POSMMLTests: XCTestCase {
    @MainActor
    func testNativeRequest() async throws {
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
        XCTAssertNotNil(LocalWeb.resource(for: LocalWeb.home))
        XCTAssertNil(LocalWeb.resource(for: URL(string: "posmml://app/assets/../Info.plist")!))
        var loaded = false
        for _ in 0..<450 {
            if let ready = try? await web.evaluateJavaScript("document.querySelector('input[type=password]') !== null") as? Bool, ready {
                loaded = true
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard loaded else {
            let state = try await web.evaluateJavaScript("[location.href,document.readyState,document.title,document.scripts.length,typeof crypto.randomUUID]")
            XCTFail("Packaged login unavailable: \(state)")
            return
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
            """, contentWorld: .page)
        XCTAssertEqual(rejected as? Bool, true)

        // Replace only the test process's handlers. No account, store or camera is used.
        let fixtures = StoreFixtures()
        let controller = web.configuration.userContentController
        for name in ["posAPI", "posScan"] {
            controller.removeScriptMessageHandler(forName: name, contentWorld: .page)
            controller.addScriptMessageHandler(fixtures, contentWorld: .page, name: name)
        }
        let result = try await web.callAsyncJavaScript("""
            const waitFor = async (check) => {
              for (let i = 0; i < 100; i++) {
                if (check()) return true;
                await new Promise(resolve => setTimeout(resolve, 50));
              }
              return false;
            };
            const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
            for (const field of document.querySelectorAll('input')) {
              setter.call(field, 'fixture');
              field.dispatchEvent(new Event('input', {bubbles:true}));
            }
            document.querySelector('button[type=submit]').click();
            if (!await waitFor(() => document.body.innerText.includes('Chaqueta de prueba'))) return 'login';
            document.querySelector('button[aria-label="Escanear código"]').click();
            if (!await waitFor(() => document.body.innerText.includes('6 meses añadido al carrito'))) return 'scan';
            const button = label => Array.from(document.querySelectorAll('button')).find(b => b.innerText === label);
            button('Mi cuenta').click();
            if (!await waitFor(() => location.pathname === '/mi-cuenta')) return 'navigation';
            return sessionStorage.getItem('pos.access-session.v1') ? 'session' : 'ok';
            """, contentWorld: .page)
        XCTAssertEqual(result as? String, "ok")
    }
}

@MainActor
private final class StoreFixtures: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        if message.name == "posScan" { replyHandler("0123456789012", nil); return }
        guard let request = try? POSAPI.request(message.body) else {
            replyHandler(nil, "Invalid request")
            return
        }
        let body: String
        switch request.url?.path {
        case "/api/auth/login", "/api/auth/me":
            body = #"{"user":{"name":"Ana","role":"collaborator"},"session":{"id":"a"},"token":"fixture"}"#
        case "/api/graphql":
            XCTAssertEqual(request.value(forHTTPHeaderField: "authorization"), "Bearer fixture")
            body = """
            {"data":{"metaobjects":{"nodes":[],"pageInfo":{"hasNextPage":false}},
            "products":{"edges":[{"node":{"id":"p","title":"Chaqueta de prueba","status":"ACTIVE",
            "totalInventory":2,"variants":{"edges":[{"node":{"id":"v","title":"6 meses","price":"23.90",
            "barcode":"0123456789012","inventoryQuantity":2,"selectedOptions":[]}}],"pageInfo":{"hasNextPage":false}}}}],
            "pageInfo":{"hasNextPage":false}}}}
            """
        case "/api/attendance/overview": body = #"{"employee":{"id":"e"},"employees":[]}"#
        case "/api/sessions/current": body = "null"
        default: body = "[]"
        }
        replyHandler(["body": body, "headers": [String: String](), "status": 200], nil)
    }
}
