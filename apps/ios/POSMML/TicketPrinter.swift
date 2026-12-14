import UIKit
import WebKit

@MainActor
final class TicketPrinter: NSObject, WKNavigationDelegate, UIPrintInteractionControllerDelegate {
    private static let resourceRules = """
    [
      { "trigger": { "url-filter": ".*" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^about:blank$" }, "action": { "type": "ignore-previous-rules" } },
      { "trigger": { "url-filter": "^data:image/jpeg;base64," }, "action": { "type": "ignore-previous-rules" } }
    ]
    """

    private weak var presenter: UIViewController?
    private var webView: WKWebView?
    private var navigation: WKNavigation?
    private var controller: UIPrintInteractionController?
    private var requestID: UUID?
    private var completion: ((Bool) -> Void)?
    private var timeout: Task<Void, Never>?
    private var rules: WKContentRuleList?
    private lazy var logoSource: String? = {
        guard let url = Bundle.main.url(forResource: "logo-myminileo", withExtension: "jpg", subdirectory: "Web"),
              let image = try? Data(contentsOf: url) else { return nil }
        return "data:image/jpeg;base64," + image.base64EncodedString()
    }()

    func printTicket(html: String, from presenter: UIViewController, completion: @escaping (Bool) -> Void) {
        guard requestID == nil, !html.isEmpty, UIPrintInteractionController.isPrintingAvailable,
              presenter.viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive,
              presenter.presentedViewController == nil else {
            completion(false)
            return
        }

        let id = UUID()
        requestID = id
        self.presenter = presenter
        self.completion = completion
        timeout = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 8_000_000_000) }
            catch { return }
            self?.finish(id)
        }

        if let rules {
            loadTicket(html, rules: rules, id: id)
            return
        }

        Task { [weak self] in
            let rules = try? await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "posmml-ticket-offline-v1",
                encodedContentRuleList: Self.resourceRules
            )
            guard let self, self.requestID == id else { return }
            guard let rules else {
                self.finish(id)
                return
            }
            self.rules = rules
            self.loadTicket(html, rules: rules, id: id)
        }
    }

    private func loadTicket(_ html: String, rules: WKContentRuleList, id: UUID) {
        guard let host = presenter?.viewIfLoaded, host.window != nil else {
            finish(id)
            return
        }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.userContentController.add(rules)

        let view = WKWebView(frame: CGRect(x: -320, y: 0, width: 320, height: 480), configuration: configuration)
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        view.navigationDelegate = self
        host.insertSubview(view, at: 0)
        webView = view

        // Install the policy before parsing any receipt markup.
        let head = """
        <!doctype html><html lang="es"><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'">
        """
        var document = html.replacingOccurrences(
            of: #"\A\s*(?:<!doctype\s+html\s*>\s*)?(?:<html\b[^>]*>\s*)?(?:<head\b[^>]*>)?"#,
            with: head,
            options: [.regularExpression, .caseInsensitive]
        )
        // Receipts use inline styles. Disable link hints before WebKit can preconnect or prefetch DNS.
        document = document.replacingOccurrences(of: "<link", with: "&lt;link", options: .caseInsensitive)
        if let logoSource {
            document = document.replacingOccurrences(of: #"src="/logo-myminileo.jpg""#, with: "src=\"\(logoSource)\"")
        }
        navigation = view.loadHTMLString(document, baseURL: nil)
        if navigation == nil { finish(id) }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        let localDocument = navigationAction.targetFrame?.isMainFrame == true
            && navigationAction.request.url?.absoluteString == "about:blank"
        return localDocument ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView, navigation === self.navigation,
              let id = requestID, let completion else { return }
        guard let presenter, presenter.presentedViewController == nil,
              presenter.viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive else {
            finish(id)
            return
        }

        let info = UIPrintInfo(dictionary: nil)
        info.jobName = "POS My mini Leo"
        info.outputType = .general
        info.orientation = .portrait

        let controller = UIPrintInteractionController.shared
        self.controller = controller
        controller.delegate = self
        controller.printInfo = info
        controller.printFormatter = webView.viewPrintFormatter()

        // Resolve as soon as the sheet opens. Keep the formatter alive through cancellation or printing.
        self.completion = nil
        timeout?.cancel()
        timeout = nil
        let presented = controller.present(animated: true) { [weak self] _, _, _ in
            Task { @MainActor in self?.finish(id) }
        }
        if !presented { finish(id) }
        completion(presented)
    }

    func printInteractionControllerParentViewController(_ printInteractionController: UIPrintInteractionController) -> UIViewController? {
        presenter
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if webView === self.webView, navigation === self.navigation, let id = requestID { finish(id) }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if webView === self.webView, navigation === self.navigation, let id = requestID { finish(id) }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === self.webView, completion != nil, let id = requestID { finish(id) }
    }

    private func finish(_ id: UUID) {
        guard requestID == id else { return }
        requestID = nil
        let completion = self.completion
        self.completion = nil
        timeout?.cancel()
        timeout = nil
        controller?.printFormatter = nil
        controller?.printInfo = nil
        controller?.delegate = nil
        controller = nil
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        webView?.removeFromSuperview()
        webView = nil
        navigation = nil
        presenter = nil
        completion?(false)
    }
}
