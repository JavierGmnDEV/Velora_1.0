//
//  MessagesView.swift
//  VELORA
//
//  Conversation inbox — matches that already have messages flowing.
//

import SwiftUI

struct MessagesView: View {
    @Environment(AppState.self) private var state
    @State private var openMatchID: UUID?
    @State private var profileMatch: Match?

    private var conversations: [Match] {
        state.matches
            .filter(\.appearsInInbox)
            .sorted { $0.lastActivity > $1.lastActivity }
    }

    var body: some View {
        ZStack {
            VeloraBackdrop()

            if conversations.isEmpty {
                EmptyStateView(
                    symbol: "bubble.left.and.bubble.right",
                    title: T("No messages yet", "Aún no hay mensajes"),
                    message: T("When a match starts a conversation, it will appear here.",
                               "Cuando un match inicie una conversación, aparecerá aquí.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(T("Messages", "Mensajes"))
                            .font(Velora.display(34))
                            .foregroundStyle(Velora.textPrimary)
                            .padding(.horizontal, 20)
                            .padding(.top, 8)
                            .padding(.bottom, 6)

                        ForEach(conversations) { match in
                            HStack(spacing: 0) {
                                Button { profileMatch = match } label: {
                                    SquareAvatarView(
                                        profile: match.profile,
                                        size: 58,
                                        showStatusRing: false
                                    )
                                }
                                .buttonStyle(PressableStyle())
                                .padding(.leading, 14)

                                Button { openMatchID = match.id } label: {
                                    MatchRow(match: match, showsAvatar: false)
                                }
                                .buttonStyle(PressableStyle())
                            }
                            .background {
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(Velora.surfaceRaised.opacity(0.7))
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationBarHidden(true)
        .navigationDestination(item: $openMatchID) { matchID in
            ChatView(matchID: matchID)
        }
        .sheet(item: $profileMatch) { match in
            MatchProfileView(match: match) {
                profileMatch = nil
                openMatchID = match.id
            }
        }
        .onAppear {
            state.evaluateMatchLifecycles()
            Task { await state.refreshInboxFromBackend() }
            if let id = state.consumePendingOpenMatchID() {
                openMatchID = id
            }
        }
        .onChange(of: state.pendingOpenMatchID) { _, id in
            guard let id else { return }
            openMatchID = state.consumePendingOpenMatchID() ?? id
        }
        .task {
            if !state.isUsingDemoData {
                await state.refreshMatchesFromBackend()
            }
        }
    }
}
