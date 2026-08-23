//
//  MatchesView.swift
//  VELORA
//
//  Match list with WhatsApp-style square status tiles, profile viewer and chat.
//

import SwiftUI

struct MatchesView: View {
    @Environment(AppState.self) private var state
    @State private var openMatchID: UUID?
    @State private var profileMatch: Match?

    private var liveMatches: [Match] { state.matches.filter { !$0.isEnded } }
    private var endedMatches: [Match] { state.matches.filter(\.isEnded) }
    private var newMatches: [Match] { liveMatches.filter { $0.messages.isEmpty } }
    private var conversations: [Match] { liveMatches.filter { !$0.messages.isEmpty } }

    var body: some View {
        ZStack {
            VeloraBackdrop()

            if state.matches.isEmpty {
                EmptyStateView(
                    symbol: "heart.text.square",
                    title: T("No matches yet", "Aún no tienes matches"),
                    message: T("When you and someone else are both interested, the conversation opens here.",
                               "Cuando ambos indiquen interés, la conversación se abrirá aquí.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        if !liveMatches.isEmpty { statusStrip }
                        if !conversations.isEmpty { conversationList }
                        if !endedMatches.isEmpty { endedList }
                    }
                    .padding(.vertical, 16)
                    .padding(.bottom, 40)
                }
            }
        }
        .navigationTitle(T("Matches", "Matches"))
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(Velora.ink, for: .navigationBar)
        .navigationDestination(item: $openMatchID) { matchID in
            ChatView(matchID: matchID)
        }
        .sheet(item: $profileMatch) { match in
            MatchProfileView(match: match) {
                profileMatch = nil
                openMatchID = match.id
            }
        }
        .onAppear { state.evaluateMatchLifecycles() }
        .task {
            if !state.isUsingDemoData {
                await state.refreshMatchesFromBackend()
            }
        }
    }

    /// Horizontal strip of square tiles (WhatsApp-status style).
    private var statusStrip: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow(text: T("Your matches", "Tus matches"))
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(liveMatches) { match in
                        Button {
                            profileMatch = match
                        } label: {
                            VStack(spacing: 8) {
                                SquareAvatarView(
                                    profile: match.profile,
                                    size: 78,
                                    showStatusRing: true,
                                    ringSeen: !match.messages.isEmpty
                                )
                                Text(match.profile.displayName)
                                    .font(Velora.label(12, .medium))
                                    .foregroundStyle(Velora.textSecondary)
                                    .lineLimit(1)
                                    .frame(width: 78)
                                if newMatches.contains(where: { $0.id == match.id }) {
                                    Text(T("New", "Nuevo"))
                                        .font(Velora.label(10, .semibold))
                                        .foregroundStyle(Velora.gold)
                                }
                            }
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(
                            T("View \(match.profile.displayName)'s profile",
                              "Ver el perfil de \(match.profile.displayName)")
                        )
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var conversationList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionEyebrow(text: T("Conversations", "Conversaciones"))
                .padding(.horizontal, 20)
            ForEach(conversations) { match in
                HStack(spacing: 0) {
                    Button {
                        profileMatch = match
                    } label: {
                        SquareAvatarView(
                            profile: match.profile,
                            size: 58,
                            showStatusRing: false
                        )
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.leading, 14)

                    Button {
                        openMatchID = match.id
                    } label: {
                        MatchRow(match: match, showsAvatar: false)
                    }
                    .buttonStyle(PressableStyle())
                }
                .background {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Velora.surfaceRaised.opacity(0.7))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(statusTint(for: match).opacity(0.35), lineWidth: 1)
                        }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var endedList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionEyebrow(text: T("Ended", "Finalizados"))
                .padding(.horizontal, 20)
            ForEach(endedMatches) { match in
                HStack(spacing: 12) {
                    Button {
                        profileMatch = match
                    } label: {
                        SquareAvatarView(
                            profile: match.profile,
                            size: 48,
                            showStatusRing: false
                        )
                        .grayscale(1)
                        .opacity(0.55)
                    }
                    .buttonStyle(PressableStyle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(match.profile.displayName)
                            .font(Velora.label(15, .medium))
                            .foregroundStyle(Velora.textSecondary)
                        Text(match.endReason?.localizedExplanation ?? "")
                            .font(Velora.label(12, .regular))
                            .foregroundStyle(Velora.textMuted)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button {
                        state.removeEndedMatch(match.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Velora.textMuted)
                    }
                }
                .padding(14)
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.03))
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func statusTint(for match: Match) -> Color {
        switch match.lifecycle {
        case .awaitingConfirmation: Velora.gold
        case .finalNotice: Velora.ember
        case .graceExtended: Velora.jade
        default: Velora.hairline
        }
    }
}

struct MatchRow: View {
    let match: Match
    var showsAvatar: Bool = true

    var body: some View {
        HStack(spacing: 14) {
            if showsAvatar {
                SquareAvatarView(profile: match.profile, size: 58, showStatusRing: false)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(match.profile.displayName)
                        .font(Velora.label(16, .semibold))
                        .foregroundStyle(Velora.textPrimary)
                    if let sign = match.profile.publicSign {
                        Text(sign.glyph)
                            .font(.system(size: 13))
                            .foregroundStyle(Velora.gold.opacity(0.8))
                    }
                    Spacer()
                    Text(match.lastActivity, style: .relative)
                        .font(Velora.label(11, .regular))
                        .foregroundStyle(Velora.textMuted)
                }

                Text(match.messages.last?.previewText ?? match.lastMessagePreview ?? T("Say something first", "Escribe algo primero"))
                    .font(Velora.label(13, .regular))
                    .foregroundStyle(Velora.textSecondary)
                    .lineLimit(1)

                statusLine
            }
        }
        .padding(14)
        .background {
            if showsAvatar {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Velora.surfaceRaised.opacity(0.7))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(statusTint.opacity(0.35), lineWidth: 1)
                    }
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch match.lifecycle {
        case .awaitingConfirmation:
            statusChip(T("Do you want to continue?", "¿Quieres continuar?"),
                       symbol: "questionmark.circle.fill", tint: Velora.gold)
        case .graceExtended:
            statusChip(T("7 extra days to reply", "7 días extra para responder"),
                       symbol: "clock.arrow.circlepath", tint: Velora.jade)
        case .finalNotice:
            statusChip(T("Final notice — expiring soon", "Aviso final: expira pronto"),
                       symbol: "exclamationmark.triangle.fill", tint: Velora.ember)
        case .active where !match.isConversationOpen && match.hasMessageFromMe:
            statusChip(
                T("\(match.remainingOpeningMessages) of 5 opening messages left",
                  "Quedan \(match.remainingOpeningMessages) de 5 mensajes iniciales"),
                symbol: "text.bubble", tint: Velora.textMuted
            )
        default:
            EmptyView()
        }
    }

    private func statusChip(_ text: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
            Text(text).font(Velora.label(11, .medium))
        }
        .foregroundStyle(tint)
    }

