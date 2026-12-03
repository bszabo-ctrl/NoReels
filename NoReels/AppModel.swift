import Foundation
import Observation

/// Az app fülei: mind az Instagram egy-egy részét mutatják. A sorrend az Instagram alsó
/// sávját követi, a Reels nélkül (Főoldal · Üzenetek · Keresés · Profil). A saját
/// beállításaink a Profil ≡ menüjéből nyílnak.
enum AppTab: String, CaseIterable, Identifiable {
    case home, messages, search, profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: String(localized: "Home")
        case .search: String(localized: "Search")
        case .messages: String(localized: "Messages")
        case .profile: String(localized: "Profile")
        }
    }

    /// Vékony, körvonalas ikon (nem kiválasztott fül).
    var icon: String {
        switch self {
        case .home: "house"
        case .search: "magnifyingglass"
        case .messages: "paperplane"
        case .profile: "person.crop.circle"
        }
    }

    /// Teli ikon (kiválasztott fül). A nagyítónak nincs teli változata: vastagabb vonallal jelenik meg.
    var selectedIcon: String {
        switch self {
        case .home: "house.fill"
        case .search: "magnifyingglass"
        case .messages: "paperplane.fill"
        case .profile: "person.crop.circle.fill"
        }
    }

    /// Ezekre vonatkozik a napi limit (az üzenetekre nem).
    var countsTowardLimit: Bool { self == .home || self == .search || self == .profile }
}

/// Amit a blocker.js-nek átadunk.
struct BlockerConfig: Equatable, Codable {
    var hideReels: Bool
    var hideExplore: Bool
}

/// Egy Instagram-fiók az appban. Az első (régi) fiók a WebKit alapértelmezett adattárát
/// használja, a később felvettek saját, azonosító szerinti adattárat.
struct Account: Codable, Identifiable, Equatable {
    let id: UUID
    let usesDefaultStore: Bool
    var username: String?
    var avatarData: Data?
}

struct DayUsage: Identifiable {
    let date: Date
    let minutes: Double
    var id: Date { date }
}

/// Beállítások és használati statisztika, UserDefaults-ban tárolva.
@Observable
final class AppModel {
    @ObservationIgnored private let defaults = UserDefaults.standard

    /// A Reels és a Felfedezés mindig rejtve van (nem beállítható).
    let hideReels = true
    let hideExplore = true
    var dailyLimitMinutes: Int { didSet { defaults.set(dailyLimitMinutes, forKey: "dailyLimitMinutes") } }
    /// A bejelentkezett fiókok (mindegyiknek saját webes adattára, így egyszerre több fiók is
    /// be lehet jelentkezve, mint az Instagram appban).
    private(set) var accounts: [Account] { didSet { saveAccounts() } }
    private(set) var currentAccountID: UUID { didSet { defaults.set(currentAccountID.uuidString, forKey: "currentAccount") } }
    /// Az aktuális fiók felhasználóneve (nil = még nincs bejelentkezve).
    var username: String? {
        didSet {
            defaults.set(username, forKey: "username")
            updateCurrent { $0.username = username }
        }
    }
    /// A profilkép (a Profil fül ikonjához), helyben tárolva, hogy induláskor azonnal látszódjon.
    var avatarData: Data? {
        didSet {
            defaults.set(avatarData, forKey: "avatarData")
            updateCurrent { $0.avatarData = avatarData }
        }
    }
    @ObservationIgnored private var avatarURL: String?

    var currentAccount: Account { accounts.first { $0.id == currentAccountID } ?? accounts[0] }

    /// nap ("2026-12-01") -> másodperc
    private(set) var usage: [String: Int] { didSet { defaults.set(usage, forKey: "usage") } }
    /// nap -> ma adott plusz percek
    private(set) var bonus: [String: Int] { didSet { defaults.set(bonus, forKey: "bonus") } }

