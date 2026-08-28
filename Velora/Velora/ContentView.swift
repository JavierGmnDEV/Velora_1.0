//
//  ContentView.swift
//  VELORA
//
//  Root router: welcome → authentication → profile creation → the app.
//  The paywall becomes a hard gate only after the free trial ends.
//

import SwiftUI

struct ContentView: View {
    @State private var state = AppState()
    @Bindable private var language = LanguageStore.shared

    var body: some View {
        Group {
            if state.auth.session == nil {
                WelcomeView()
                    .transition(.opacity)
                    .id("welcome-\(state.sessionTick)")
            } else if !state.hasCompletedOnboarding {
                OnboardingView()
                    .transition(.opacity)
                    .id("onboarding-\(state.sessionTick)")
            } else {
                MainTabView()
                    .transition(.opacity)
            }
        }
        .environment(state)
        .environment(\.locale, language.current.locale)
        .preferredColorScheme(.dark)
        .tint(Velora.gold)
        .animation(.easeInOut(duration: 0.35), value: state.auth.session?.userID)
        .animation(.easeInOut(duration: 0.35), value: state.hasCompletedOnboarding)
        .animation(.easeInOut(duration: 0.35), value: state.sessionTick)
        .task { await state.bootstrap() }
        .onReceive(NotificationCenter.default.publisher(for: .veloraDeepLink)) { note in
            guard let url = note.object as? URL else { return }
            state.handleDeepLink(url)
        }
    }
}

struct MainTabView: View {
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase

    @State private var selection: VeloraTab = .discover
    @State private var showPaywall: Bool = false
    @State private var celebrationMatchID: UUID?
    @State private var hidesTabBar: Bool = false

    private var liveMatchCount: Int { state.matches.filter { !$0.isEnded }.count }
    private var messageCount: Int {
        state.matches.filter { !$0.isEnded }.reduce(0) { $0 + max($1.unreadCount, 0) }
    }

    var body: some View {
        ZStack {
            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !hidesTabBar {
                        VeloraTabBar(
                            selection: $selection,
                            matchBadge: liveMatchCount,
                            messageBadge: messageCount
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.22), value: hidesTabBar)

            if let match = state.pendingMatchCelebration {
                MatchCelebrationView(match: match) {
                    celebrationMatchID = match.id
                    state.pendingMatchCelebration = nil
                    selection = .matches
                } onDismiss: {
                    state.pendingMatchCelebration = nil
                }
                .transition(.opacity)
                .zIndex(10)
            }

            if !state.purchases.accessState.hasFullAccess {
                trialGate
                    .zIndex(20)
            }
        }
        .environment(\.hidesTabBar, $hidesTabBar)
        .animation(.easeInOut(duration: 0.3), value: state.pendingMatchCelebration?.id)
        .sheet(isPresented: $showPaywall) {
            PaywallView(isBlocking: !state.purchases.accessState.hasFullAccess)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            ServerClock.shared.tick()
            state.evaluateMatchLifecycles()
            state.reconnectRealtimeIfNeeded()
        }
        .onChange(of: selection) { _, _ in
            hidesTabBar = false
        }
        .onChange(of: state.pendingTabRaw) { _, raw in
            guard let raw else { return }
            switch raw {
            case "messages": selection = .messages
            case "matches": selection = .matches
            default: break
            }
            state.pendingTabRaw = nil
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selection {
        case .discover:
            DiscoverView()
        case .matches:
            NavigationStack {
                MatchesView()
            }
        case .signs:
            NavigationStack {
                SignsView()
            }
        case .messages:
            NavigationStack {
                MessagesView()
            }
        case .profile:
            NavigationStack {
                SettingsView()
            }
        }
    }

    /// Blocking overlay shown when the free trial ended and nothing was purchased.
    /// The profile is preserved — access to the core features is what pauses.
    private var trialGate: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            VeloraBackdrop().opacity(0.85).ignoresSafeArea()
            VStack(spacing: 20) {
                VeloraMark().frame(width: 120, height: 66)
                Text(T("Your free trial has ended", "Tu prueba gratuita terminó"))
                    .font(Velora.display(28))
                    .foregroundStyle(Velora.textPrimary)
                    .multilineTextAlignment(.center)
                Text(T("Your profile, matches and conversations are safe. Unlock VELORA for life with one payment of \(state.purchases.priceLabel).",
                       "Tu perfil, tus matches y tus conversaciones están a salvo. Desbloquea VELORA de por vida con un pago de \(state.purchases.priceLabel)."))
                    .font(Velora.label(14, .regular))
                    .foregroundStyle(Velora.textSecondary)
                    .multilineTextAlignment(.center)
                Button(T("See the one-time offer", "Ver el pago único")) { showPaywall = true }
                    .buttonStyle(GoldButtonStyle())
            }
            .padding(34)
        }
    }
}

#Preview {
    ContentView()
}
