import SwiftUI
import Combine

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    let store: WebViewStore

    @State private var selection: AppTab = .home
    @State private var showSettings = false
    @State private var showCreate = false
    @State private var comments: CommentsRequest?
    @State private var showAccounts = false
    @State private var lastProfileTap = Date.distantPast
    @State private var accountSwitchFeedback = 0
    /// „Átváltva erre: …” felirat felül, fiókváltás után (mint az Instagram appban).
    @State private var switchToast: String?
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// Az aktív fülre újra koppintva felgörget / visszaugrik a fül elejére.
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { selection },
            set: { newValue in
                // A Profil fülre gyorsan kétszer koppintva: átváltás a másik bejelentkezett
                // fiókra (mint az Instagram appban).
                if newValue == .profile {
                    let now = Date()
                    let isDoubleTap = now.timeIntervalSince(lastProfileTap) < 0.4
                    lastProfileTap = now
                    if isDoubleTap, let next = model.nextLoggedInAccount {
                        lastProfileTap = .distantPast
                        selection = .profile
                        switchAccount(to: next.id)
                        return
                    }
                }
                if newValue == selection { store.tab(newValue).goRoot() }
                selection = newValue
            }
        )
    }

    /// A ≡ menü jobbról beúszó oldalának húzása (bal szélről jobbra húzva bezárható).
    @State private var settingsDrag: CGFloat = 0

    var body: some View {
        ZStack {
            tabs
                // Fiókváltáskor a fülek (és a webnézetek) az új fiókkal jönnek létre újra.
                .id(model.currentAccountID)
            // Nincs bejelentkezett fiók: a NoReels nyitóképernyője (a fülek mögötte töltenek).
            if model.username == nil {
                WelcomeView(store: store, canSwitchAccount: model.accounts.count > 1) {
                    showAccounts = true
                }
                .id(model.currentAccountID)
                .transition(.opacity)
                .zIndex(2)
            }
            // A Profil ≡ menüje: teljes képernyős oldal, jobbról beúszva (mint az appban).
            if showSettings {
                SettingsView(store: store, close: closeSettings, addAccount: {
                    closeSettings()
                    selection = .home
                    model.addAccount(store: store)
                }, openInstagram: { path in
                    closeSettings()
                    selection = .profile
                    store.tab(.profile).load(path: path)
                })
                .tint(Color.accentColor)
                .offset(x: settingsDrag)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 10)
                        .onChanged { value in
                            guard value.startLocation.x < 30 else { return }
                            settingsDrag = max(0, value.translation.width)
                        }
                        .onEnded { value in
                            guard value.startLocation.x < 30 else { return }
                            if value.translation.width > 120 || value.predictedEndTranslation.width > 240 {
                                closeSettings()
                            } else {
                                withAnimation(.smooth(duration: 0.25)) { settingsDrag = 0 }
                            }
                        }
                )
                .transition(.move(edge: .trailing))
                .zIndex(1)
            }
        }
        .animation(.smooth(duration: 0.3), value: showSettings)
        .animation(.smooth(duration: 0.35), value: model.username == nil)
        .sensoryFeedback(.impact, trigger: accountSwitchFeedback)
        .overlay(alignment: .top) {
            if let name = switchToast {
                AccountSwitchToast(username: name)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(3)
            }
        }
        .sheet(isPresented: $showAccounts) {
            AccountSwitcherSheet(
                select: { id in
                    // A lap bezárása után váltson (különben a lap is a pillanatképre kerülne).
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { switchAccount(to: id) }
                },
                add: {
                    closeSettings()
                    selection = .home
                    model.addAccount(store: store)
                })
        }
        .onAppear { store.onAccounts = { showAccounts = true } }
    }

    /// Fiókváltás az appbeli átmenettel: a régi képernyő balra kicsúszik, az új jobbról érkezik,
    /// felül rövid ideig a „Átváltva erre: …” felirat látszik.
    private func switchAccount(to id: UUID) {
        guard id != model.currentAccountID else { return }
        AccountSwitchTransition.run {
            model.switchAccount(to: id, store: store)
        }
        accountSwitchFeedback += 1
        let name = model.username
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { switchToast = name }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            guard switchToast == name else { return }
            withAnimation(.easeOut(duration: 0.25)) { switchToast = nil }
        }
    }

    private func closeSettings() {
        withAnimation(.smooth(duration: 0.3)) { showSettings = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { settingsDrag = 0 }
    }

    private var tabs: some View {
        TabView(selection: tabSelection) {
            ForEach(AppTab.allCases) { tab in
                content(for: tab)
                    .tabItem { tabIcon(for: tab) }
                    .tag(tab)
            }
        }
        // Mint az Instagramban: a kiválasztott fül ikonja fekete (sötét módban fehér), nem színes.
        .tint(.primary)
        .sensoryFeedback(.selection, trigger: selection)
        .modifier(KeepTabBarExpanded())
        .onAppear {
            store.onOpenTab = { tab in selection = tab }
            store.onUsername = { name in model.didLogIn(as: name) }
            store.onAvatar = { url in model.updateAvatar(from: url) }
            store.onMenu = { showSettings = true }
            store.onCreate = { showCreate = true }
            store.onComments = { request in comments = request }
            #if DEBUG
            DebugConsole.start(store: store)
            #endif
        }
        // A „+” gomb: az app saját „Új bejegyzés” képernyője (mint az Instagram appban).
        .fullScreenCover(isPresented: $showCreate) {
            CreatePostView(store: store)
        }
        // Hozzászólások: alulról felúszó lap a bejegyzés fölött, mint az Instagram appban.
        .sheet(item: $comments) { request in
            CommentsSheet(request: request, store: store) { path in
                comments = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { store.open(request.from, path: path) }
            }
        }
        .onChange(of: model.config) { _, config in store.apply(config) }
        .onChange(of: model.username) { _, name in store.setUsername(name) }
        .onReceive(ticker) { _ in
            guard scenePhase == .active, selection.countsTowardLimit, !model.isOverLimit else { return }
            model.addUsage(seconds: 1)
        }
    }

    /// Csak ikon, felirat nélkül (mint az Instagramban). A Profil fülön a saját profilkép.
    @ViewBuilder
    private func tabIcon(for tab: AppTab) -> some View {
        let isSelected = selection == tab
        if tab == .profile, let data = model.avatarData,
           let avatar = UIImage(data: data)?.circularTabIcon(ring: isSelected) {
            Image(uiImage: avatar)
                .accessibilityLabel(Text(tab.title))
        } else {
            // Mint az Instagramban: a kiválasztott fül ikonja teli, a többi vékony körvonalas.
            // UIImage-ként adjuk át, mert a SwiftUI fülsáv magától mindent telire váltana.
            let name = isSelected ? tab.selectedIcon : tab.icon
            let config = UIImage.SymbolConfiguration(weight: isSelected ? .semibold : .regular)
            if let symbol = UIImage(systemName: name, withConfiguration: config) {
                Image(uiImage: symbol.withRenderingMode(.alwaysTemplate))
                    .accessibilityLabel(Text(tab.title))
            } else {
                Image(systemName: name)
                    .accessibilityLabel(Text(tab.title))
            }
        }
    }

    @ViewBuilder
    private func content(for tab: AppTab) -> some View {
        switch tab {
        case .profile where model.username == nil:
            ContentUnavailableView {
                Label("Profile", systemImage: "person.crop.circle")
            } description: {
                Text("Log in on the Home tab and your profile will appear here.")
            } actions: {
                Button("Go to Home") { selection = .home }
                    .buttonStyle(.borderedProminent)
                    // Az Instagram kékje (az alap kiemelő szín sötét módban fehér, a felirat nem látszana).
                    .tint(Color(red: 74 / 255, green: 93 / 255, blue: 249 / 255))
                    .foregroundStyle(.white)
                if model.accounts.count > 1 {
                    Button("Switch account") { showAccounts = true }
                }
            }
            .tint(Color.accentColor)

        default:
            WebTabView(tab: store.tab(tab))
                .overlay {
                    if tab.countsTowardLimit, model.isOverLimit {
                        LimitReachedView(
                            limitMinutes: model.dailyLimitMinutes,
                            openMessages: { selection = .messages },
                            grantBonus: { model.grantBonus(minutes: 5) }
                        )
                        .transition(.opacity)
                    }
                }
                .animation(.default, value: model.isOverLimit)
        }
    }
}