    init() {
        defaults.register(defaults: ["dailyLimitMinutes": 0])
        // Korábbi verziók kapcsolói: már nincsenek, a tárolt értékük se maradjon meg.
        defaults.removeObject(forKey: "hideReels")
        defaults.removeObject(forKey: "hideExplore")
        dailyLimitMinutes = defaults.integer(forKey: "dailyLimitMinutes")
        // Fiókok; az első indításkor (vagy korábbi verzióból) a meglévő bejelentkezés lesz az első
        // fiók, ami a WebKit alapértelmezett adattárát használja.
        var saved = (defaults.data(forKey: "accounts")).flatMap { try? JSONDecoder().decode([Account].self, from: $0) } ?? []
        if saved.isEmpty {
            saved = [Account(id: UUID(), usesDefaultStore: true,
                             username: defaults.string(forKey: "username"),
                             avatarData: defaults.data(forKey: "avatarData"))]
        }
        accounts = saved
        let current = defaults.string(forKey: "currentAccount").flatMap(UUID.init(uuidString:))
            .flatMap { id in saved.first { $0.id == id }?.id } ?? saved[0].id
        currentAccountID = current
        let account = saved.first { $0.id == current } ?? saved[0]
        username = account.username
        avatarData = account.avatarData
        usage = defaults.dictionary(forKey: "usage") as? [String: Int] ?? [:]
        bonus = defaults.dictionary(forKey: "bonus") as? [String: Int] ?? [:]
        saveAccounts()
        defaults.set(currentAccountID.uuidString, forKey: "currentAccount")
    }

    var config: BlockerConfig { BlockerConfig(hideReels: hideReels, hideExplore: hideExplore) }

    // MARK: Fiókok

    private func updateCurrent(_ change: (inout Account) -> Void) {
        guard let index = accounts.firstIndex(where: { $0.id == currentAccountID }) else { return }
        var account = accounts[index]
        change(&account)
        if account != accounts[index] { accounts[index] = account }
    }

    private func saveAccounts() {
        if let data = try? JSONEncoder().encode(accounts) { defaults.set(data, forKey: "accounts") }
    }

    /// Átváltás egy másik (már felvett) fiókra: a neve és a profilképe lesz az aktuális.
    func select(_ id: UUID) {
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        currentAccountID = id
        avatarURL = nil
        username = account.username
        avatarData = account.avatarData
    }

    /// Új, üres fiók (saját adattárral); utána az Instagram bejelentkező oldala jelenik meg.
    @discardableResult
    func addAccount() -> Account {
        let account = Account(id: UUID(), usesDefaultStore: false, username: nil, avatarData: nil)
        accounts.append(account)
        return account
    }

    func removeAccount(_ id: UUID) {
        accounts.removeAll { $0.id == id }
    }

    /// Az aktuálison kívül egy másik fiók, ugyanezzel a névvel (pl. ugyanabba a fiókba léptél be újra).
    func duplicate(of name: String) -> Account? {
        accounts.first { $0.id != currentAccountID && $0.username?.lowercased() == name.lowercased() }
    }

    /// A webes oldalon talált profilkép letöltése (csak az Instagram képszervereiről).
    func updateAvatar(from urlString: String) {
        guard urlString != avatarURL, let url = URL(string: urlString), url.scheme == "https",
              let host = url.host, host.hasSuffix("cdninstagram.com") || host.hasSuffix("fbcdn.net") else { return }
        avatarURL = urlString
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, !data.isEmpty else { return }
            DispatchQueue.main.async { self?.avatarData = data }
        }.resume()
    }

    // MARK: Napi limit

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func key(_ date: Date) -> String { dayFormatter.string(from: date) }

    var todaySeconds: Int { usage[Self.key(.now)] ?? 0 }

    var todayAllowanceSeconds: Int { (dailyLimitMinutes + (bonus[Self.key(.now)] ?? 0)) * 60 }

    var isOverLimit: Bool { dailyLimitMinutes > 0 && todaySeconds >= todayAllowanceSeconds }

    func addUsage(seconds: Int) {
        usage[Self.key(.now), default: 0] += seconds
        if usage.count > 40 {
            for old in usage.keys.sorted().prefix(usage.count - 31) { usage[old] = nil }
            bonus = bonus.filter { usage[$0.key] != nil }
        }
    }

    func grantBonus(minutes: Int) {
        bonus[Self.key(.now), default: 0] += minutes
    }

    func lastDays(_ count: Int) -> [DayUsage] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return (0..<count).reversed().compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return DayUsage(date: day, minutes: Double(usage[Self.key(day)] ?? 0) / 60)
        }
    }
}
