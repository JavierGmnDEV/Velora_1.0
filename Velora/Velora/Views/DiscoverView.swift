//
//  DiscoverView.swift
//  VELORA
//
//  The discovery feed: one considered profile at a time, with the reason it is
//  being shown always visible.
//

import SwiftUI

struct DiscoverView: View {
    @Environment(AppState.self) private var state

    @State private var openProfile: AppState.ScoredCandidate?
    @State private var dragOffset: CGSize = .zero
    @State private var showFilters: Bool = false

    var body: some View {
        ZStack {
            if let top = state.deck.first,
               state.preferences.zodiac.mode != .off,
               top.result.isStrongZodiacMatch {
                CosmosBackdrop()
                    .transition(.opacity)
            } else {
                VeloraBackdrop(animated: true)
            }

            VStack(spacing: 0) {
                header

                if state.deck.isEmpty {
                    Spacer()
                    emptyState
                    Spacer()
                } else {
                    cardStack
                    actionRow
                        .padding(.top, 18)
                        .padding(.bottom, 6)
                }
            }
        }
        .animation(.easeInOut(duration: 0.55), value: state.deck.first?.id)
        .sheet(item: $openProfile) { scored in
            ProfileDetailView(scored: scored)
        }
        .sheet(isPresented: $showFilters) {
            FiltersSheet()
        }
        .task {
            if !state.isUsingDemoData {
                await state.refreshDirectory()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("VELORA")
                    .font(Velora.display(22))
                    .tracking(6)
                    .foregroundStyle(Velora.goldSheen)
                Text(T("\(state.deck.count) people match your filters",
                       "\(state.deck.count) personas cumplen tus filtros"))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)
            }
            Spacer()
            Button {
                showFilters = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Velora.gold)
                    .padding(12)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    // MARK: Deck

    private var cardStack: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(Array(state.deck.prefix(3).enumerated().reversed()), id: \.element.id) { index, scored in
                    DiscoveryCard(scored: scored) {
                        openProfile = scored
                    }
                    .frame(width: geometry.size.width - 40, height: geometry.size.height)
                    .scaleEffect(1 - CGFloat(index) * 0.04)
                    .offset(y: CGFloat(index) * 12)
                    .opacity(index == 0 ? 1 : 0.55)
                    .offset(index == 0 ? dragOffset : .zero)
                    .rotationEffect(.degrees(index == 0 ? Double(dragOffset.width / 22) : 0))
                    .overlay(alignment: .top) {
                        if index == 0 { swipeStamp }
                    }
                    .gesture(index == 0 ? swipeGesture(for: scored) : nil)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: state.deck.map(\.id))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 20)
    }

    private var swipeStamp: some View {
        HStack {
            DiscoverStampView(
                title: T("PASS", "PASO"),
                color: Velora.textMuted,
                active: dragOffset.width < -40,
                dragWidth: dragOffset.width
            )
            Spacer()
            DiscoverStampView(
                title: T("INTERESTED", "ME INTERESA"),
                color: Velora.gold,
                active: dragOffset.width > 40,
                dragWidth: dragOffset.width
            )
        }
        .padding(22)
    }

    private func swipeGesture(for scored: AppState.ScoredCandidate) -> some Gesture {
        DragGesture()
            .onChanged { value in dragOffset = value.translation }
            .onEnded { value in
                if value.translation.width > 110 {
                    complete(.like, scored)
                } else if value.translation.width < -110 {
                    complete(.pass, scored)
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { dragOffset = .zero }
                }
            }
    }

    private enum Decision { case like, pass }

    private func complete(_ decision: Decision, _ scored: AppState.ScoredCandidate) {
        withAnimation(.easeOut(duration: 0.22)) {
            dragOffset = CGSize(width: decision == .like ? 600 : -600, height: 0)
        }
        Haptics.tap(decision == .like ? .success : .light)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            switch decision {
            case .like: state.like(scored)
            case .pass: state.pass(scored)
            }
            dragOffset = .zero
        }
    }

    // MARK: Actions

    private var actionRow: some View {
        HStack(spacing: 22) {
            swipeActionButton(
                symbol: "xmark",
                tint: Velora.ember,
                size: 62
            ) {
                if let top = state.deck.first { complete(.pass, top) }
            }

            swipeActionButton(
                symbol: "star.fill",
                tint: Velora.gold,
                size: 48
            ) {
                if let top = state.deck.first {
                    Haptics.tap(.success)
                    complete(.like, top)
                }
            }

            swipeActionButton(
                symbol: "heart.fill",
                tint: Velora.jade,
                size: 62
            ) {
                if let top = state.deck.first { complete(.like, top) }
            }
        }
        .padding(.bottom, 4)
    }

    private func swipeActionButton(
        symbol: String,
        tint: Color,
        size: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.34, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background {
                    Circle()
                        .fill(Color.black.opacity(0.55))
                        .overlay {
                            Circle()
                                .strokeBorder(tint.opacity(0.85), lineWidth: 1.5)
                        }
                        .shadow(color: tint.opacity(0.28), radius: 14, y: 6)
                }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(symbol)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            if let syncError = state.syncError, !syncError.isEmpty {
                MessageBanner(text: syncError, tone: .error)
                    .padding(.horizontal, 24)
            }
            EmptyStateView(
                symbol: "sparkles",
                title: T("You've seen everyone nearby", "Ya viste a todas las personas cercanas"),
                message: state.lastFilterSummary.reasons.isEmpty
                    ? T("New people appear as they join VELORA in your area.",
                        "Aparecerán nuevas personas a medida que se unan a VELORA en tu zona.")
                    : filterExplanation,
                actionTitle: T("Reset seen & refresh", "Reiniciar vistas y refrescar")
            ) {
                state.resetSeenProfiles()
                Task { await state.refreshDirectory() }
            }
        }
    }

    /// Transparent explanation of why the feed is empty — never silently hides.
    private var filterExplanation: String {
        let reasons = state.lastFilterSummary.reasons
        var lines: [String] = []
        if let count = reasons[CompatibilityEngine.Rejection.distancePreference.rawValue] {
            lines.append(T("\(count) outside your distance", "\(count) fuera de tu distancia"))
        }
        if let count = reasons[CompatibilityEngine.Rejection.agePreference.rawValue] {
            lines.append(T("\(count) outside your age range", "\(count) fuera de tu rango de edad"))
        }
        if let count = reasons[CompatibilityEngine.Rejection.genderPreference.rawValue] {
            lines.append(T("\(count) don't match who you want to meet",
                           "\(count) no coinciden con a quién quieres conocer"))
        }
        if let count = reasons[CompatibilityEngine.Rejection.relationshipGoal.rawValue] {
            lines.append(T("\(count) look for a different kind of relationship",
                           "\(count) buscan otro tipo de relación"))
        }
        if let count = reasons[CompatibilityEngine.Rejection.zodiacStrict.rawValue] {
            lines.append(T("\(count) hidden by your strict zodiac filter",
                           "\(count) ocultos por tu filtro zodiacal estricto"))
        }
        if let count = reasons[CompatibilityEngine.Rejection.alreadySeen.rawValue] {
            lines.append(T("\(count) already reviewed", "\(count) ya revisados"))
        }
        return lines.joined(separator: " · ")
    }
}