/// Egy webes fül: a WKWebView, fölötte natív töltésjelző és hibaképernyő.
struct WebTabView: View {
    @Environment(AppModel.self) private var model
    let tab: WebTab

    var body: some View {
        WebViewContainer(host: tab.host)
            .modifier(ExtendUnderTabBar(fullScreen: tab.isShowingDarkViewer))
            // A státuszsor mögé görgetett tartalom lágyan elhalványul (mint az iOS 26-os appokban).
            .overlay(alignment: .top) {
                if !tab.isShowingDarkViewer { StatusBarFade(solid: tab.topBarSolid) }
            }
            .overlay {
                if let error = tab.errorMessage {
                    ContentUnavailableView {
                        Label("Couldn't load", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Try Again") { tab.retry() }
                            .buttonStyle(.borderedProminent)
                    }
                    .background(Color(uiColor: .igBackground))
                } else if !tab.hasLoadedOnce {
                    ZStack {
                        Color(uiColor: .igBackground)
                        ProgressView()
                            .controlSize(.large)
                    }
                }
            }
            .overlay(alignment: .top) {
                if let header = tab.profileHeader, !tab.isShowingDarkViewer {
                    ProfileGlassHeader(header: header,
                                       back: { tab.profileBack() },
                                       follow: { tab.profileFollow() },
                                       more: { tab.profileMore() },
                                       select: { tab.profileSelectTab($0.href) })
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.easeOut(duration: 0.2), value: tab.profileHeader)
            .overlay {
                if let menu = tab.feedMenu {
                    FeedMenuOverlay(menu: menu,
                                    select: { tab.selectFeed($0) },
                                    dismiss: { tab.feedMenu = nil })
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: tab.feedMenu)
            .overlay(alignment: .bottom) {
                if tab.isShowingDarkViewer {
                    ReelCommentBar { tab.openComments() }
                        .transition(.opacity)
                }
            }
            .onAppear { tab.loadIfNeeded() }
            // Teljes képernyős Reels-néző, mint az Instagram appban: a videó a státuszsor mögé is
            // benyúlik (világos ikonokkal), a menüsáv helyén hozzászólás-sáv van.
            .background {
                (tab.isShowingDarkViewer ? Color.reelViewerBackground : Color(uiColor: .igBackground))
                    .ignoresSafeArea()
            }
            // Kijelentkezve (a bejelentkező képernyőn) nincs menüsáv, mint az appban.
            .toolbar(tab.isShowingDarkViewer || tab.isInThread || model.username == nil ? .hidden : .visible, for: .tabBar)
            .preferredColorScheme(tab.isShowingDarkViewer ? .dark : nil)
            .animation(.easeInOut(duration: 0.2), value: tab.isShowingDarkViewer)
    }
}

/// iOS 26-tól a weboldal a lebegő menüsáv mögött is folytatódik (mint az Instagramban), nincs
/// fehér sáv alatta. A WKWebView `obscuredContentInsets` gondoskodik róla, hogy a lent rögzített
/// elemek (pl. az üzenetíró mező) a menüsáv fölött maradjanak.
/// A menüsáv görgetéskor sem zsugorodik össze: mindig teljes méretű marad (mint az Instagram appban).
private struct KeepTabBarExpanded: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.never)
        } else {
            content
        }
    }
}

