import UIKit
import WebKit
import Observation
import ObjectiveC

/// Fülenként egy-egy WKWebView, közös bejelentkezéssel. A nézetek megmaradnak fülváltáskor,
/// így ott folytatod, ahol abbahagytad.
final class WebViewStore {
    static let base = URL(string: "https://www.instagram.com")!

    private(set) var tabs: [AppTab: WebTab] = [:]
    private(set) var config: BlockerConfig
    private(set) var username: String?
    /// Az aktuális fiók webes adattára (sütik, bejelentkezés); fiókonként külön.
    private(set) var dataStore: WKWebsiteDataStore

    /// A webes tartalom kér fülváltást (pl. a DM ikon a főoldalon).
    var onOpenTab: ((AppTab) -> Void)?
    /// Megtaláltuk a bejelentkezett felhasználó nevét.
    var onUsername: ((String) -> Void)?
    /// Megtaláltuk a bejelentkezett felhasználó profilképét (a Profil fül ikonjához).
    var onAvatar: ((String) -> Void)?
    /// A profil ≡ gombja: a natív beállítások megnyitása.
    var onMenu: (() -> Void)?
    /// Az „Új bejegyzés” képernyő megnyitása.
    var onCreate: (() -> Void)?
    /// A weboldalon felfelé görgetnek: a menüsáv nőjön vissza teljes méretre.
    var onScrollUp: (() -> Void)?

    /// A profil fejlécében a felhasználónévre koppintottak: a fiókváltó nyíljon meg.
    var onAccounts: (() -> Void)?
    /// Egy bejegyzés hozzászólásai: alulról felúszó lapon nyílnak meg.
    var onComments: ((CommentsRequest) -> Void)?

    init(config: BlockerConfig, account: Account) {
        self.config = config
        self.username = account.username
        self.dataStore = Self.dataStore(for: account)
        makeTabs()
        NotificationCenter.default.addObserver(forName: UIContentSizeCategory.didChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tabs.values.forEach { $0.updateTextSize() } }
        }
        // Szándékosan nincs előtöltés: ha egy webnézet még a képernyőre kerülése előtt
        // elkezd tölteni, a WebKit érintéskezelése összeakad, és görgetéskor összeomlik az app.
        // Minden fül akkor kezd tölteni, amikor először megjelenik (WebTabView.onAppear).
    }

    func tab(_ kind: AppTab) -> WebTab { tabs[kind]! }

    private func makeTabs() {
        for kind in AppTab.allCases {
            tabs[kind] = WebTab(kind: kind, store: self)
        }
    }

    static func dataStore(for account: Account) -> WKWebsiteDataStore {
        account.usesDefaultStore ? .default() : WKWebsiteDataStore(forIdentifier: account.id)
    }

    /// Fiókváltás: a fülek webnézetei megszűnnek, és az új fiók adattárával jönnek létre újra
    /// (a nézet a fiók azonosítójával frissül, így minden fül elölről tölt).
    func switchTo(_ account: Account) {
        tabs.values.forEach { $0.tearDown() }
        username = account.username
        dataStore = Self.dataStore(for: account)
        makeTabs()
    }

    /// Egy fiók webes adatainak törlése (kijelentkezés). A saját adattárat — ha már nem
    /// használja webnézet — teljesen el is távolítjuk.
    static func removeData(of account: Account, completion: @escaping () -> Void = {}) {
        let store = dataStore(for: account)
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {
            completion()
            guard !account.usesDefaultStore else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                WKWebsiteDataStore.remove(forIdentifier: account.id) { _ in }
            }
        }
    }

    /// Valamelyik fülön megnézted az értesítéseket: minden fülön tűnjön el a szív jelzése.
    func notificationsSeen() {
        for tab in tabs.values {
            tab.evaluate("window.__noReelsNotificationsSeen && window.__noReelsNotificationsSeen()")
        }
    }

    func rootPath(for kind: AppTab) -> String? {
        switch kind {
        case .home: "/"
        case .search: config.hideExplore ? "/explore/search/" : "/explore/"
        case .messages: "/direct/inbox/"
        case .profile: username.map { "/\($0)/" }
        }
    }

    static var statusBarHeight: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.top }
            .first ?? 47
    }

    func apply(_ config: BlockerConfig) {
        let exploreChanged = config.hideExplore != self.config.hideExplore
        self.config = config
        tabs.values.forEach { $0.apply(config) }
        if exploreChanged { tabs[.search]?.goRoot() }
    }

    func setUsername(_ name: String?) {
        guard name != username else { return }
        let justLoggedIn = username == nil && name != nil
        username = name
        tabs.values.forEach { $0.apply(config) } // a blocker.js is tudja, ki a saját profil
        tabs[.profile]?.resetRoot()
        // Bejelentkezés után a korábban (kijelentkezve) betöltött fülek frissüljenek.
        if justLoggedIn {
            for tab in tabs.values where tab.started && tab.kind != .home && tab.kind != .profile {
                tab.webView.reload()
            }
        }
    }

    /// A profil "+" gombja: átvált a Főoldalra, és ott megnyomja az Instagram saját "+" gombját.
    /// A „+” gomb (Főoldal vagy Profil): az app saját „Új bejegyzés” képernyője nyílik meg.
    func openCreate() {
        onCreate?()
    }

    enum CreateKind: String { case post, story }

    /// A kiválasztott fotó átadása az Instagram feltöltésének a Főoldal fülön (onnan az Instagram
    /// saját szerkesztője folytatja). Igaz, ha az Instagram átvette a fotót.
    @MainActor
    func create(_ kind: CreateKind, jpeg: Data) async -> Bool {
        guard let home = tabs[.home] else { return false }
        onOpenTab?(.home)
        if home.webView.url?.path != "/" || !home.hasLoadedOnce {
            home.load(path: "/")
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if home.webView.url?.path == "/", !home.isLoading { break }
            }
            try? await Task.sleep(nanoseconds: 800_000_000)
        }
        do {
            let result = try await home.webView.callAsyncJavaScript(
                "return window.__noReelsCreate ? await window.__noReelsCreate(kind, data, 'image/jpeg') : false;",
                arguments: ["kind": kind.rawValue, "data": jpeg.base64EncodedString()],
                contentWorld: .page)
            return (result as? Bool) == true
        } catch {
            return false
        }
    }

    func open(_ kind: AppTab, path: String) {
        tabs[kind]?.load(path: path)
        onOpenTab?(kind)
    }

    func didDiscover(username name: String) {
        guard name != username else { return }
        onUsername?(name)
    }

    /// Kijelentkezés: az aktuális fiók minden sütijének és webes adatának törlése.
    func clearAllData() {
        dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { [weak self] in
            guard let self else { return }
            self.username = nil
            self.tabs.values.forEach { $0.reset() }
            self.tabs[.home]?.loadIfNeeded()
        }
    }
}