// MARK: - Card

struct DiscoveryCard: View {
    let scored: AppState.ScoredCandidate
    var onOpen: () -> Void

    private var profile: Profile { scored.profile }
    private var cosmicMatch: Bool { scored.result.isStrongZodiacMatch }

    var body: some View {
        ZStack(alignment: .bottom) {
            ProfilePhotoView(profile: profile, cornerRadius: 30)

            LinearGradient(
                colors: cosmicMatch
                    ? [.clear, Color(red: 0.05, green: 0.08, blue: 0.28).opacity(0.55),
                       Color(red: 0.02, green: 0.04, blue: 0.16).opacity(0.96)]
                    : [.clear, Velora.inkDeep.opacity(0.55), Velora.inkDeep.opacity(0.96)],
                startPoint: .center, endPoint: .bottom
            )
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(profile.displayName)
                        .font(Velora.display(30, .medium))
                        .foregroundStyle(Velora.textPrimary)
                    if !profile.privacy.hideAge {
                        Text("\(profile.age)")
                            .font(Velora.display(24, .light))
                            .foregroundStyle(Velora.textSecondary)
                    }
                    Spacer()
                    CompatibilityRing(score: scored.result.overall, size: 50)
                }

                HStack(spacing: 8) {
                    VerifiedBadge(state: profile.verification)
                    if let sign = profile.publicSign {
                        ZodiacBadge(sign: sign, compact: true)
                    }
                    if cosmicMatch, let zodiac = scored.result.zodiac {
                        Label("\(zodiac)%", systemImage: "sparkles")
                            .font(Velora.label(12, .semibold))
                            .foregroundStyle(Color(red: 0.72, green: 0.82, blue: 1.0))
                    }
                    Label(profile.distanceLabel, systemImage: "location")
                        .font(Velora.label(12, .medium))
                        .foregroundStyle(Velora.textSecondary)
                }

                if !scored.result.sharedInterests.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(scored.result.sharedInterests.prefix(3)) { interest in
                            Chip(text: interest.localizedName, icon: interest.symbolName)
                        }
                    }
                }

                Text(scored.result.explanation)
                    .font(Velora.label(13, .regular))
                    .foregroundStyle(cosmicMatch
                        ? Color(red: 0.78, green: 0.86, blue: 1.0).opacity(0.92)
                        : Velora.goldSoft.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: onOpen) {
                    HStack {
                        Text(T("Open full profile", "Ver perfil completo"))
                        Image(systemName: "chevron.up")
                    }
                    .font(Velora.label(13, .semibold))
                    .foregroundStyle(Velora.textPrimary)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(PressableStyle())
            }
            .padding(20)
        }
        .clipShape(.rect(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(
                    cosmicMatch
                        ? Color(red: 0.45, green: 0.62, blue: 1.0).opacity(0.45)
                        : Velora.gold.opacity(0.18),
                    lineWidth: cosmicMatch ? 1.5 : 1
                )
        }
        .shadow(
            color: cosmicMatch
                ? Color(red: 0.2, green: 0.35, blue: 0.9).opacity(0.45)
                : .black.opacity(0.5),
            radius: cosmicMatch ? 28 : 24,
            y: 14
        )
    }
}