private struct ExtendUnderTabBar: ViewModifier {
    /// Teljes képernyős néző: felül a státuszsor mögé is kiterjed.
    var fullScreen = false

    func body(content: Content) -> some View {
        if fullScreen {
            content.ignoresSafeArea(.container, edges: .all)
        } else if #available(iOS 26.0, *) {
            // A webnézet a státuszsor mögé is kiterjed; a takart sávokat az obscuredContentInsets adja át.
            content.ignoresSafeArea(.container, edges: .all)
        } else {
            content
        }
    }
}

extension Color {
    static let reelViewerBackground = Color(red: 12 / 255, green: 16 / 255, blue: 20 / 255)
}

/// A Reels-néző alján, mint az Instagram appban: "Hozzászólás írása…" mező.
/// Koppintásra az Instagram hozzászólás-panelje nyílik meg.
private struct ReelCommentBar: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Add a comment…")
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .frame(height: 44)
                .background(Capsule().fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .frame(height: WebHostView.commentBarHeight)
        .frame(maxWidth: .infinity)
        .background(Color.reelViewerBackground.ignoresSafeArea(edges: .bottom))
    }
}

/// A fülhöz tartozó, állandó tároló beágyazása SwiftUI-ba.
/// A webnézet sosem kerül át másik szülőbe frissítéskor: ha érintés közben áthelyeződne,
/// a UIKit gesztuskezelője összeomlik.
struct WebViewContainer: UIViewRepresentable {
    let host: UIView

