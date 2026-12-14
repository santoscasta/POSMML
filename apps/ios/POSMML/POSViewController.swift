import UIKit
import WebKit

final class POSViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private(set) var webView: WKWebView!
    private let bridge = POSBridge()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(LocalWeb(), forURLScheme: LocalWeb.home.scheme!)
        let controller = config.userContentController
        bridge.presenter = self
        for name in ["posAPI", "posPrint", "posScan", "posCSV"] {
            controller.addScriptMessageHandler(bridge, contentWorld: .page, name: name)
        }
        let web = WKWebView(frame: .zero, configuration: config)
        webView = web
        web.navigationDelegate = self
        web.uiDelegate = self
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            web.topAnchor.constraint(equalTo: safe.topAnchor),
            web.bottomAnchor.constraint(equalTo: safe.bottomAnchor)
        ])
        web.load(URLRequest(url: LocalWeb.home))
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        if LocalWeb.trusted(url), action.targetFrame?.isMainFrame == true {
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
        if let url, url.scheme == "https", action.navigationType == .linkActivated {
            UIApplication.shared.open(url)
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled, presentedViewController == nil else { return }
        let alert = UIAlertController(title: "No se pudo abrir POS MML",
                                      message: "Vuelve a cargar la aplicación. Si el problema continúa, revisa la instalación.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Reintentar", style: .default) { [weak webView] _ in
            webView?.load(URLRequest(url: LocalWeb.home))
        })
        present(alert, animated: true)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Never replay an interrupted mutation. Pending checkouts are restored by the POS.
        webView.load(URLRequest(url: LocalWeb.home))
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard presentedViewController == nil else { completionHandler(); return }
        let alert = UIAlertController(title: "POS MML", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard presentedViewController == nil else { completionHandler(false); return }
        let alert = UIAlertController(title: "POS MML", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }
}

@MainActor
private final class POSBridge: NSObject, WKScriptMessageHandlerWithReply {
    weak var presenter: POSViewController?
    private let api = POSAPI()
    private let scanner = BarcodeScanner()
    private let printer = TicketPrinter()

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let presenter, message.frameInfo.isMainFrame,
              LocalWeb.trusted(message.frameInfo.request.url) else {
            replyHandler(nil, "Origen no autorizado.")
            return
        }
        switch message.name {
        case "posAPI":
            Task {
                do { replyHandler(try await api.send(message.body), nil) }
                catch { replyHandler(nil, "No se pudo contactar con el TPV. Comprueba la conexión.") }
            }
        case "posScan":
            scanner.scan(from: presenter) { result in
                switch result {
                case .success(let value): replyHandler(value, nil)
                case .failure(let error): replyHandler(nil, error.localizedDescription)
                }
            }
        case "posPrint":
            guard let html = message.body as? String else { replyHandler(false, nil); return }
            printer.printTicket(html: html, from: presenter) { replyHandler($0, nil) }
        case "posCSV":
            guard let csv = message.body as? [String: String], let name = csv["name"],
                  name.range(of: #"^[a-z0-9-]+\.csv$"#, options: .regularExpression) != nil,
                  let text = csv["text"], presenter.presentedViewController == nil else {
                replyHandler(false, nil)
                return
            }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let file = directory.appendingPathComponent(name)
                try Data(text.utf8).write(to: file, options: .completeFileProtection)
                let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
                share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: directory) }
                presenter.present(share, animated: true)
                replyHandler(true, nil)
            } catch {
                try? FileManager.default.removeItem(at: directory)
                replyHandler(false, nil)
            }
        default: replyHandler(nil, "Acción no disponible.")
        }
    }
}