/// Egy fül webes tartalma és állapota.
@Observable
final class WebTab {
    let kind: AppTab
    var progress: Double = 0
    var isLoading = false
    var errorMessage: String?
    var hasLoadedOnce = false
    /// Igaz, amíg sötét teljes képernyős tartalom (Reels-néző) van nyitva ezen a fülön.
    var isShowingDarkViewer = false
    /// Valaki profilja lejjebb görgetve: a lebegő fejléc tartalma (nil = nem látszik).
    var profileHeader: ProfileHeaderState?
    /// Az Instagram rögzített fejléce látszik: a státuszsor mögötti sáv tömör háttérszínű legyen.
    var topBarSolid = false
    /// A Főoldal „Neked ˅” menüje nyitva (a natív üveghatású menü).
    var feedMenu: FeedMenuState?
    /// Igaz, amíg egy beszélgetés (DM) van nyitva: ilyenkor a menüsáv eltűnik, mint az appban.
    var isInThread = false {
        didSet {
            guard oldValue != isInThread else { return }
            guardScrollTop()
            host.threadMode = isInThread
            host.updateObscuredInsets()
        }
    }

    /// A webnézet lustán jön létre (első használatkor), mert minden webnézet saját
    /// WebKit-folyamatot indít, ami induláskor másodperceket vehet el.
    @ObservationIgnored fileprivate(set) var createdWebView: WKWebView?
    /// Állandó tároló a webnézet körül (ezt ágyazza be a SwiftUI).
    @ObservationIgnored let host = WebHostView()
    /// Húzásos frissítés folyik: ilyenkor a felső töltéscsík nem kell (a pörgő jelzi).
    var isPullRefreshing = false
    @ObservationIgnored private(set) var started = false
    @ObservationIgnored private weak var store: WebViewStore?
    @ObservationIgnored private var coordinator: WebCoordinator!
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    static var userAgent: String {
        let os = UIDevice.current.systemVersion.replacingOccurrences(of: ".", with: "_")
        let major = UIDevice.current.systemVersion.split(separator: ".").first ?? "18"
        return "Mozilla/5.0 (iPhone; CPU iPhone OS \(os) like Mac OS X) AppleWebKit/605.1.15 " +
            "(KHTML, like Gecko) Version/\(major).0 Mobile/15E148 Safari/604.1"
    }

    private static let blockerSource: String = {
        guard let url = Bundle.main.url(forResource: "blocker", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return source
    }()

    init(kind: AppTab, store: WebViewStore) {
        self.kind = kind
        self.store = store
        host.backgroundColor = .igBackground
    }

    var webView: WKWebView {
        if let existing = createdWebView { return existing }
        let created = makeWebView()
        createdWebView = created
        return created
    }

    private func makeWebView() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store?.dataStore ?? .default()
        config.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        // A görgetőnézet érintés-késleltetése a fülsáv alatt összeomlást okoz
        // (UIScrollViewDelayedTouchesBeganGestureRecognizer); a WebKit maga kezeli a koppintásokat.
        webView.scrollView.delaysContentTouches = false
        webView.isOpaque = false
        webView.backgroundColor = .igBackground
        webView.scrollView.backgroundColor = .igBackground
        webView.underPageBackgroundColor = .igBackground
        // Mint az appban: a billentyűzet fölött nincs a WebKit ˄ ˅ ✓ sávja.
        webView.hideInputAccessoryBar()
        webView.customUserAgent = Self.userAgent
        #if DEBUG
        webView.isInspectable = true
        #endif

        coordinator = WebCoordinator(tab: self)
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator
        webView.configuration.userContentController.add(WeakScriptHandler(coordinator), name: "noReels")
        installScripts(on: webView, store?.config ?? BlockerConfig(hideReels: true, hideExplore: true))

        webView.frame = host.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(webView)
        host.webView = webView
        host.updateObscuredInsets()
        startHidingColorExtension()

        // Húzd le a frissítéshez: saját pörgő, ami a fejléc alatt jelenik meg (mint az appban).
        // A rendszer UIRefreshControl-ja a rögzített fejléc mögé kerülne, és a contentInset-et is
        // elállítaná.
        host.onRefresh = { [weak self] in
            self?.isPullRefreshing = true
            self?.webView.reload()
        }
        host.onRefreshEnded = { [weak self] in self?.isPullRefreshing = false }

        observations = [
            webView.scrollView.observe(\.contentOffset) { [weak self] sv, _ in
                self?.enforceScrollTop(sv)
                self?.host.nativeHeaderBottom = self?.profileHeader != nil ? 54 : 0
                self?.host.scrollDidChange(sv)
            },
            webView.observe(\.estimatedProgress) { [weak self] wv, _ in self?.progress = wv.estimatedProgress },
            webView.observe(\.isLoading) { [weak self] wv, _ in self?.isLoading = wv.isLoading },
        ]
        return webView
    }

    var storeRef: WebViewStore? { store }

    // MARK: Betöltés

    func loadIfNeeded() {
        guard !started, let path = store?.rootPath(for: kind) else { return }
        started = true
        load(path: path)
    }

    func load(path: String) {
        guard let url = URL(string: path, relativeTo: WebViewStore.base) else { return }
        started = true
        errorMessage = nil
        webView.load(URLRequest(url: url))
    }

    /// Fül újra-koppintás: ha a gyökéren vagyunk, görgessen fel; különben vissza a gyökérre.
    func goRoot() {
        guard started, let root = store?.rootPath(for: kind) else { loadIfNeeded(); return }
        if webView.url?.path == root || webView.url?.path == String(root.dropLast()) {
            webView.evaluateJavaScript("window.scrollTo({top: 0, behavior: 'smooth'})")
        } else {
            load(path: root)
        }
    }

    /// Ha változik a gyökér (pl. a profil felhasználóneve), töltse újra, ha már betöltött.
    func resetRoot() {
        if started { started = false; loadIfNeeded() }
    }

    /// Fiókváltáskor: a webnézet végleg megszűnik (az új fiók új fület kap).
    func tearDown() {
        extensionTimer?.invalidate()
        extensionTimer = nil
        observations.forEach { $0.invalidate() }
        observations = []
        guard let webView = createdWebView else { return }
        webView.stopLoading()
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.removeFromSuperview()
        createdWebView = nil
    }

    func reset() {
        started = false
        hasLoadedOnce = false
        errorMessage = nil
        createdWebView?.load(URLRequest(url: URL(string: "about:blank")!))
    }