    func makeUIView(context: Context) -> UIView { host }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Akkor jelenik meg, ha elfogyott a napi görgetési idő.
struct LimitReachedView: View {
    let limitMinutes: Int
    let openMessages: () -> Void
    let grantBonus: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "hourglass.bottomhalf.filled")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.secondary)
            VStack(spacing: 8) {
                Text("That's it for today")
                    .font(.title.bold())
                Text("You've reached your daily limit of \(limitMinutes) minutes. Your messages are still available.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 12) {
                Button(action: openMessages) {
                    Label("Open Messages", systemImage: "paperplane")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button("5 More Minutes", action: grantBonus)
                    .buttonStyle(.bordered)
            }
            .controlSize(.large)
            .tint(Color.accentColor)
            .padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
    }
}

extension UIImage {
    /// Kerek, 28 pontos profilkép a fülsávba, eredeti színekkel (nem sablonként színezve).
    /// `ring`: kiválasztott állapotban vékony gyűrű a kép körül (mint az Instagramban).
    func circularTabIcon(size: CGFloat = 28, ring: Bool = false) -> UIImage {
        let outer = CGRect(x: 0, y: 0, width: size, height: size)
        let rect = ring ? outer.insetBy(dx: 3, dy: 3) : outer
        let image = UIGraphicsImageRenderer(size: outer.size).image { _ in
            if ring {
                UIColor.label.setStroke()
                let path = UIBezierPath(ovalIn: outer.insetBy(dx: 0.75, dy: 0.75))
                path.lineWidth = 1.5
                path.stroke()
            }
            UIBezierPath(ovalIn: rect).addClip()
            let scale = max(rect.width / self.size.width, rect.height / self.size.height)
            let drawSize = CGSize(width: self.size.width * scale, height: self.size.height * scale)
            draw(in: CGRect(x: rect.midX - drawSize.width / 2, y: rect.midY - drawSize.height / 2,
                            width: drawSize.width, height: drawSize.height))
        }
        return image.withRenderingMode(.alwaysOriginal)
    }
}


/// Valaki profilja lejjebb görgetve, mint az Instagram appban (iOS 26): lebegő üveg gombok a
/// tartalom fölött. Felül vissza · felhasználónév · Követés, alatta a fülek kapszulákban.
private struct ProfileGlassHeader: View {
    let header: ProfileHeaderState
    let back: () -> Void
    let follow: () -> Void
    let more: () -> Void
    let select: (ProfileHeaderState.Tab) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .glass(in: Circle())
                .accessibilityLabel("Back")