// MARK: - Filters sheet

struct FiltersSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var draft = DiscoveryPreferences()

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        PillGroup(title: T("I'd like to meet", "Quiero conocer a")) {
                            ForEach(Gender.allCases) { gender in
                                SelectablePill(title: gender.localizedName,
                                               isSelected: draft.interestedIn.contains(gender)) {
                                    if draft.interestedIn.contains(gender) {
                                        if draft.interestedIn.count > 1 { draft.interestedIn.remove(gender) }
                                    } else {
                                        draft.interestedIn.insert(gender)
                                    }
                                }
                            }
                        }
                        PillGroup(title: T("Looking for", "Busco")) {
                            Text(T("Choose up to 3", "Elige hasta 3"))
                                .font(Velora.label(12, .regular))
                                .foregroundStyle(Velora.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(RelationshipGoal.allCases) { goal in
                                SelectablePill(
                                    title: goal.localizedName,
                                    isSelected: draft.goals.contains(goal)
                                ) {
                                    draft.goals.toggleLookingFor(goal)
                                }
                            }
                        }
                        PreferenceControls(preferences: $draft)
                    }
                    .padding(20)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle(T("Filters", "Filtros"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Cancel", "Cancelar")) { dismiss() }
                        .foregroundStyle(Velora.textSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("Apply", "Aplicar")) {
                        Task {
                            await state.syncPreferencesToBackend(draft)
                            dismiss()
                        }
                    }
                    .foregroundStyle(Velora.gold)
                    .fontWeight(.semibold)
                    .disabled(state.isSyncing)
                }
            }
            .toolbarBackground(Velora.ink, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .onAppear { draft = state.preferences }
    }
}

// MARK: - Utilities

private struct DiscoverStampView: View {
    let title: String
    let color: Color
    let active: Bool
    let dragWidth: CGFloat

    var body: some View {
        let stamped: Text = Text(verbatim: title)
            .font(Velora.label(13, .bold))
            .tracking(2)
            .foregroundStyle(color)

        return stamped
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                RoundedRectangle(cornerRadius: 8).strokeBorder(color, lineWidth: 2)
            }
            .opacity(active ? min(CGFloat(1), abs(dragWidth) / CGFloat(110)) : 0)
            .rotationEffect(.degrees(active && dragWidth > 0 ? -8 : 8))
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

enum Haptics {
    enum Kind { case light, success, warning }

    static func tap(_ kind: Kind) {
        switch kind {
        case .light:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
}

