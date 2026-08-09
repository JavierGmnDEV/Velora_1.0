//
//  VeloraTabBar.swift
//  VELORA
//
//  Floating pill tab bar — five destinations with a soft selected capsule.
//

import SwiftUI

enum VeloraTab: Hashable, CaseIterable {
    case discover, matches, signs, messages, profile

    var title: String {
        switch self {
        case .discover: T("Discover", "Descubrir")
        case .matches: T("Matches", "Matches")
        case .signs: T("Signs", "Signos")
        case .messages: T("Messages", "Mensajes")
        case .profile: T("Profile", "Perfil")
        }
    }

    var symbol: String {
        switch self {
        case .discover: "flame.fill"
        case .matches: "heart"
        case .signs: "moon.stars"
        case .messages: "bubble.left.and.bubble.right"
        case .profile: "person.fill"
        }
    }
}

struct VeloraTabBar: View {
    @Binding var selection: VeloraTab
    var matchBadge: Int = 0
    var messageBadge: Int = 0

    var body: some View {
        HStack(spacing: 2) {
            ForEach(VeloraTab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .background {
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.55))
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private func tabButton(_ tab: VeloraTab) -> some View {
        let isSelected = selection == tab

        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                selection = tab
            }
            Haptics.tap(.light)
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 28, height: 22)

                    if badgeCount(for: tab) > 0 {
                        Text(badgeCount(for: tab) > 9 ? "9+" : "\(badgeCount(for: tab))")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Velora.ember))
                            .offset(x: 10, y: -6)
                    }
                }

                Text(tab.title)
                    .font(Velora.label(10, isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(isSelected ? Velora.ember : Velora.textPrimary.opacity(0.85))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(Velora.ember.opacity(0.18))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func badgeCount(for tab: VeloraTab) -> Int {
        switch tab {
        case .matches: matchBadge
        case .messages: messageBadge
        default: 0
        }
    }
}

// MARK: - Hide tab bar while in chat / composer flows

private struct HidesTabBarKey: EnvironmentKey {
    static let defaultValue: Binding<Bool> = .constant(false)
}

extension EnvironmentValues {
    var hidesTabBar: Binding<Bool> {
        get { self[HidesTabBarKey.self] }
        set { self[HidesTabBarKey.self] = newValue }
    }
}