    private var statusTint: Color {
        switch match.lifecycle {
        case .awaitingConfirmation: Velora.gold
        case .finalNotice: Velora.ember
        case .graceExtended: Velora.jade
        default: Velora.hairline
        }
    }
}

/// Celebration overlay shown when a new match is created.
struct MatchCelebrationView: View {
    let match: Match
    var onMessage: () -> Void
    var onDismiss: () -> Void

    @State private var appeared: Bool = false
    @State private var showProfile: Bool = false

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            VeloraBackdrop().opacity(0.7).ignoresSafeArea()

            VStack(spacing: 22) {
                Text(T("It's a match", "Es un match"))
                    .font(Velora.display(38))
                    .foregroundStyle(Velora.goldSheen)
                    .scaleEffect(appeared ? 1 : 0.8)
                    .opacity(appeared ? 1 : 0)

                Button { showProfile = true } label: {
                    SquareAvatarView(profile: match.profile, size: 150, showStatusRing: true)
                        .shadow(color: Velora.ember.opacity(0.5), radius: 30)
                }
                .buttonStyle(PressableStyle())
                .scaleEffect(appeared ? 1 : 0.6)

                Text(T("Tap the photo to see their profile", "Toca la foto para ver su perfil"))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)

                if let compatibility = match.compatibility {
                    Text(compatibility.explanation)
                        .font(Velora.label(14, .regular))
                        .foregroundStyle(Velora.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                }

                Text(T("You can send up to 5 messages before they reply.",
                       "Puedes enviar hasta 5 mensajes antes de su respuesta."))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)

                VStack(spacing: 10) {
                    Button(T("Send a message", "Enviar un mensaje"), action: onMessage)
                        .buttonStyle(GoldButtonStyle())
                    Button(T("Keep browsing", "Seguir explorando"), action: onDismiss)
                        .buttonStyle(QuietButtonStyle())
                }
                .padding(.horizontal, 40)
                .padding(.top, 6)
            }
            .opacity(appeared ? 1 : 0)
        }
        .sheet(isPresented: $showProfile) {
            MatchProfileView(match: match, onMessage: onMessage)
        }
        .onAppear {
            Haptics.tap(.success)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.65)) { appeared = true }
        }
    }
}
