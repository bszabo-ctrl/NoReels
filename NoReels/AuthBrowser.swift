import SwiftUI
import WebKit
import Observation

// MARK: Kijelentkezett állapot: üdvözlő képernyő + böngészőablak az Instagram bejelentkezéséhez

/// Melyik Instagram-oldal nyíljon a böngészőablakban (bejelentkezés vagy regisztráció).
struct AuthRequest: Identifiable {
    let id = UUID()
    let path: String

    static let login = AuthRequest(path: "/accounts/login/")
    static let signup = AuthRequest(path: "/accounts/emailsignup/")
}

/// A NoReels saját nyitóképernyője, amíg nincs bejelentkezett fiók. A bejelentkezés és a
/// regisztráció böngészőablakban, a valódi instagram.com oldalon történik; ha ott sikerül,
/// az ablak magától bezárul, és az app már bejelentkezve folytatja.
struct WelcomeView: View {
    let store: WebViewStore
    let canSwitchAccount: Bool
    let switchAccount: () -> Void

    @State private var auth: AuthRequest?
    @State private var finishing = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 40)
            AppIconPreview(name: AppIconChoice.current.previewName, size: 104)
                .shadow(color: .black.opacity(0.3), radius: 18, y: 10)
                .padding(.bottom, 22)
            Text(verbatim: "NoReels")
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.5)
            Text("Your feed, without Reels.")
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .padding(.top, 6)
            Spacer(minLength: 40)

            if finishing {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large)
                    Text("Signing in…")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .frame(height: 140)
                .transition(.opacity)
            } else {
                VStack(spacing: 12) {
                    Button { auth = .login } label: {
                        Text("Log in with Instagram")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(Color(uiColor: .systemBackground))
                            .background(Color.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    Button { auth = .signup } label: {
                        Text("Create new account")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(.primary)
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.2), lineWidth: 1)
                            }
                    }
                    if canSwitchAccount {
                        Button("Switch account", action: switchAccount)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .transition(.opacity)
            }

            Text("You sign in on Instagram's own website in a browser window. NoReels never stores your password.")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
                .padding(.top, 28)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .igBackground).ignoresSafeArea())
        .animation(.smooth(duration: 0.25), value: finishing)
        .sheet(item: $auth) { request in
            AuthBrowserSheet(request: request, dataStore: store.dataStore) {
                auth = nil
                didLogIn()
            }
        }
        .task {
            // Ha már van érvényes munkamenet (pl. a böngészőablak bezárása előtt sikerült),
            // nem kell újra bejelentkezni.
            if await AuthBrowser.hasSession(in: store.dataStore) { didLogIn() }
        }
    }

    /// A munkamenet megvan: a Főoldal újratölt, a felhasználónév felismerése után eltűnik ez a képernyő.
    private func didLogIn() {
        finishing = true
        store.open(.home, path: "/")
        // Ha valamiért nem ismerjük fel a fiókot, a gombok újra megjelennek.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { finishing = false }
    }
}

/// Böngészőablak (mint a Safari az appokban): felül a valódi cím lakattal, alatta az
/// Instagram saját oldala, a NoReels módosításai nélkül.
struct AuthBrowserSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var browser: AuthBrowser

    init(request: AuthRequest, dataStore: WKWebsiteDataStore, onLoggedIn: @escaping () -> Void) {
        _browser = State(initialValue: AuthBrowser(path: request.path, dataStore: dataStore, onLoggedIn: onLoggedIn))
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                HStack(spacing: 5) {
                    Image(systemName: browser.isSecure ? "lock.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(verbatim: browser.host)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 90)
                HStack {
                    Button("Done") { dismiss() }
                        .font(.system(size: 17, weight: .semibold))
                    Spacer()
                    Button { browser.reload() } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 17, weight: .medium))
                    }
                    .accessibilityLabel(Text("Reload"))
                }
                .padding(.horizontal, 18)
            }
            .frame(height: 54)
            .tint(.primary)
            ProgressView(value: browser.progress)
                .progressViewStyle(.linear)
                .frame(height: 2)
                .opacity(browser.isLoading ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: browser.isLoading)
            AuthWebView(webView: browser.webView)
                .ignoresSafeArea(edges: .bottom)
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }
}

private struct AuthWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

@Observable
final class AuthBrowser: NSObject, WKNavigationDelegate, WKUIDelegate, WKHTTPCookieStoreObserver {
    var host = "instagram.com"
    var isSecure = true
    var progress = 0.0
    var isLoading = true

    @ObservationIgnored let webView: WKWebView
    @ObservationIgnored private let dataStore: WKWebsiteDataStore
    @ObservationIgnored private let onLoggedIn: () -> Void
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var done = false
    @ObservationIgnored private var poll: Timer?

    init(path: String, dataStore: WKWebsiteDataStore, onLoggedIn: @escaping () -> Void) {
        self.dataStore = dataStore
        self.onLoggedIn = onLoggedIn
        let config = WKWebViewConfiguration()
        // Ugyanaz az adattár, mint a füleké: a bejelentkezés után a fülek is be vannak jelentkezve.
        config.websiteDataStore = dataStore
        webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = WebTab.userAgent
        webView.allowsBackForwardNavigationGestures = true
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        dataStore.httpCookieStore.add(self)
        observations = [
            webView.observe(\.url, options: [.initial, .new]) { [weak self] web, _ in
                DispatchQueue.main.async { self?.updateAddress(web.url) }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] web, _ in
                DispatchQueue.main.async { self?.progress = web.estimatedProgress }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] web, _ in
                DispatchQueue.main.async { self?.isLoading = web.isLoading }
            },
        ]
        if let url = URL(string: path, relativeTo: WebViewStore.base) {
            webView.load(URLRequest(url: url))
        }
        // A süti-változásról szóló értesítés nem mindig érkezik meg: amíg az ablak nyitva van,
        // másodpercenként is megnézzük, megvan-e már a munkamenet.
        poll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.checkSession()
        }
    }

    deinit {
        poll?.invalidate()
        dataStore.httpCookieStore.remove(self)
    }

    func reload() { webView.reload() }

    private func updateAddress(_ url: URL?) {
        guard let url else { return }
        var host = url.host ?? ""
        if host.hasPrefix("www.") { host.removeFirst(4) }
        self.host = host.isEmpty ? url.absoluteString : host
        isSecure = url.scheme == "https"
    }

    /// Van-e már bejelentkezett Instagram-munkamenet (sessionid süti) az adattárban.
    static func hasSession(in dataStore: WKWebsiteDataStore) async -> Bool {
        let cookies = await dataStore.httpCookieStore.allCookies()
        return cookies.contains { $0.name == "sessionid" && $0.domain.hasSuffix("instagram.com") && !$0.value.isEmpty }
    }

    // A bejelentkezés (vagy a regisztráció végén az automatikus belépés) után megjelenik a
    // munkamenet sütije: ekkor az ablak bezárul.
    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        checkSession()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        checkSession()
    }

    private func checkSession() {
        guard !done else { return }
        Task { @MainActor [weak self] in
            guard let self, !self.done, await Self.hasSession(in: self.dataStore) else { return }
            self.done = true
            self.poll?.invalidate()
            // Rövid szünet, hogy az Instagram befejezze a bejelentkezés utáni átirányítást.
            try? await Task.sleep(nanoseconds: 600_000_000)
            self.onLoggedIn()
        }
    }

    // Felugró ablak (pl. Facebookos bejelentkezés): ugyanebben az ablakban nyílik meg.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil { webView.load(action.request) }
        return nil
    }
}
