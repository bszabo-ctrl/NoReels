import SwiftUI
import UIKit

// MARK: Alkalmazásikon: 7 szín × 3 stílus (világos, sötét, üveg)

enum AppIconColor: String, CaseIterable, Identifiable {
    case graphite = "Graphite", blue = "Blue", purple = "Purple", pink = "Pink",
         orange = "Orange", green = "Green", terracotta = "Terracotta"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .graphite: "Graphite"
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .orange: "Orange"
        case .green: "Green"
        case .terracotta: "Terracotta"
        }
    }
}

enum AppIconStyle: String, CaseIterable, Identifiable {
    case light, dark, glass

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .light: "Light"
        case .dark: "Dark"
        case .glass: "Glass"
        }
    }

    fileprivate var suffix: String {
        switch self {
        case .light: ""
        case .dark: "-Dark"
        case .glass: "-Glass"
        }
    }
}

struct AppIconChoice: Equatable {
    var color: AppIconColor
    var style: AppIconStyle

    static let standard = AppIconChoice(color: .graphite, style: .light)

    /// A rendszernek átadott név (az alapértelmezett, szürke világos ikon: nil).
    var alternateName: String? {
        self == .standard ? nil : "AppIcon-\(color.rawValue)\(style.suffix)"
    }

    var previewName: String { "IconPreview-\(color.rawValue)\(style.suffix)" }

    init(color: AppIconColor, style: AppIconStyle) {
        self.color = color
        self.style = style
    }

    /// A jelenleg beállított ikon a rendszer szerint.
    @MainActor static var current: AppIconChoice {
        guard let name = UIApplication.shared.alternateIconName, name.hasPrefix("AppIcon-") else { return .standard }
        let parts = name.dropFirst("AppIcon-".count).split(separator: "-").map(String.init)
        let color = AppIconColor(rawValue: parts.first ?? "") ?? .graphite
        let style: AppIconStyle = parts.count > 1 ? (parts[1] == "Dark" ? .dark : .glass) : .light
        return AppIconChoice(color: color, style: style)
    }
}

/// Lekerekített ikonkép (az iOS ikonok folytonos sarkával).
struct AppIconPreview: View {
    let name: String
    let size: CGFloat

    var body: some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
    }
}

/// Beállítások › Alkalmazásikon: felül a kiválasztott ikon nagyban, alatta a stílus
/// (világos / sötét / üveg) és a hét szín.
struct AppIconView: View {
    @State private var choice = AppIconChoice.current
    @State private var applying = false
    @State private var failed = false

    private let columns = [GridItem(.adaptive(minimum: 76, maximum: 96), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                AppIconPreview(name: choice.previewName, size: 116)
                    .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                    .padding(.top, 24)
                    .padding(.bottom, 10)
                    .animation(.smooth(duration: 0.25), value: choice)
                Text(choice.color.title)
                    .font(.system(size: 15, weight: .semibold))
                    + Text(verbatim: " · ").font(.system(size: 15)).foregroundStyle(.secondary)
                    + Text(choice.style.title).font(.system(size: 15)).foregroundStyle(.secondary)

                header("Style")
                HStack(spacing: 12) {
                    ForEach(AppIconStyle.allCases) { style in
                        let option = AppIconChoice(color: choice.color, style: style)
                        tile(option, size: 72, title: style.title, selected: choice.style == style)
                    }
                }
                .padding(.horizontal, 16)

                header("Color")
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(AppIconColor.allCases) { color in
                        let option = AppIconChoice(color: color, style: choice.style)
                        tile(option, size: 60, title: color.title, selected: choice.color == color)
                    }
                }
                .padding(.horizontal, 16)

                Text("The Light icons also follow the Home Screen's dark, tinted and clear appearance. You can change that by touching and holding the Home Screen, then Edit › Customize.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 24)
                    .padding(.bottom, 32)
            }
        }
        .background(Color(uiColor: .igBackground).ignoresSafeArea())
        .navigationTitle("App icon")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: choice)
        .alert("The icon couldn't be changed.", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 28)
            .padding(.bottom, 12)
    }

    private func tile(_ option: AppIconChoice, size: CGFloat, title: LocalizedStringKey, selected: Bool) -> some View {
        Button {
            apply(option)
        } label: {
            VStack(spacing: 8) {
                AppIconPreview(name: option.previewName, size: size)
                    .padding(4)
                    .overlay {
                        RoundedRectangle(cornerRadius: (size + 8) * 0.25, style: .continuous)
                            .strokeBorder(selected ? Color.primary : .clear, lineWidth: 2.5)
                    }
                    .scaleEffect(selected ? 1 : 0.96)
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(applying)
        .animation(.snappy(duration: 0.2), value: selected)
    }

    private func apply(_ option: AppIconChoice) {
        guard option != choice, UIApplication.shared.supportsAlternateIcons else { return }
        let previous = choice
        choice = option
        applying = true
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(option.alternateName)
            } catch {
                choice = previous
                failed = true
            }
            applying = false
        }
    }
}