    func retry() {
        errorMessage = nil
        if webView.url != nil, webView.url?.absoluteString != "about:blank" {
            webView.reload()
        } else {
            started = false
            loadIfNeeded()
        }
    }

    /// Sötét (Reels-néző) háttér a webnézet mögé, hogy a menüsáv alatt se látsszon fehér csík.
    func setDarkBackground(_ dark: Bool) {
        isShowingDarkViewer = dark
        guard let webView = createdWebView else { return }
        let color = dark ? UIColor(red: 12 / 255, green: 16 / 255, blue: 20 / 255, alpha: 1) : UIColor.igBackground
        webView.backgroundColor = color
        webView.scrollView.backgroundColor = color
        webView.underPageBackgroundColor = color
        host.backgroundColor = color
        // Teljes képernyős néző (mint az appban): a videó a státuszsor mögé is benyúlik, lent a
        // menüsáv helyett egy hozzászólás-sáv van. A sötét rendszerszín alatt a weboldalak ne
        // váltsanak sötét témára: rögzítjük a mostani megjelenésüket.
        guardScrollTop()
        host.viewerMode = dark
        host.updateObscuredInsets()
        for other in store?.tabs.values.compactMap({ $0.createdWebView }) ?? [] {
            other.overrideUserInterfaceStyle = dark ? other.traitCollection.userInterfaceStyle : .unspecified
        }
        if dark {
            let top = host.window?.safeAreaInsets.top ?? 0
            webView.evaluateJavaScript("document.documentElement.style.setProperty('--nr-safe-top', '\(Int(top))px')")
        }
        // iOS 26: a menüsáv mögötti világos "edge effect" fátyol ne fehérítse ki a sötét nézőt.
        if #available(iOS 26.0, *) {
            webView.scrollView.bottomEdgeEffect.isHidden = dark
        }
    }

    /// A WebKit a takart sávokba (státuszsor mögé, menüsáv mögé) "színkiterjesztést" rajzol az oldal
    /// fejlécének színével, ezért ott egyszínű fehér sáv látszana. Mint az Instagram appban, ott is a
    /// tartalom látsszon: ezeket a nézeteket mindig elrejtjük (a WebKit időnként újra létrehozza őket).
    private func startHidingColorExtension() {
        extensionTimer?.invalidate()
        if let webView = createdWebView { setColorExtensionHidden(true, in: webView) }
        extensionTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, let webView = self.createdWebView, webView.window != nil else { return }
            self.setColorExtensionHidden(true, in: webView)
        }
    }

    @ObservationIgnored private var extensionTimer: Timer?

    // MARK: Az oldal teteje a menüsáv be-/kiúszásakor

    /// A felső takart sáv (státuszsor) miatt az oldal teteje a -62-es eltolás. Amikor a menüsáv
    /// eltűnik vagy visszajön, az iOS ezt 0-ra állíthatja, és az oldal 62 ponttal lecsúszna.
    /// Ha az oldal a tetején volt, az átmenet alatt ott tartjuk (amíg nem görgetsz).
    @ObservationIgnored private var scrollTopGuardUntil = Date.distantPast

    private func guardScrollTop() {
        guard #available(iOS 26.0, *), let webView = createdWebView else { return }
        if webView.scrollView.contentOffset.y <= -webView.obscuredContentInsets.top + 1 {
            scrollTopGuardUntil = Date().addingTimeInterval(1.2)
        }
    }

    @ObservationIgnored private var lastOffsetY: CGFloat = 0

    private func enforceScrollTop(_ scrollView: UIScrollView) {
        guard #available(iOS 26.0, *), let webView = createdWebView else { return }
        let top = -webView.obscuredContentInsets.top
        let previous = lastOffsetY
        defer { lastOffsetY = scrollView.contentOffset.y }
        guard top < 0, !scrollView.isDragging, abs(scrollView.contentOffset.y - top) > 0.5 else { return }
        // A menüsáv összemenésekor/visszanövésekor az iOS a tetejéről (-62) hirtelen 0-ra állítja az
        // eltolást: ilyenkor az oldal teteje a státuszsor alá csúszna. Ezt azonnal visszaállítjuk.
        let jumpedFromTop = previous <= top + 1 && scrollView.contentOffset.y == 0
        let guarded = Date() < scrollTopGuardUntil && !scrollView.isDecelerating
        if jumpedFromTop || guarded {
            scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: top)
        }
    }

    // MARK: Főoldal „Neked ˅” menü

    func selectFeed(_ variant: FeedMenuState.Variant) {
        feedMenu = nil
        webView.evaluateJavaScript("window.__nrFeedSelect && window.__nrFeedSelect('\(variant.rawValue)')")
    }

    // MARK: Lebegő profilfejléc gombjai

    func profileBack() {
        guard let webView = createdWebView else { return }
        if webView.canGoBack { webView.goBack() } else { goRoot() }
    }

    func profileSelectTab(_ href: String) {
        // Csak felhasználónév-karakterek mehetnek a szkriptbe.
        guard href.range(of: #"^/[A-Za-z0-9._]+/(?:[a-z]+/)?$"#, options: .regularExpression) != nil else { return }
        createdWebView?.evaluateJavaScript("window.__noReelsProfile && window.__noReelsProfile.tab('\(href)')")
    }

    /// JavaScript futtatása a fülön (csak ha a webnézet már létezik).
    func evaluate(_ script: String) {
        createdWebView?.evaluateJavaScript(script)
    }

    // MARK: Oldalra lépés animációval (mint az appban: jobbról becsúszik, vissza jobbra ki)

    @ObservationIgnored private var pendingNavigation: (() -> Void)?

    /// A weboldal egy aloldalra lép (vagy vissza): a régi tartalomról pillanatkép takarja a
    /// váltást, majd amint az új oldal kirajzolódott, natív animációval cserélődnek.
    func animatedNavigation(push: Bool, script: String) {
        guard pendingNavigation == nil, let webView = createdWebView, host.bounds.width > 0,
              let snapshot = webView.snapshotView(afterScreenUpdates: false) else {
            createdWebView?.evaluateJavaScript(script)
            return
        }
        let width = host.bounds.width
        snapshot.frame = webView.frame
        host.insertSubview(snapshot, aboveSubview: webView)
        let dim = UIView(frame: host.bounds)
        dim.backgroundColor = .black
        dim.alpha = 0
        dim.isUserInteractionEnabled = false

        pendingNavigation = { [weak self, weak webView] in
            guard let self, let webView else { snapshot.removeFromSuperview(); return }
            let moving: UIView = push ? webView : snapshot
            moving.layer.shadowColor = UIColor.black.cgColor
            moving.layer.shadowOpacity = 0.25
            moving.layer.shadowRadius = 12
            moving.layer.shadowOffset = CGSize(width: -4, height: 0)
            moving.layer.shadowPath = UIBezierPath(rect: moving.bounds).cgPath
            if push {
                // Az új oldal jobbról érkezik, a régi kicsit balra csúszik és elsötétül.
                self.host.insertSubview(snapshot, belowSubview: webView)
                self.host.insertSubview(dim, aboveSubview: snapshot)
                webView.transform = CGAffineTransform(translationX: width, y: 0)
            } else {
                // A régi oldal jobbra kicsúszik, alatta az előző balról a helyére ér.
                self.host.insertSubview(dim, belowSubview: snapshot)
                dim.alpha = 0.18
                webView.transform = CGAffineTransform(translationX: -width * 0.3, y: 0)
            }
            UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0,
                           options: [.allowUserInteraction]) {
                if push {
                    webView.transform = .identity
                    snapshot.transform = CGAffineTransform(translationX: -width * 0.3, y: 0)
                    dim.alpha = 0.18
                } else {
                    snapshot.transform = CGAffineTransform(translationX: width, y: 0)
                    webView.transform = .identity
                    dim.alpha = 0
                }
            } completion: { _ in
                snapshot.removeFromSuperview()
                dim.removeFromSuperview()
                webView.transform = .identity
                moving.layer.shadowOpacity = 0
                if push {
                    // Az előző oldal képe megmarad az ujjat követő visszalapozáshoz.
                    snapshot.transform = .identity
                    snapshot.layer.shadowOpacity = 0
                    self.backSnapshot = snapshot
                    self.updateEdgePan()
                }
            }
        }
        webView.evaluateJavaScript(script)
        // Ha az oldal nem jelez vissza, akkor is lefut (ne maradjon ott a pillanatkép).
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.navigationReady() }
    }

    func navigationReady() {
        guard let run = pendingNavigation else { return }
        pendingNavigation = nil
        run()
    }

    // MARK: Ujjat követő visszalapozás az aloldalról (értesítések)

    /// Az aloldalra lépés előtti oldal képe (a hírfolyam), ez látszik a lap alatt húzás közben.
    @ObservationIgnored private var backSnapshot: UIView?
    @ObservationIgnored private var subpageActive = false
    @ObservationIgnored private var edgePan: UIScreenEdgePanGestureRecognizer?
    @ObservationIgnored private var edgePanTarget: GestureTarget?
    @ObservationIgnored private var edgeDim: UIView?

    /// A weboldal jelzi, hogy az aloldal (értesítések) megnyílt vagy bezárult.
    func setSubpageActive(_ active: Bool) {
        subpageActive = active
        // (A kép nincs a nézetben: a visszalépés animációja a saját példányát kezeli.)
        if !active { backSnapshot = nil }
        updateEdgePan()
    }

    /// Ha van az előző oldalról kép, a WebKit saját (üres, fehér) visszalapozása helyett a sajátunk működik.
    private func updateEdgePan() {
        guard let webView = createdWebView else { return }
        let custom = subpageActive && backSnapshot != nil
        webView.allowsBackForwardNavigationGestures = !custom
        if custom, edgePan == nil {
            let target = GestureTarget { [weak self] in self?.handleEdgePan($0) }
            let pan = UIScreenEdgePanGestureRecognizer(target: target, action: #selector(GestureTarget.fire(_:)))
            pan.edges = .left
            host.addGestureRecognizer(pan)
            edgePan = pan
            edgePanTarget = target
        }
        edgePan?.isEnabled = custom
    }

    private func handleEdgePan(_ pan: UIGestureRecognizer) {
        guard let pan = pan as? UIScreenEdgePanGestureRecognizer, let webView = createdWebView,
              let snapshot = backSnapshot else { return }
        let width = max(host.bounds.width, 1)
        let tx = min(max(pan.translation(in: host).x, 0), width)
        let progress = tx / width
        switch pan.state {
        case .began:
            snapshot.frame = webView.frame
            snapshot.transform = CGAffineTransform(translationX: -width * 0.3, y: 0)
            host.insertSubview(snapshot, belowSubview: webView)
            let dim = UIView(frame: host.bounds)
            dim.backgroundColor = .black
            dim.alpha = 0.18
            dim.isUserInteractionEnabled = false
            host.insertSubview(dim, aboveSubview: snapshot)
            edgeDim = dim
            webView.layer.shadowColor = UIColor.black.cgColor
            webView.layer.shadowOpacity = 0.25
            webView.layer.shadowRadius = 12
            webView.layer.shadowOffset = CGSize(width: -4, height: 0)
            webView.layer.shadowPath = UIBezierPath(rect: webView.bounds).cgPath
        case .changed:
            webView.transform = CGAffineTransform(translationX: tx, y: 0)
            snapshot.transform = CGAffineTransform(translationX: -width * 0.3 * (1 - progress), y: 0)
            edgeDim?.alpha = 0.18 * (1 - progress)
        case .ended, .cancelled, .failed:
            let velocity = pan.velocity(in: host).x
            let finish = pan.state == .ended && (velocity > 400 || (progress > 0.4 && velocity > -200))
            let dim = edgeDim
            edgeDim = nil
            UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 1,
                           initialSpringVelocity: abs(velocity) / width, options: [.allowUserInteraction]) {
                if finish {
                    webView.transform = CGAffineTransform(translationX: width, y: 0)
                    snapshot.transform = .identity
                    dim?.alpha = 0
                } else {
                    webView.transform = .identity
                    snapshot.transform = CGAffineTransform(translationX: -width * 0.3, y: 0)
                    dim?.alpha = 0.18
                }
            } completion: { [weak self] _ in
                dim?.removeFromSuperview()
                webView.layer.shadowOpacity = 0
                guard let self else { return }
                if finish {
                    // A kép takarja a váltást, amíg a weboldal visszaér az előző oldalra.
                    self.host.bringSubviewToFront(snapshot)
                    webView.transform = .identity
                    self.backSnapshot = nil
                    self.edgePan?.isEnabled = false
                    self.pendingNavigation = { snapshot.removeFromSuperview() }
                    webView.evaluateJavaScript("window.__nrNavBack()")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.navigationReady() }
                } else {
                    snapshot.removeFromSuperview()
                    snapshot.transform = .identity
                }
            }
        default:
            break
        }
    }

    func profileMore() {
        createdWebView?.evaluateJavaScript("window.__noReelsProfile && window.__noReelsProfile.more()")
    }

    func profileFollow() {
        createdWebView?.evaluateJavaScript("window.__noReelsProfile && window.__noReelsProfile.follow()")
    }

    /// A néző alsó hozzászólás-sávja: megnyitja az Instagram hozzászólás-paneljét, és az
    /// írómezőbe teszi a kurzort.
    func openComments() {
        createdWebView?.evaluateJavaScript("""
        (() => {
          const icon = document.querySelector('[data-noreels-viewer] svg[aria-label="Hozzászólás"], [data-noreels-viewer] svg[aria-label="Comment"]');
          const button = icon && icon.closest('[role="button"], button, a');
          if (!button) return;
          button.click();
          let tries = 0;
          const focus = () => {
            const field = document.querySelector('[role="dialog"] textarea, [role="dialog"] input[type="text"]');
            if (field) { field.focus(); return; }
            if (++tries < 20) setTimeout(focus, 100);
          };
          setTimeout(focus, 150);
        })();
        """)
    }

    private func setColorExtensionHidden(_ hidden: Bool, in view: UIView) {
        for sub in view.subviews {
            if NSStringFromClass(type(of: sub)).contains("ColorExtensionView") {
                sub.alpha = hidden ? 0 : 1
            } else {
                setColorExtensionHidden(hidden, in: sub)
            }
        }
    }

    // MARK: Blokkoló szkript

    private func configJSON(_ config: BlockerConfig) -> String {
        var dict: [String: Any] = ["hideReels": config.hideReels, "hideExplore": config.hideExplore, "tab": kind.rawValue]
        if let username = store?.username { dict["username"] = username }
        let data = try? JSONSerialization.data(withJSONObject: dict)
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    private func installScripts(on webView: WKWebView, _ config: BlockerConfig) {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        // Kijelentkezve a bejelentkező képernyőn a NoReels ikonja látszik.
        let icon = store?.username == nil ? Self.iconDataURL : nil
        Self.userScripts(configJSON: configJSON(config), safeTop: Int(WebViewStore.statusBarHeight), icon: icon)
            .forEach(ucc.addUserScript)
    }

    /// A jelenleg beállított alkalmazásikon PNG-ként, a weboldalnak átadható formában.
    private static var iconDataURL: String? {
        let name = MainActor.assumeIsolated { AppIconChoice.current.previewName }
        guard let data = UIImage(named: name)?.pngData() else { return nil }
        return "data:image/png;base64," + data.base64EncodedString()
    }

    /// Az oldalakba betöltött szkriptek (a fülek és a hozzászólás-lap közösen használja).
    static func userScripts(configJSON: String, safeTop: Int, icon: String? = nil) -> [WKUserScript] {
        [
            "window.__noReelsConfig = \(configJSON);" + (icon.map { "window.__nrIcon = '\($0)';" } ?? ""),
            // A státuszsor magassága már az oldal legelején ismert (a fejlécek ehhez igazodnak).
            "document.documentElement.style.setProperty('--nr-safe-top', '\(safeTop)px');",
            // A telefon betűméret-beállítása (Dynamic Type), mint az Instagram appban.
            textSizeScript,
            blockerSource,
        ].map { WKUserScript(source: $0, injectionTime: .atDocumentStart, forMainFrameOnly: true) }
    }

    /// A rendszer betűmérete a „Nagy” (alapértelmezett, 17 pt) alaphoz képest, százalékban.
    /// A kisegítő, extra nagy méreteknél felülről korlátozva, hogy az elrendezés ne essen szét.
    static var textSizePercent: Int {
        let body = UIFont.preferredFont(forTextStyle: .body).pointSize
        return Int((min(max(body / 17, 0.82), 1.6) * 100).rounded())
    }

    static var textSizeScript: String {
        let value = "\(textSizePercent)%"
        return "(function(){var s=document.documentElement.style;" +
            "s.setProperty('-webkit-text-size-adjust','\(value)','important');" +
            "s.setProperty('text-size-adjust','\(value)','important');})();"
    }

    /// A betűméret-beállítás megváltozott: a betöltött oldal azonnal átméreteződik,
    /// a következő betöltések pedig már az új értékkel indulnak.
    func updateTextSize() {
        guard let webView = createdWebView else { return }
        installScripts(on: webView, store?.config ?? BlockerConfig(hideReels: true, hideExplore: true))
        webView.evaluateJavaScript(Self.textSizeScript)
    }

    func apply(_ config: BlockerConfig) {
        // Ha még nincs webnézet, a létrehozáskor úgyis a friss beállításokat kapja.
        guard let webView = createdWebView else { return }
        installScripts(on: webView, config)
        webView.evaluateJavaScript("window.__noReelsApply && window.__noReelsApply(\(configJSON(config)))")
    }
}

