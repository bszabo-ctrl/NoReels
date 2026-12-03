import SwiftUI
import Charts

/// A Profil ≡ menüje, az Instagram app „Beállítások és tevékenység” oldalának mintájára:
/// teljes képernyős oldal üveg vissza gombbal, keresővel és csoportos sorokkal. A sorok egy része
/// az Instagram megfelelő oldalát nyitja meg, a NoReels saját beállításai (elrejtés, időkezelés)
/// a természetes helyükön vannak.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    let store: WebViewStore
    let close: () -> Void
    /// Új Instagram-fiók felvétele (a menü bezárásával).
    let addAccount: () -> Void
    /// Az Instagram egy oldalának megnyitása (a Profil fülön), a menü bezárásával.
    let openInstagram: (String) -> Void

    @State private var search = ""
    @State private var confirmLogout = false

    var body: some View {
        @Bindable var model = model

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SearchField(text: $search)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 4)

                    section(L.yourAccount, titles: [L.accountsCenter, L.editProfile]) {
                        if matches(L.accountsCenter) {
                            SettingsRow(icon: "person.crop.circle", title: L.accountsCenter,
                                        subtitle: L.accountsCenterDetail) {
                                openInstagram("/accounts/settings/")
                            }
                        }
                        if matches(L.editProfile) {
                            SettingsRow(icon: "pencil", title: L.editProfile) {
                                openInstagram("/accounts/edit/")
                            }
                        }
                    }

                    section(L.howYouUse,
                            titles: [L.saved, L.archive, L.notifications, L.timeManagement]) {
                        if matches(L.saved), let user = model.username {
                            SettingsRow(icon: "bookmark", title: L.saved) { openInstagram("/\(user)/saved/") }
                        }
                        if matches(L.archive) {
                            SettingsRow(icon: "clock.arrow.circlepath", title: L.archive) {
                                openInstagram("/archive/stories/")
                            }
                        }
                        if matches(L.notifications) {
                            SettingsRow(icon: "bell", title: L.notifications) { openInstagram("/notifications/") }
                        }
                        if matches(L.timeManagement) {
                            NavigationLink(value: SettingsPage.timeManagement) {
                                SettingsRowLabel(icon: "clock", title: L.timeManagement,
                                                 value: model.dailyLimitMinutes > 0 ? String(localized: "\(model.dailyLimitMinutes) min/day") : nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    section(L.appSection, titles: [L.appIcon]) {
                        if matches(L.appIcon) {
                            NavigationLink(value: SettingsPage.appIcon) {
                                SettingsRowLabel(icon: "app.badge", title: L.appIcon,
                                                 preview: AppIconChoice.current.previewName)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    section(L.insightsTools, titles: [L.insights]) {
                        if matches(L.insights) {
                            SettingsRow(icon: "chart.bar", title: L.insights) {
                                openInstagram("/accounts/insights/?timeframe=30")
                            }
                        }
                    }

                    section(L.login, titles: [L.addAccount, L.logOut]) {
                        if matches(L.addAccount) {
                            Button(action: addAccount) {
                                HStack {
                                    Text(L.addAccount)
                                    Spacer()
                                }
                                .font(.system(size: 17))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        if matches(L.logOut) {
                            Button { confirmLogout = true } label: {
                                HStack {
                                    Text(L.logOut)
                                    if let user = model.username {
                                        Text("@\(user)").foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .font(.system(size: 17))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if search.isEmpty {
                        Text("NoReels \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · Your login is stored only on this phone. The app doesn't collect or send any data.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 20)
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Color(uiColor: .igBackground).ignoresSafeArea())
            .navigationTitle("Settings and activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: close) {
                        Image(systemName: "chevron.left")
                    }
                    .tint(.primary)
                    .accessibilityLabel("Back")
                }
            }
            .navigationDestination(for: SettingsPage.self) { page in
                switch page {
                case .timeManagement: TimeManagementView()
                case .appIcon: AppIconView()
                }
            }
        }
        .confirmationDialog("Log out?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Log out", role: .destructive) {
                model.logOutCurrent(store: store)
                close()
            }
        } message: {
            Text("This account's login data will be removed from this phone.")
        }
    }

    private func matches(_ title: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty || title.localizedCaseInsensitiveContains(query)
    }

    /// Egy csoport: szürke fejléc, sorok, alatta vastag elválasztó sáv (mint az appban).
    /// Kereséskor csak akkor látszik, ha van benne találat.
    @ViewBuilder
    private func section<Content: View>(_ header: String, titles: [String],
                                        @ViewBuilder content: () -> Content) -> some View {
        if titles.contains(where: matches) {
            VStack(alignment: .leading, spacing: 0) {
                Text(header)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                content()
                Rectangle()
                    .fill(Color(uiColor: .secondarySystemBackground))
                    .frame(height: 6)
                    .padding(.top, 8)
            }
        }
    }
}

/// A menü sorainak és csoportjainak szövegei (lokalizálva; a keresés is ezekben keres).
private enum L {
    static var yourAccount: String { String(localized: "Your account") }
    static var accountsCenter: String { String(localized: "Accounts Center") }
    static var accountsCenterDetail: String { String(localized: "Password, security, personal details, ad preferences") }
    static var editProfile: String { String(localized: "Edit profile") }
    static var howYouUse: String { String(localized: "How you use Instagram") }
    static var saved: String { String(localized: "Saved") }
    static var archive: String { String(localized: "Archive") }
    static var notifications: String { String(localized: "Notifications") }
    static var timeManagement: String { String(localized: "Time management") }
    static var insightsTools: String { String(localized: "Your insights and tools") }
    static var insights: String { String(localized: "Insights") }
    static var login: String { String(localized: "Login") }
    static var logOut: String { String(localized: "Log out") }
    static var addAccount: String { String(localized: "Add account") }
    static var appSection: String { String(localized: "NoReels app") }
    static var appIcon: String { String(localized: "App icon") }
}

enum SettingsPage: Hashable {
    case timeManagement
    case appIcon
}

/// Keresőmező a menü tetején (lekerekített, szürke háttérrel, mint az appban).
private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search", text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 17))
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Egy menüsor tartalma: ikon, cím (és alcím), jobbra érték és ›.
private struct SettingsRowLabel: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    /// Jobbra egy kis ikonkép (az Alkalmazásikon sorban a választott ikon).
    var preview: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 21))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            if let value {
                Text(value).font(.system(size: 15)).foregroundStyle(.secondary)
            }
            if let preview {
                AppIconPreview(name: preview, size: 30)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

private struct SettingsRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SettingsRowLabel(icon: icon, title: title, subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }
}

/// Időkezelés: napi limit, mai használat és az elmúlt 7 nap.
private struct TimeManagementView: View {
    @Environment(AppModel.self) private var model
    private let limitOptions = [10, 15, 20, 30, 45, 60, 90]

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                Picker(selection: $model.dailyLimitMinutes) {
                    Text("None").tag(0)
                    ForEach(limitOptions, id: \.self) { Text("\($0) min").tag($0) }
                } label: {
                    Label("Daily limit", systemImage: "hourglass")
                }
                LabeledContent("Today so far", value: Self.format(seconds: model.todaySeconds))
            } footer: {
                Text("Time on the Home, Search and Profile tabs counts toward the limit. Messages don't count.")
            }

            Section("Last 7 days") {
                UsageChart(days: model.lastDays(7), limitMinutes: model.dailyLimitMinutes)
                    .frame(height: 170)
                    .padding(.vertical, 8)
            }
        }
        .tint(.blue)
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .igBackground).ignoresSafeArea())
        .navigationTitle("Time management")
        .navigationBarTitleDisplayMode(.inline)
    }

    static func format(seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes < 60 ? String(localized: "\(minutes) min") : String(localized: "\(minutes / 60) h \(minutes % 60) min")
    }
}

private struct UsageChart: View {
    let days: [DayUsage]
    let limitMinutes: Int

    var body: some View {
        Chart {
            ForEach(days) { day in
                BarMark(
                    x: .value("Nap", day.date, unit: .day),
                    y: .value("Perc", day.minutes)
                )
                .foregroundStyle(limitMinutes > 0 && day.minutes > Double(limitMinutes)
                                 ? Color.orange : Color.accentColor)
                .cornerRadius(4)
            }
            if limitMinutes > 0 {
                RuleMark(y: .value("Limit", limitMinutes))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
                    .annotation(position: .top, alignment: .leading) {
                        Text("limit").font(.caption2).foregroundStyle(.secondary)
                    }
            }
        }
        .chartYScale(domain: 0...max(10, Double(limitMinutes) * 1.2, (days.map(\.minutes).max() ?? 0) * 1.1))
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel { if let m = value.as(Double.self) { Text("\(Int(m))m") } }
            }
        }
    }
}
