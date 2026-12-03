import SwiftUI
import WebKit

/// Egy bejegyzés hozzászólásai: mint az Instagram appban, alulról felúszó lapon nyílnak meg
/// a bejegyzés fölött (a hírfolyam a lap mögött a helyén marad).
struct CommentsRequest: Identifiable {
    let id = UUID()
    /// Az Instagram hozzászólás-oldala, pl. /p/ABC/comments/
    let path: String
    /// Melyik fülről nyitották (ha a lapon egy profilra koppintanak, ott nyílik meg).
    let from: AppTab
}

struct CommentsSheet: View {
    let request: CommentsRequest
    let store: WebViewStore
    /// A lapon egy másik oldalra (pl. profilra) koppintottak: a lap bezárul, az oldal a fülön nyílik.
    let onLeave: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text("Comments")
                .font(.system(size: 16, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
                .padding(.bottom, 12)
            CommentsWebView(request: request, store: store, onLeave: onLeave)
        }
        .background(Color(uiColor: .igBackground).ignoresSafeArea())
        .presentationDetents([.fraction(0.68), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(Color(uiColor: .igBackground))
    }
}

private struct CommentsWebView: UIViewRepresentable {
    let request: CommentsRequest
    let store: WebViewStore
    let onLeave: (String) -> Void

    func makeCoordinator() -> CommentsWebController { CommentsWebController(onLeave: onLeave) }

    func makeUIView(context: Context) -> WKWebView {
        context.coordinator.makeWebView(request: request, store: store)
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onLeave = onLeave
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: CommentsWebController) {
        webView.stopLoading()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "noReels")
        #if DEBUG
        DebugConsole.sheetWebView = nil
        #endif
    }
}

final class CommentsWebController: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    var onLeave: (String) -> Void
    private var left = false

    init(onLeave: @escaping (String) -> Void) {
        self.onLeave = onLeave
    }

    func makeWebView(request: CommentsRequest, store: WebViewStore) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store.dataStore
        config.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.delaysContentTouches = false
        webView.isOpaque = false
        webView.backgroundColor = .igBackground
        webView.scrollView.backgroundColor = .igBackground
        webView.underPageBackgroundColor = .igBackground
        webView.hideInputAccessoryBar()
        webView.customUserAgent = WebTab.userAgent
        #if DEBUG
        webView.isInspectable = true
        DebugConsole.sheetWebView = webView
        #endif
        webView.navigationDelegate = self
        webView.uiDelegate = self
        let ucc = webView.configuration.userContentController
        ucc.add(WeakScriptHandler(self), name: "noReels")
        var dict: [String: Any] = ["hideReels": store.config.hideReels, "hideExplore": store.config.hideExplore,
                                   "tab": request.from.rawValue, "sheet": true]
        if let username = store.username { dict["username"] = username }
        let json = (try? JSONSerialization.data(withJSONObject: dict)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        WebTab.userScripts(configJSON: json, safeTop: 0).forEach(ucc.addUserScript)
        webView.load(URLRequest(url: WebViewStore.base.appendingPathComponent(request.path)))
        return webView
    }

    private func leave(to path: String) {
        guard !left else { return }
        left = true
        onLeave(path)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "sheetLeave":
            if let path = body["path"] as? String { leave(to: path) }
        case "haptic":
            if (body["style"] as? String) == "like" {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } else {
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.8)
            }
        default:
            break
        }
    }

    /// Teljes oldalbetöltés egy másik oldalra (nem a hozzászólásokra): az a fülön nyíljon meg.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.targetFrame?.isMainFrame == true, action.navigationType == .linkActivated,
           let url = action.request.url, url.host?.hasSuffix("instagram.com") == true,
           !url.path.contains("/comments") {
            decisionHandler(.cancel)
            leave(to: url.path)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { UIApplication.shared.open(url) }
        return nil
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}