/// Navigáció, külső linkek, és a blocker.js üzenetei.
final class WebCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private weak var tab: WebTab?
    private let allowedHosts = ["instagram.com", "facebook.com", "fb.com", "fbcdn.net", "cdninstagram.com"]

    init(tab: WebTab) { self.tab = tab }


    private func isAllowed(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return true }
        return allowedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func isReels(_ path: String) -> Bool {
        path.range(of: #"^/(?:[^/]+/)?reels?(?:/|$)"#, options: .regularExpression) != nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let tab, let url = action.request.url, action.targetFrame?.isMainFrame != false else {
            decisionHandler(.allow); return
        }
        let config = tab.storeRef?.config
        let onInstagram = url.host?.hasSuffix("instagram.com") == true

        let ownProfile = tab.storeRef?.username.map { url.path.lowercased().hasPrefix("/\($0.lowercased())/") } ?? false
        // Egyetlen Reels megnyitható (pl. valaki profiljáról); a nézője nem görgethető tovább.
        // Valakinek a Reels-füle (/nev/reels/) is megnyitható: rácsban mutatja a Reelseit.
        let singleReel = url.path.range(of: #"^/(?:[A-Za-z0-9._]+/)?reel/[^/]+/?$"#, options: .regularExpression) != nil
            || url.path.range(of: #"^/reels/[^/]+/?$"#, options: .regularExpression) != nil
        let userReelsTab = url.path.range(of: #"^/[A-Za-z0-9._]+/reels/?$"#, options: .regularExpression) != nil
            && !["/reels/", "/reels"].contains(url.path)
        if onInstagram, config?.hideReels != false, Self.isReels(url.path), !ownProfile, !singleReel, !userReelsTab {
            decisionHandler(.cancel)
            if !tab.hasLoadedOnce { tab.load(path: "/") }
            return
        }
        if onInstagram, config?.hideExplore == true, url.path == "/explore/" || url.path == "/explore" {
            decisionHandler(.cancel)
            tab.load(path: "/explore/search/")
            return
        }
        // DM-ek mindig az Üzenetek fülön nyíljanak.
        if onInstagram, tab.kind != .messages, url.path.hasPrefix("/direct/"), tab.hasLoadedOnce {
            decisionHandler(.cancel)
            tab.storeRef?.open(.messages, path: url.path)
            return
        }
        if ["http", "https"].contains(url.scheme ?? ""), !isAllowed(url) {
            UIApplication.shared.open(url)
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if isAllowed(url) { webView.load(action.request) } else { UIApplication.shared.open(url) }
        }
        return nil
    }

    // Új oldal: ha előtte sötét Reels-néző volt nyitva, visszaáll a normál háttér.
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        tab?.profileHeader = nil
        tab?.feedMenu = nil
        tab?.topBarSolid = false
        if tab?.isShowingDarkViewer == true { tab?.setDarkBackground(false) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        tab?.host.endRefreshing()
        if webView.url?.absoluteString != "about:blank" { tab?.hasLoadedOnce = true }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error, in: webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handle(error, in: webView)
    }

    private func handle(_ error: Error, in webView: WKWebView) {
        tab?.host.endRefreshing()
        let ns = error as NSError
        // Megszakított betöltés vagy általunk letiltott oldal: nem hiba.
        if ns.code == NSURLErrorCancelled || ns.domain == "WebKitErrorDomain" { return }
        tab?.errorMessage = error.localizedDescription
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "username":
            if let name = body["value"] as? String { tab?.storeRef?.didDiscover(username: name) }
        case "create":
            tab?.storeRef?.openCreate()
        case "feedMenu":
            guard let tab else { return }
            let num = { (key: String) in CGFloat((body[key] as? NSNumber)?.doubleValue ?? 0) }
            let top: CGFloat
            if #available(iOS 26.0, *) { top = tab.webView.obscuredContentInsets.top } else { top = 0 }
            let anchor = CGRect(x: num("x"), y: num("y") + top, width: num("w"), height: num("h"))
            let current = FeedMenuState.Variant(rawValue: body["current"] as? String ?? "") ?? .home
            tab.feedMenu = FeedMenuState(anchor: anchor, current: current)
        case "menu":
            tab?.storeRef?.onMenu?()
        case "accounts":
            tab?.storeRef?.onAccounts?()
        case "viewer":
            tab?.setDarkBackground((body["open"] as? Bool) == true)
        case "page":
            tab?.host.fullBleedTop = (body["page"] as? String) == "home"
            tab?.host.updateObscuredInsets()
        case "topBar":
            tab?.topBarSolid = (body["solid"] as? Bool) == true
        case "notificationsSeen":
            tab?.storeRef?.notificationsSeen()
        case "thread":
            tab?.isInThread = (body["open"] as? Bool) == true
        case "profileHeader":
            tab?.profileHeader = ProfileHeaderState(body["state"])
        case "scroll":
            if (body["dir"] as? String) == "up" { tab?.storeRef?.onScrollUp?() }
        case "avatar":
            if let url = body["value"] as? String { tab?.storeRef?.onAvatar?(url) }
        case "haptic":
            // Kedvelés: határozott koppanás; visszavonás: halkabb.
            if (body["style"] as? String) == "like" {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } else {
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.8)
            }
        case "comments":
            if let tab, let path = body["path"] as? String {
                tab.storeRef?.onComments?(CommentsRequest(path: path, from: tab.kind))
            }
        case "navPush":
            if let href = body["href"] as? String {
                tab?.animatedNavigation(push: true, script: "window.__nrNavGo('\(href)')")
            }
        case "navPop":
            tab?.animatedNavigation(push: false, script: "window.__nrNavBack()")
        case "navReady":
            tab?.navigationReady()
        case "notifState":
            tab?.setSubpageActive(body["on"] as? Bool ?? false)
        case "openTab":
            if let raw = body["tab"] as? String, let kind = AppTab(rawValue: raw), let path = body["path"] as? String {
                tab?.storeRef?.open(kind, path: path)
            }
        default:
            break
        }
    }
}

