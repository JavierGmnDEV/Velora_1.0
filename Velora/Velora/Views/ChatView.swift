//
//  ChatView.swift
//  VELORA
//
//  Conversation screen. The five-opening-message rule and the inactivity
//  prompts are enforced by `AppState`; this view only reflects that state.
//

import SwiftUI

struct ChatView: View {
    let matchID: UUID

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hidesTabBar) private var hidesTabBar

    @State private var draft: String = ""
    @State private var rejection: String?
    @State private var showReport: Bool = false
    @State private var showUnmatchConfirm: Bool = false
    @FocusState private var composerFocused: Bool

    private var match: Match? { state.matches.first { $0.id == matchID } }

    var body: some View {
        ZStack {
            VeloraBackdrop()

            if let match {
                messageList(match)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if match.lifecycle == .awaitingConfirmation || match.lifecycle == .finalNotice {
                            inactivityBanner(match)
                                .padding(.horizontal, 16)
                                .padding(.top, 10)
                                .padding(.bottom, 6)
                        }
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if match.isEnded {
                            endedFooter(match)
                        } else {
                            composer(match)
                        }
                    }
            } else {
                EmptyStateView(
                    symbol: "questionmark.bubble",
                    title: T("Conversation unavailable", "Conversación no disponible"),
                    message: T("This match no longer exists.", "Este match ya no existe.")
                )
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if let match {
                    HStack(spacing: 8) {
                        AvatarView(profile: match.profile, size: 30)
                        Text(match.profile.displayName)
                            .font(Velora.display(17))
                            .foregroundStyle(Velora.textPrimary)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(T("Unmatch", "Deshacer match"), systemImage: "heart.slash") {
                        showUnmatchConfirm = true
                    }
                    Button(T("Report", "Reportar"), systemImage: "flag") { showReport = true }
                    if let match, !match.isEnded, match.hasMessageFromMe, !match.isConversationOpen {
                        Divider()
                        Button(T("Demo: simulate their reply", "Demo: simular su respuesta"),
                               systemImage: "wand.and.stars") {
                            state.simulateReply(in: matchID)
                        }
                    }
                    if let match, !match.isEnded {
                        Button(T("Demo: age this match 2 days", "Demo: envejecer 2 días"),
                               systemImage: "clock.arrow.circlepath") {
                            state.debugAgeMatch(match.id, byDays: 2)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(Velora.gold)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(T("Done", "Listo")) {
                    composerFocused = false
                }
                .font(Velora.label(15, .semibold))
                .foregroundStyle(Velora.gold)
            }
        }
        .toolbarBackground(Velora.ink, for: .navigationBar)
        .sheet(isPresented: $showReport) {
            if let match {
                ReportSheet(profile: match.profile) { reason, note in
                    state.report(profileID: match.profile.id, reason: reason, note: note)
                    dismiss()
                }
            }
        }
        .confirmationDialog(
            T("End this match?", "¿Terminar este match?"),
            isPresented: $showUnmatchConfirm,
            titleVisibility: .visible
        ) {
            Button(T("Unmatch", "Deshacer match"), role: .destructive) {
                state.unmatch(matchID)
                dismiss()
            }
            Button(T("Cancel", "Cancelar"), role: .cancel) {}
        }
        .onAppear {
            hidesTabBar.wrappedValue = true
            state.evaluateMatchLifecycles()
            state.markMessagesRead(in: matchID)
        }
        .onDisappear {
            hidesTabBar.wrappedValue = false
        }
        .task(id: matchID) {
            guard state.isUsingDemoData == false else { return }
            while !Task.isCancelled {
                await state.refreshConversationFromBackend(matchId: matchID)
                // Si Camila unmatcheó, el match desaparece.
                if state.matches.first(where: { $0.id == matchID }) == nil {
                    dismiss()
                    return
                }
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
        }
    }

    // MARK: Messages

    private func messageList(_ match: Match) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    matchIntro(match)
                    ForEach(match.messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: match.messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo(match.messages.last?.id, anchor: .bottom)
                }
            }
        }
    }

    private func matchIntro(_ match: Match) -> some View {
        VStack(spacing: 10) {
            AvatarView(profile: match.profile, size: 84)
                .overlay { Circle().strokeBorder(Velora.gold.opacity(0.5), lineWidth: 1) }
            Text(T("You matched with \(match.profile.displayName)",
                   "Hiciste match con \(match.profile.displayName)"))
                .font(Velora.display(19))
                .foregroundStyle(Velora.textPrimary)
            if let compatibility = match.compatibility {
                Text(compatibility.explanation)
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.bottom, 14)
    }

    // MARK: Inactivity

    private func inactivityBanner(_ match: Match) -> some View {
        VeloraCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Label(
                    match.lifecycle == .finalNotice
                        ? T("Final notice", "Aviso final")
                        : T("Still interested?", "¿Sigues interesado/a?"),
                    systemImage: match.lifecycle == .finalNotice
                        ? "exclamationmark.triangle.fill" : "clock.badge.questionmark"
                )
                .font(Velora.label(15, .semibold))
                .foregroundStyle(match.lifecycle == .finalNotice ? Velora.ember : Velora.gold)

                Text(match.lifecycle == .finalNotice
                     ? T("This match will be removed shortly unless you reply.",
                         "Este match se eliminará en breve si no respondes.")
                     : match.unansweredFromThem >= Match.openingMessageLimit
                        ? T("\(match.profile.displayName) sent 5 messages and you haven't replied in a day. Do you want to keep this match? If you do, you get 7 more days to reply.",
                            "\(match.profile.displayName) envió 5 mensajes y no has respondido en un día. ¿Quieres mantener este match? Si aceptas, tienes 7 días más para responder.")
                        : T("\(match.profile.displayName) wrote to you a while ago. Do you want to keep this match? If you do, you get 7 more days to reply.",
                            "\(match.profile.displayName) te escribió hace un tiempo. ¿Quieres mantener este match? Si aceptas, tienes 7 días más para responder."))
                    .font(Velora.label(13, .regular))
                    .foregroundStyle(Velora.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let deadline = match.stageDeadline {
                    Text(T("Decision needed by ", "Decisión antes de ") + deadline.formatted(date: .abbreviated, time: .shortened))
                        .font(Velora.label(11, .regular))
                        .foregroundStyle(Velora.textMuted)
                }

                if match.lifecycle == .awaitingConfirmation {
                    HStack(spacing: 10) {
                        Button(T("Yes, keep it", "Sí, mantenerlo")) {
                            state.confirmContinuation(of: match.id)
                        }
                        .buttonStyle(GoldButtonStyle())
                        Button(T("No, end it", "No, terminar")) {
                            state.declineContinuation(of: match.id)
                        }
                        .buttonStyle(GoldButtonStyle(filled: false))
                    }
                }
            }
        }
    }

    // MARK: Composer

    private func composer(_ match: Match) -> some View {
        VStack(spacing: 8) {
            if let rejection {
                MessageBanner(text: rejection, tone: .error)
                    .padding(.horizontal, 16)
            }

            if !match.isConversationOpen {
                openingCounter(match)
            }

            HStack(spacing: 10) {
                TextField(
                    "",
                    text: $draft,
                    prompt: Text(canSend(match)
                                 ? T("Write a message…", "Escribe un mensaje…")
                                 : T("Waiting for their reply", "Esperando su respuesta"))
                        .foregroundStyle(Velora.textMuted),
                    axis: .vertical
                )
                .lineLimit(1...4)
                .font(Velora.label(15, .regular))
                .foregroundStyle(Velora.textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                }
                .focused($composerFocused)
                .disabled(!canSend(match))
                .submitLabel(.send)
                .onSubmit { send(in: match) }

                Button {
                    send(in: match)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Velora.inkDeep)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Velora.goldSheen))
                }
                .buttonStyle(PressableStyle())
                .disabled(!canSend(match) || draft.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(canSend(match) ? 1 : 0.4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func openingCounter(_ match: Match) -> some View {
        let remaining = match.remainingOpeningMessages
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<Match.openingMessageLimit, id: \.self) { index in
                    Capsule()
                        .fill(index < remaining ? AnyShapeStyle(Velora.goldSheen) : AnyShapeStyle(Color.white.opacity(0.12)))
                        .frame(width: 18, height: 4)
                }
            }
            Text(remaining > 0
                 ? T("\(remaining) of 5 opening messages left", "Quedan \(remaining) de 5 mensajes iniciales")
                 : T("Wait for a reply to continue", "Espera una respuesta para continuar"))
                .font(Velora.label(11, .medium))
                .foregroundStyle(remaining > 0 ? Velora.textSecondary : Velora.ember)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: remaining)
    }

    private func canSend(_ match: Match) -> Bool {
        !match.isEnded && (match.isConversationOpen || match.remainingOpeningMessages > 0)
    }

    private func send(in match: Match) {
        switch state.send(draft, in: match.id) {
        case .sent:
            draft = ""
            withAnimation { rejection = nil }
            Haptics.tap(.light)
        case .rejected(let reason):
            withAnimation { rejection = reason }
            Haptics.tap(.warning)
        }
    }

    private func endedFooter(_ match: Match) -> some View {
        VStack(spacing: 10) {
            Text(match.endReason?.localizedExplanation ?? T("This match has ended.", "Este match ha terminado."))
                .font(Velora.label(13, .regular))
                .foregroundStyle(Velora.textSecondary)
                .multilineTextAlignment(.center)
            Button(T("Back to matches", "Volver a matches")) { dismiss() }
                .buttonStyle(GoldButtonStyle(filled: false))
        }
        .padding(20)
        .background(.ultraThinMaterial)
    }
}

struct MessageBubble: View {
    let message: Message

    var body: some View {
        switch message.sender {
        case .system:
            Text(message.text)
                .font(Velora.label(12, .regular))
                .foregroundStyle(Velora.textMuted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.04))
                }
        case .me, .them:
            HStack {
                if message.sender == .me { Spacer(minLength: 50) }
                VStack(alignment: message.sender == .me ? .trailing : .leading, spacing: 4) {
                    Text(message.text)
                        .font(Velora.label(15, .regular))
                        .foregroundStyle(message.sender == .me ? Velora.inkDeep : Velora.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(message.sender == .me
                                      ? AnyShapeStyle(Velora.goldSheen)
                                      : AnyShapeStyle(Velora.surfaceRaised))
                        }
                    Text(message.sentAt.formatted(date: .omitted, time: .shortened))
                        .font(Velora.label(10, .regular))
                        .foregroundStyle(Velora.textMuted)
                }
                if message.sender == .them { Spacer(minLength: 50) }
            }
            .transition(.scale(scale: 0.9).combined(with: .opacity))
        }
    }
}

