import SwiftUI

// MARK: Fiókműveletek (a modell és a webnézetek együtt)

extension AppModel {
    /// Átváltás egy másik fiókra: a fülek újra létrejönnek a fiók saját adattárával.
    func switchAccount(to id: UUID, store: WebViewStore) {
        guard id != currentAccountID, let target = accounts.first(where: { $0.id == id }) else { return }
        let previous = currentAccount
        store.switchTo(target)
        select(id)
        // Egy félbehagyott (be nem jelentkezett) fiók nem marad a listában.
        if previous.username == nil {
            removeAccount(previous.id)
            WebViewStore.removeData(of: previous)
        }
    }

    /// A listában az aktuális utáni következő bejelentkezett fiók (körbe), a dupla koppintásos váltáshoz.
    var nextLoggedInAccount: Account? {
        guard let index = accounts.firstIndex(where: { $0.id == currentAccountID }) else { return nil }
        let rotated = accounts[(index + 1)...] + accounts[..<index]
        return rotated.first { $0.username != nil }
    }

    /// Új fiók felvétele: üres adattárral indul, a Főoldalon az Instagram bejelentkezése jelenik meg.
    func addAccount(store: WebViewStore) {
        let account = addAccount()
        switchAccount(to: account.id, store: store)
    }

    /// Bejelentkezés után: ha ugyanez a fiók már szerepelt (másik adattárral), a régi bejegyzés megszűnik.
    func didLogIn(as name: String) {
        if let old = duplicate(of: name) {
            removeAccount(old.id)
            WebViewStore.removeData(of: old)
        }
        username = name
    }

    /// Kijelentkezés az aktuális fiókból. Ha van másik fiók, arra vált; ha nincs, a bejelentkező
    /// oldal jelenik meg.
    func logOutCurrent(store: WebViewStore) {
        let current = currentAccount
        if let other = accounts.first(where: { $0.id != current.id && $0.username != nil }) {
            // Előbb átváltunk (a webnézetek elengedik az adattárat), utána töröljük.
            store.switchTo(other)
            select(other.id)
            removeAccount(current.id)
            WebViewStore.removeData(of: current)
        } else {
            username = nil
            avatarData = nil
            store.clearAllData()
        }
    }
}

// MARK: Fiókváltó lap

/// A profil fejlécében a felhasználónévre koppintva felúszó lap (mint az Instagram appban):
/// a fiókok listája, a jelenlegi kipipálva, alatta „Instagram-fiók hozzáadása”.
struct AccountSwitcherSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let select: (UUID) -> Void
    let add: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.accounts) { account in
                Button {
                    dismiss()
                    select(account.id)
                } label: {
                    HStack(spacing: 14) {
                        AccountAvatar(data: account.avatarData)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.username ?? String(localized: "Not logged in"))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.primary)
                        }
                        Spacer()
                        if account.id == model.currentAccountID {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 24))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor)
                        } else {
                            Image(systemName: "circle")
                                .font(.system(size: 24, weight: .light))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Button {
                dismiss()
                add()
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .regular))
                        .frame(width: 56, height: 56)
                        .overlay(Circle().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1))
                    Text("Add Instagram account")
                        .font(.system(size: 16))
                    Spacer()
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 28)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .top)
        .presentationDetents([.height(CGFloat(model.accounts.count + 1) * 72 + 44)])
        .presentationDragIndicator(.visible)
    }
}

private struct AccountAvatar: View {
    let data: Data?

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(Circle())
    }
}

// MARK: Fiókváltás átmenete és felirata

/// A teljes képernyőről pillanatkép készül, ez balra kicsúszik, közben az új fiók képernyője
/// jobbról becsúszik (mint az Instagram appban dupla koppintásos váltáskor).
@MainActor
enum AccountSwitchTransition {
    static func run(_ change: () -> Void) {
        guard let window = UIApplication.shared.connectedScenes
                .compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
              let root = window.rootViewController?.view,
              let snapshot = window.snapshotView(afterScreenUpdates: false) else {
            change()
            return
        }
        window.addSubview(snapshot)
        change()
        let width = window.bounds.width
        root.transform = CGAffineTransform(translationX: width, y: 0)
        UIView.animate(withDuration: 0.42, delay: 0.02, usingSpringWithDamping: 1, initialSpringVelocity: 0,
                       options: [.allowUserInteraction]) {
            snapshot.transform = CGAffineTransform(translationX: -width, y: 0)
            root.transform = .identity
        } completion: { _ in
            snapshot.removeFromSuperview()
            root.transform = .identity
        }
    }
}

/// Felül megjelenő üveg kapszula: „Átváltva erre: felhasználónév”.
struct AccountSwitchToast: View {
    let username: String

    var body: some View {
        Text("Switched to \(username)")
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .modifier(ToastGlass())
            .allowsHitTesting(false)
    }
}

private struct ToastGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
        }
    }
}