/// A WKUserContentController erősen tartja a handlert; ez megszakítja a körkörös hivatkozást.
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

/// Célpont-objektum a kézmozdulat-felismerőhöz (a WebTab nem NSObject).
final class GestureTarget: NSObject {
    private let handler: (UIGestureRecognizer) -> Void
    init(_ handler: @escaping (UIGestureRecognizer) -> Void) { self.handler = handler }
    @objc func fire(_ recognizer: UIGestureRecognizer) { handler(recognizer) }
}

/// A webnézet tárolója. Ha a tartalom a lebegő menüsáv mögé nyúlik, a menüsáv által takart
/// sávot (a tároló alsó biztonsági margóját) átadja a WebKitnek, így a lent rögzített elemek
/// és az oldal vége a menüsáv fölött maradnak.
final class WebHostView: UIView {
    weak var webView: WKWebView?


    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        updateObscuredInsets()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateObscuredInsets()
    }

    /// A menüsávnak megmondjuk, melyik nézet görög, hogy görgetéskor össze tudjon menni.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, let webView else { return }
        var responder: UIResponder? = self
        while let current = responder, !(current is UIViewController) { responder = current.next }
        (responder as? UIViewController)?.setContentScrollView(webView.scrollView, for: .bottom)
    }

    /// A takart sáv csak nő, sosem csökken: ha a menüsáv görgetés közben összemegy, nem
    /// méretezzük át a weboldalt (az görgetés közben akadást okozna).
    private var maxBottomInset: CGFloat = 0
    /// Teljes képernyős Reels-néző: lent csak a hozzászólás-sáv takar.
    var viewerMode = false
    /// Beszélgetés nyitva, menüsáv nélkül: lent csak a kezdőképernyő-csík takar.
    var threadMode = false
    /// A Főoldalon az oldal a képernyő tetejéig ér: a fejléc maga takarja a státuszsor mögötti részt.
    var fullBleedTop = false
    static let commentBarHeight: CGFloat = 56

    // MARK: Húzd le a frissítéshez

    private(set) var isRefreshing = false
    private var refreshArmed = false
    private var refreshStarted = Date.distantPast
    /// A weboldal rögzített fejlécének alja (CSS pont), húzáskor kérdezzük le.
    private var webHeaderBottom: CGFloat = 0
    private var measuringHeader = false
    private var measuredThisDrag = false
    /// Natív lebegő fejléc (pl. profil) alja a takart sáv alatt.
    var nativeHeaderBottom: CGFloat = 0
    var onRefresh: (() -> Void)?

    private let refreshHaptic = UIImpactFeedbackGenerator(style: .medium)
    private static let refreshThreshold: CGFloat = 72
    private static let refreshHold: CGFloat = 46

    private lazy var refreshSpinner: UIActivityIndicatorView = {
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = .secondaryLabel
        spinner.hidesWhenStopped = false
        spinner.alpha = 0
        spinner.isUserInteractionEnabled = false
        return spinner
    }()

    private var baseTop: CGFloat {
        guard #available(iOS 26.0, *), let webView else { return 0 }
        return webView.obscuredContentInsets.top
    }

    func scrollDidChange(_ scrollView: UIScrollView) {
        guard let webView, !viewerMode else { if !isRefreshing { hideSpinner() }; return }
        if refreshSpinner.superview !== self { addSubview(refreshSpinner) }
        if subviews.last !== refreshSpinner { bringSubviewToFront(refreshSpinner) }

        // Mennyivel van lejjebb húzva a tartalom a nyugalmi helyzeténél (frissítés közben a
        // tartott rést is beleértve).
        let pull = -scrollView.contentOffset.y - baseTop

        if scrollView.isDragging {
            if !measuredThisDrag, pull > 0 { measureWebHeader(webView) }
        } else {
            measuredThisDrag = false
        }

        if !isRefreshing {
            if scrollView.isDragging {
                if pull >= Self.refreshThreshold, !refreshArmed {
                    refreshArmed = true
                    // Elérte a frissítési küszöböt: jól érezhető koppanás (mint az appban).
                    refreshHaptic.impactOccurred()
                    refreshHaptic.prepare()
                } else if pull > Self.refreshThreshold * 0.4, !refreshArmed {
                    refreshHaptic.prepare()
                } else if pull < Self.refreshThreshold * 0.6 {
                    refreshArmed = false
                }
            } else if refreshArmed {
                beginRefreshing(scrollView)
            }
        }

        if isRefreshing { return }   // frissítés közben a pörgő a rés közepén áll
        let gapTop = baseTop + max(webHeaderBottom, nativeHeaderBottom)
        let visible = pull
        guard visible > 4 else { hideSpinner(); return }
        refreshSpinner.center = CGPoint(x: bounds.midX, y: gapTop + min(visible, Self.refreshHold * 1.6) / 2)
        let progress = min(max((pull - 8) / (Self.refreshThreshold - 8), 0), 1)
        refreshSpinner.alpha = progress
        let scale = 0.6 + 0.4 * progress
        refreshSpinner.transform = CGAffineTransform(scaleX: scale, y: scale)
        if !refreshSpinner.isAnimating { refreshSpinner.startAnimating() }
    }

    private func hideSpinner() {
        guard refreshSpinner.alpha != 0 || refreshSpinner.isAnimating else { return }
        refreshSpinner.alpha = 0
        refreshSpinner.stopAnimating()
    }

    /// A weboldal rögzített (fixed) fejlécének alja: a képernyő tetejétől lefelé haladva addig,
    /// amíg rögzített elemet találunk.
    private func measureWebHeader(_ webView: WKWebView) {
        measuredThisDrag = true
        guard !measuringHeader else { return }
        measuringHeader = true
        let js = """
        (() => { const x = innerWidth / 2; let bottom = 0;
          for (let y = 1; y < 240; y += 4) {
            let e = document.elementFromPoint(x, y), fixed = null;
            while (e && e !== document.documentElement) {
              if (getComputedStyle(e).position === 'fixed') { fixed = e; break; }
              e = e.parentElement;
            }
            if (!fixed) break;
            const r = fixed.getBoundingClientRect();
            if (r.height > 300) break;
            bottom = Math.max(bottom, r.bottom); y = Math.max(y, r.bottom - 3);
          }
          return bottom; })()
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self else { return }
            self.measuringHeader = false
            self.webHeaderBottom = CGFloat((result as? NSNumber)?.doubleValue ?? 0)
        }
    }

    /// Az újratöltés idejére a régi tartalom képe marad látható (mint az appban, ahol a hírfolyam
    /// nem tűnik el frissítéskor): a fejléc képe a helyén, a tartalomé alatta a pörgőnyi réssel.
    /// Az új oldal kész állapotában áttűnéssel cseréljük.
    private var refreshOverlay: UIView?
    private var refreshContentSnapshot: UIView?
    var onRefreshEnded: (() -> Void)?

    private func beginRefreshing(_ scrollView: UIScrollView) {
        refreshArmed = false
        guard let webView else { return }
        isRefreshing = true
        refreshStarted = Date()

        let gapTop = baseTop + max(webHeaderBottom, nativeHeaderBottom)
        let pull = max(-scrollView.contentOffset.y - baseTop, 0)
        let size = webView.bounds.size
        let overlay = UIView(frame: webView.frame)
        overlay.backgroundColor = webView.underPageBackgroundColor ?? .igBackground
        overlay.isUserInteractionEnabled = true   // frissítés közben ne lehessen a régi képre koppintani
        overlay.clipsToBounds = true
        let contentRect = CGRect(x: 0, y: gapTop + pull, width: size.width, height: max(size.height - gapTop - pull, 1))
        if let content = webView.resizableSnapshotView(from: contentRect, afterScreenUpdates: false, withCapInsets: .zero) {
            content.frame = contentRect
            overlay.addSubview(content)
            refreshContentSnapshot = content
        }
        if gapTop > 0, let header = webView.resizableSnapshotView(
            from: CGRect(x: 0, y: 0, width: size.width, height: gapTop), afterScreenUpdates: false, withCapInsets: .zero) {
            header.frame = CGRect(x: 0, y: 0, width: size.width, height: gapTop)
            overlay.addSubview(header)
        }
        insertSubview(overlay, aboveSubview: webView)
        refreshOverlay = overlay
        bringSubviewToFront(refreshSpinner)

        // A tartalom képe a pörgőnyi résig rugózik vissza (a valódi oldal alatta már tölt).
        UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0,
                       options: [.beginFromCurrentState]) {
            self.refreshContentSnapshot?.frame.origin.y = gapTop + Self.refreshHold
            self.refreshSpinner.center.y = gapTop + Self.refreshHold / 2
        }
        onRefresh?()
        // Biztonsági háló: ha a betöltés elakad, ne maradjon örökre a régi kép.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in self?.endRefreshing() }
    }

    func endRefreshing() {
        guard isRefreshing else { return }
        // Legalább egy rövid ideig látszódjon a pörgés, és az Instagram a betöltés után is rajzol
        // még (a hírfolyam JS-ből töltődik): kicsit várunk, mielőtt az új tartalomra váltunk.
        let wait = max(0.7, 1.0 - Date().timeIntervalSince(refreshStarted))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.isRefreshing else { return }
            self.isRefreshing = false
            let overlay = self.refreshOverlay
            self.refreshOverlay = nil
            let gapTop = self.baseTop + max(self.webHeaderBottom, self.nativeHeaderBottom)
            UIView.animate(withDuration: 0.3, delay: 0, options: [.beginFromCurrentState]) {
                self.refreshContentSnapshot?.frame.origin.y = gapTop
                self.refreshSpinner.alpha = 0
                overlay?.alpha = 0
            } completion: { _ in
                overlay?.removeFromSuperview()
                if !self.isRefreshing { self.refreshSpinner.stopAnimating() }
            }
            self.refreshContentSnapshot = nil
            self.onRefreshEnded?()
        }
    }

    func updateObscuredInsets() {
        guard let webView else { return }
        let bottom: CGFloat
        if viewerMode {
            bottom = (window?.safeAreaInsets.bottom ?? 0) + Self.commentBarHeight
        } else if threadMode {
            bottom = window?.safeAreaInsets.bottom ?? 0
        } else {
            // A menüsáv be-/kiúszása közben a margó átmenetileg nagyobb lehet a menüsávnál;
            // ezt levágjuk (különben a weboldal tartósan összemenne és elcsúszna).
            let windowBottom = window?.safeAreaInsets.bottom ?? 0
            let tabBarArea = min(safeAreaInsets.bottom, windowBottom + 60)
            maxBottomInset = min(max(maxBottomInset, tabBarArea), windowBottom + 60)
            bottom = maxBottomInset
        }
        // A tartalom a státuszsor mögé is benyúlik (görgetéskor ott elhalványul, mint az iOS-ben);
        // az oldal rögzített elemei a státuszsor alatt kezdődnek. A teljes képernyős nézőben 0.
        let top = viewerMode || fullBleedTop ? 0 : max(safeAreaInsets.top, window?.safeAreaInsets.top ?? 0)
        if #available(iOS 26.0, *) {
            let insets = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
            if webView.obscuredContentInsets != insets { webView.obscuredContentInsets = insets }
            // A görgetőnézet is tudjon a felső sávról: különben visszarugózáskor a 0-ra (nem a
            // -62-re) állna vissza, és az oldal teteje a státuszsor alá csúszna.
            if webView.scrollView.contentInset.top != top {
                webView.scrollView.contentInset.top = top
            }
        }
        if webView.scrollView.verticalScrollIndicatorInsets.bottom != bottom {
            webView.scrollView.verticalScrollIndicatorInsets.bottom = bottom
        }
    }
}


/// A lebegő profilfejléc adatai (a blocker.js küldi, ha valaki profilján lejjebb görgetsz).
struct ProfileHeaderState: Equatable {
    struct Tab: Equatable, Identifiable {
        let key: String
        let href: String
        let active: Bool
        var id: String { key }

        var title: String {
            switch key {
            case "posts": String(localized: "Posts")
            case "reels": String(localized: "Reels")
            case "reposts": String(localized: "Reposts")
            case "tagged": String(localized: "Tagged")
            default: key
            }
        }

        var icon: String {
            switch key {
            case "posts": "square.grid.3x3"
            case "reels": "play.rectangle"
            case "reposts": "arrow.2.squarepath"
            case "tagged": "person.crop.square"
            default: "square"
            }
        }

        /// Kiválasztott fülön teli ikon (ahol van ilyen változat).
        var activeIcon: String { key == "reposts" ? icon : icon + ".fill" }
    }

    let username: String
    let follow: String?
    let tabs: [Tab]
    /// A fül-kapszulák csak akkor látszanak, amikor a profil fülsora felért.
    let showTabs: Bool
    let verified: Bool
    /// Van-e „···” (Lehetőségek) gomb.
    let more: Bool

    /// Csak ha még nem követed: ilyenkor az app is kiteszi a Követés gombot a fejlécbe.
    var followLabel: String? {
        guard let follow, ["Követem", "Követés", "Follow", "Visszakövetés", "Follow back"].contains(follow) else { return nil }
        return follow
    }

    init?(_ raw: Any?) {
        guard let dict = raw as? [String: Any], let username = dict["username"] as? String,
              let rawTabs = dict["tabs"] as? [[String: Any]] else { return nil }
        self.username = username
        follow = dict["follow"] as? String
        showTabs = (dict["showTabs"] as? Bool) ?? true
        verified = (dict["verified"] as? Bool) == true
        more = (dict["more"] as? Bool) == true
        tabs = rawTabs.compactMap { item in
            guard let key = item["key"] as? String, let href = item["href"] as? String else { return nil }
            return Tab(key: key, href: href, active: (item["active"] as? Bool) == true)
        }
    }
}


extension UIColor {
    /// Az Instagram háttérszíne: világos módban fehér, sötétben #0C1014 (nem tiszta fekete).
    static let igBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 12 / 255, green: 16 / 255, blue: 20 / 255, alpha: 1)
            : .white
    }
}

extension WKWebView {
    /// Eltünteti a billentyűzet fölötti ˄ ˅ ✓ sávot: a WebKit szövegbeviteli nézetének egy
    /// alosztályát hozzuk létre futásidőben, amelynek nincs kiegészítő nézete.
    func hideInputAccessoryBar() {
        guard let content = scrollView.subviews.first(where: {
            NSStringFromClass(type(of: $0)).hasPrefix("WKContent")
        }), let baseClass = object_getClass(content) else { return }
        let name = NSStringFromClass(baseClass) + "_NoReelsNoAccessory"
        var subclass: AnyClass? = NSClassFromString(name)
        if subclass == nil, let created = objc_allocateClassPair(baseClass, name, 0) {
            let selector = #selector(getter: UIResponder.inputAccessoryView)
            let block: @convention(block) (AnyObject) -> AnyObject? = { _ in nil }
            if let method = class_getInstanceMethod(UIResponder.self, selector) {
                class_addMethod(created, selector, imp_implementationWithBlock(block), method_getTypeEncoding(method))
            }
            objc_registerClassPair(created)
            subclass = created
        }
        if let subclass { object_setClass(content, subclass) }
    }
}


/// A Főoldal hírfolyam-választó menüje („Neked”, „Követők”, „Kedvencek”).
struct FeedMenuState: Equatable {
    enum Variant: String, CaseIterable, Identifiable {
        case home, following, favorites
        var id: Self { self }

        var title: LocalizedStringResource {
            switch self {
            case .home: "For you"
            case .following: "Following"
            case .favorites: "Favorites"
            }
        }

        var icon: String {
            switch self {
            case .home: "sparkles"
            case .following: "person.2"
            case .favorites: "star"
            }
        }
    }

    /// A „Neked ˅” gomb helye a webnézetben (pontban).
    let anchor: CGRect
    let current: Variant

    /// Az éppen nem kiválasztott hírfolyamok, mint az appban.
    var options: [Variant] { Variant.allCases.filter { $0 != current } }
}
