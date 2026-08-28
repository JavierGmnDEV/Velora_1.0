//
//  ChatView.swift
//  VELORA
//
//  Conversation screen. The five-opening-message rule and the inactivity
//  prompts are enforced by `AppState`; this view only reflects that state.
//

import PhotosUI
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
    @State private var photoItem: PhotosPickerItem?
    @State private var pendingPhotoJPEG: Data?
    @State private var showPhotoSendOptions = false
    @State private var showPhotoPicker = false
    @FocusState private var composerFocused: Bool
    /// Bumps after backend refresh so the list re-anchors to the latest message.
    @State private var scrollBottomTick: Int = 0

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
                    #if DEBUG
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
                    #endif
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
            await state.refreshConversationFromBackend(matchId: matchID)
            if state.matches.first(where: { $0.id == matchID }) == nil {
                dismiss()
                return
            }
            scrollBottomTick &+= 1
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                defer { photoItem = nil }
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data),
                      let jpeg = image.jpegData(compressionQuality: 0.82) else { return }
                // Solo guardamos en memoria y mostramos preview; nunca enviamos aquí.
                pendingPhotoJPEG = jpeg
                showPhotoSendOptions = true
            }
        }
        .fullScreenCover(isPresented: $showPhotoSendOptions, onDismiss: {
            // Si el usuario cierra el preview sin confirmar, descartamos la foto pendiente.
            pendingPhotoJPEG = nil
        }) {
            if let jpeg = pendingPhotoJPEG, let image = UIImage(data: jpeg) {
                ChatPhotoSendPreviewSheet(
                    image: image,
                    onSend: {
                        sendPendingPhoto(viewOnce: false)
                        showPhotoSendOptions = false
                    },
                    onSendViewOnce: {
                        sendPendingPhoto(viewOnce: true)
                        showPhotoSendOptions = false
                    },
                    onChooseAnother: {
                        pendingPhotoJPEG = nil
                        showPhotoSendOptions = false
                        showPhotoPicker = true
                    },
                    onCancel: {
                        pendingPhotoJPEG = nil
                        showPhotoSendOptions = false
                    }
                )
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
    }

    private func sendPendingPhoto(viewOnce: Bool) {
        guard let jpeg = pendingPhotoJPEG else { return }
        pendingPhotoJPEG = nil
        switch state.sendImage(jpeg, viewOnce: viewOnce, in: matchID) {
        case .sent:
            withAnimation { rejection = nil }
            Haptics.tap(.light)
        case .rejected(let reason):
            withAnimation { rejection = reason }
            Haptics.tap(.warning)
        }
    }

    // MARK: Messages

    private func messageList(_ match: Match) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                // VStack (not Lazy): scrollTo bottom is reliable once all bubbles exist.
                VStack(spacing: 10) {
                    matchIntro(match)
                    ForEach(match.messages) { message in
                        MessageBubble(message: message, matchID: matchID) {
                            state.retryMessage(in: matchID, messageID: message.id)
                        }
                        .id(message.id)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("chat-bottom")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                scrollChatToBottom(proxy, animated: false)
            }
            .onChange(of: match.messages.count) { _, _ in
                scrollChatToBottom(proxy, animated: true)
            }
            .onChange(of: match.messages.last?.id) { _, _ in
                scrollChatToBottom(proxy, animated: true)
            }
            .onChange(of: scrollBottomTick) { _, _ in
                scrollChatToBottom(proxy, animated: false)
            }
        }
    }

    private func scrollChatToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        let action = { proxy.scrollTo("chat-bottom", anchor: .bottom) }
        if animated {
            withAnimation(.easeOut(duration: 0.25), action)
        } else {
            // Two passes: after current layout, then after async message swap.
            DispatchQueue.main.async(execute: action)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: action)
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
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Image(systemName: "photo")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(canSend(match) ? Velora.gold : Velora.textMuted)
                        .frame(width: 40, height: 44)
                }
                .disabled(!canSend(match))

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
        match.canSendMessages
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
    let matchID: UUID
    var onRetry: (() -> Void)?

    @Environment(AppState.self) private var state
    @State private var image: UIImage?
    @State private var showPhotoViewer = false
    @State private var isOpeningViewOnce = false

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
                    bubbleContent
                    HStack(spacing: 8) {
                        if message.deliveryStatus == .failed, message.sender == .me {
                            Button(T("Retry", "Reintentar"), action: { onRetry?() })
                                .font(Velora.label(11, .semibold))
                                .foregroundStyle(Velora.ember)
                        } else if message.deliveryStatus == .pending, message.sender == .me {
                            ProgressView()
                                .scaleEffect(0.7)
                                .tint(Velora.textMuted)
                        }
                        Text(message.sentAt.formatted(date: .omitted, time: .shortened))
                            .font(Velora.label(10, .regular))
                            .foregroundStyle(Velora.textMuted)
                    }
                }
                if message.sender == .them { Spacer(minLength: 50) }
            }
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .task(id: taskKey) {
                await loadImageIfNeeded()
            }
            .fullScreenCover(isPresented: $showPhotoViewer) {
                ChatPhotoViewer(image: image, isLoading: isOpeningViewOnce) {
                    showPhotoViewer = false
                }
            }
        }
    }

    private var taskKey: String {
        "\(message.id.uuidString)-\(message.viewedAt?.timeIntervalSince1970 ?? 0)"
    }

    @ViewBuilder
    private var bubbleContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if message.isImage {
                imageBubble
            }
            if !message.text.isEmpty {
                Text(message.text)
                    .font(Velora.label(15, .regular))
                    .foregroundStyle(message.sender == .me ? Velora.inkDeep : Velora.textPrimary)
            } else if !message.isImage {
                Text(message.text)
                    .font(Velora.label(15, .regular))
                    .foregroundStyle(message.sender == .me ? Velora.inkDeep : Velora.textPrimary)
            }
        }
        .padding(.horizontal, message.isImage && message.text.isEmpty ? 4 : 14)
        .padding(.vertical, message.isImage && message.text.isEmpty ? 4 : 10)
        .background {
            if message.isImage && message.text.isEmpty {
                EmptyView()
            } else {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(message.sender == .me
                          ? AnyShapeStyle(Velora.goldSheen)
                          : AnyShapeStyle(Velora.surfaceRaised))
            }
        }
        .opacity(message.deliveryStatus == .failed ? 0.55 : 1)
    }

    @ViewBuilder
    private var imageBubble: some View {
        Group {
            if message.isViewOnceConsumed {
                viewOnceConsumedPlaceholder
            } else if message.shouldMaskViewOnce {
                viewOncePlaceholder
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                    ProgressView().tint(Velora.gold)
                }
            }
        }
        .frame(width: 220, height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            if message.viewOnce, !message.isViewOnceConsumed {
                Label(T("Once", "Una vez"), systemImage: "eye.fill")
                    .font(Velora.label(10, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .padding(8)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            Task { await openPhoto() }
        }
    }

    private var viewOncePlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Velora.gold.opacity(0.35), Color.white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            VStack(spacing: 8) {
                Image(systemName: "eye.fill")
                    .font(.system(size: 28, weight: .semibold))
                Text(T("Tap to view", "Toca para ver"))
                    .font(Velora.label(12, .semibold))
            }
            .foregroundStyle(.white)
        }
    }

    private var viewOnceConsumedPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.06))
            VStack(spacing: 8) {
                Image(systemName: "eye.slash")
                    .font(.system(size: 24, weight: .semibold))
                Text(T("Opened", "Abierta"))
                    .font(Velora.label(12, .semibold))
            }
            .foregroundStyle(Velora.textMuted)
        }
    }

    private func openPhoto() async {
        guard !message.isViewOnceConsumed else { return }
        if message.shouldMaskViewOnce {
            isOpeningViewOnce = true
            showPhotoViewer = true
            await loadImageIfNeeded(force: true)
            await state.markMessageMediaViewed(matchId: matchID, messageId: message.id)
            isOpeningViewOnce = false
            return
        }
        if image == nil {
            isOpeningViewOnce = true
            await loadImageIfNeeded(force: true)
            isOpeningViewOnce = false
        }
        guard image != nil else { return }
        showPhotoViewer = true
    }

    private func loadImageIfNeeded(force: Bool = false) async {
        guard message.isImage else { return }
        if !force, message.shouldMaskViewOnce || message.isViewOnceConsumed { return }
        if let attachmentId = message.attachmentId,
           let cached = ChatAttachmentStore.loadImage(attachmentId) {
            image = cached
            return
        }
        guard let attachmentId = message.attachmentId else { return }
        do {
            let data = try await VeloraApiClient.fetchChatAttachment(attachmentId: attachmentId)
            image = UIImage(data: data)
        } catch {
            image = nil
        }
    }
}

struct ChatPhotoViewer: View {
    let image: UIImage?
    let isLoading: Bool
    var onDismiss: () -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                scale = min(max(lastScale * value, 1), 4)
                            }
                            .onEnded { _ in
                                lastScale = scale
                                if scale <= 1.05 {
                                    scale = 1
                                    lastScale = 1
                                }
                            }
                    )
                    .padding()
            } else if isLoading {
                ProgressView()
                    .tint(.white)
            }
            VStack {
                HStack {
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .padding()
                }
                Spacer()
            }
        }
    }
}