                HStack(spacing: 4) {
                    Text(header.username)
                        .font(.system(size: 18, weight: .bold))
                        .lineLimit(1)
                    if header.verified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white, Color(red: 0, green: 149 / 255, blue: 246 / 255))
                    }
                }
                .padding(.leading, 4)

                Spacer(minLength: 8)

                if let label = header.followLabel {
                    Button(action: follow) {
                        Text(label)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 18)
                            .frame(height: 40)
                    }
                    .buttonStyle(.plain)
                    .glass(in: Capsule())
                }

                if header.more {
                    Button(action: more) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .glass(in: Circle())
                    .accessibilityLabel("Options")
                }
            }
            .padding(.horizontal, 12)

            if header.showTabs {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(header.tabs) { tab in
                        Button { select(tab) } label: {
                            Label(tab.title, systemImage: tab.active ? tab.activeIcon : tab.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(tab.active ? Color(uiColor: .systemBackground) : .primary)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background {
                                    if tab.active { Capsule().fill(Color.primary.opacity(0.85)) }
                                }
                        }
                        .buttonStyle(.plain)
                        .glass(in: Capsule())
                    }
                }
                .padding(.horizontal, 12)
            }
            .transition(.opacity)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 10)
        // A fejléc mögött a tartalom elhalványul (a státuszsortól lefelé), így a gombok és a név olvashatók.
        .background {
            let base = Color(uiColor: .igBackground)
            LinearGradient(stops: [
                .init(color: base, location: 0),
                .init(color: base, location: 0.7),
                .init(color: base.opacity(0), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .padding(.bottom, -36)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.2), value: header.showTabs)
    }
}

private extension View {
    /// iOS 26: valódi "liquid glass"; korábban elmosott anyag.
    @ViewBuilder
    func glass<S: Shape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }
}

/// Sáv a státuszsor mögött: a háttérszínből átlátszóba fut, így a mögé görgetett tartalom
/// (képek, ikonok) nem ütközik élesen az órával és az akkumulátorral.
/// Ha az Instagram rögzített fejléce látszik (`solid`), a sáv tömör, és pontosan a fejléc tetejéig
/// ér, így a fejléc és a státuszsor egy egységnek látszik (mint az appban).
private struct StatusBarFade: View {
    var solid = false

    var body: some View {
        let top = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.top }
            .first ?? 47
        let base = Color(uiColor: .igBackground)
        ZStack(alignment: .top) {
            LinearGradient(stops: [
                .init(color: base.opacity(0.92), location: 0),
                .init(color: base.opacity(0.75), location: 0.55),
                .init(color: base.opacity(0), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: top + 14)
            .opacity(solid ? 0 : 1)

            base
                .frame(height: top)
                .opacity(solid ? 1 : 0)
        }
        .animation(.easeOut(duration: 0.2), value: solid)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
}


/// A Főoldal „Neked ˅” menüje, mint az Instagram appban: üveghatású lekerekített panel a cím
/// alatt, soronként ikon + felirat. Bárhova máshova koppintva bezárul.
private struct FeedMenuOverlay: View {
    let menu: FeedMenuState
    let select: (FeedMenuState.Variant) -> Void
    let dismiss: () -> Void
    @State private var shown = false

    var body: some View {
        GeometryReader { _ in
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: dismiss)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(menu.options) { option in
                        Button { select(option) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: option.icon)
                                    .font(.system(size: 19, weight: .regular))
                                    .frame(width: 24)
                                Text(option.title)
                                    .font(.system(size: 17))
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 18)
                            .frame(height: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
                .frame(width: 172)
                .feedMenuGlass()
                .scaleEffect(shown ? 1 : 0.5, anchor: .top)
                .opacity(shown ? 1 : 0)
                .position(x: menu.anchor.midX, y: menu.anchor.maxY + 12 + menuHeight / 2)
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) { shown = true } }
        .transition(.opacity)
    }

    private var menuHeight: CGFloat { CGFloat(menu.options.count) * 50 + 12 }
}

private extension View {
    @ViewBuilder
    func feedMenuGlass() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        } else {
            background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
}
