//
//  SettingsView.swift
//  VELORA
//
//  Profile, preferences, privacy, safety, purchase and account deletion.
//

import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var state

    @State private var showEditProfile: Bool = false
    @State private var showQuestionnaire: Bool = false
    @State private var showPaywall: Bool = false
    @State private var showDeleteConfirm: Bool = false
    @State private var legalDocument: LegalDocument?

    var body: some View {
        @Bindable var appState = state
        @Bindable var language = LanguageStore.shared

        ZStack {
            VeloraBackdrop()

            ScrollView {
                VStack(spacing: 18) {
                    profileHeader
                    accessCard

                    settingsGroup(T("Profile", "Perfil")) {
                        row(T("Edit profile", "Editar perfil"), symbol: "person.text.rectangle") {
                            showEditProfile = true
                        }
                        row(T("Compatibility questionnaire", "Cuestionario de compatibilidad"),
                            symbol: "list.bullet.rectangle",
                            detail: "\(Int(state.profile.questionnaire.completionRatio * 100))%") {
                            showQuestionnaire = true
                        }
                        NavigationLink {
                            PreferencesScreen()
                        } label: {
                            rowLabel(T("Discovery preferences", "Preferencias de descubrimiento"),
                                     symbol: "slider.horizontal.3")
                        }
                        NavigationLink {
                            ZodiacScreen()
                        } label: {
                            rowLabel(T("Zodiac & compatibility", "Zodiaco y compatibilidad"),
                                     symbol: "sparkles",
                                     detail: state.preferences.zodiac.mode.localizedName)
                        }
                    }

                    settingsGroup(T("Privacy & safety", "Privacidad y seguridad")) {
                        NavigationLink {
                            PrivacyScreen()
                        } label: {
                            rowLabel(T("Privacy controls", "Controles de privacidad"), symbol: "lock.shield")
                        }
                        NavigationLink {
                            BlockedScreen()
                        } label: {
                            rowLabel(T("Blocked people", "Personas bloqueadas"),
                                     symbol: "hand.raised",
                                     detail: "\(state.blockedProfileIDs.count)")
                        }
                        NavigationLink {
                            SecurityLogScreen()
                        } label: {
                            rowLabel(T("Security activity", "Actividad de seguridad"), symbol: "checkmark.shield")
                        }
                    }

                    settingsGroup(T("Language", "Idioma")) {
                        HStack(spacing: 10) {
                            ForEach(AppLanguage.allCases, id: \.self) { option in
                                SelectablePill(title: "\(option.flagSymbol)  \(option.nativeName)",
                                               isSelected: language.current == option) {
                                    language.current = option
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    settingsGroup(T("Legal", "Legal")) {
                        row(T("Terms of Service", "Términos del servicio"), symbol: "doc.text") {
                            legalDocument = .terms
                        }
                        row(T("Privacy Policy", "Política de privacidad"), symbol: "hand.raised.square") {
                            legalDocument = .privacy
                        }
                        row(T("Zodiac disclaimer", "Aviso sobre el zodiaco"), symbol: "info.circle") {
                            legalDocument = .zodiac
                        }
                    }

                    settingsGroup(T("Account", "Cuenta")) {
                        row(T("Sign out", "Cerrar sesión"), symbol: "arrow.right.square") {
                            state.signOut()
                        }
                        row(T("Delete my account", "Eliminar mi cuenta"),
                            symbol: "trash", destructive: true) {
                            showDeleteConfirm = true
                        }
                    }

                    if state.isUsingDemoData {
                        MessageBanner(
                            text: T("Demo directory active: the people you see are sample data, clearly separated from real services. Connect a backend before release.",
                                    "Directorio de demostración activo: las personas que ves son datos de ejemplo, separados de los servicios reales. Conecta un backend antes de publicar."),
                            tone: .info
                        )
                    }

                    Text("VELORA · \(Bundle.main.appVersionLabel)")
                        .font(Velora.label(11, .regular))
                        .foregroundStyle(Velora.textMuted)
                        .padding(.vertical, 20)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
        }
        .navigationTitle(T("Profile", "Perfil"))
        .toolbarBackground(Velora.ink, for: .navigationBar)
        .sheet(isPresented: $showEditProfile) { EditProfileView() }
        .sheet(isPresented: $showQuestionnaire) { QuestionnaireView() }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(item: $legalDocument) { document in LegalView(document: document) }
        .confirmationDialog(
            T("Delete your VELORA account?", "¿Eliminar tu cuenta de VELORA?"),
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button(T("Delete everything", "Eliminar todo"), role: .destructive) {
                Task {
                    let ok = await state.deleteAccountAsync()
                    if !ok, let err = state.syncError {
                        // Keep sheet messaging via syncError on settings if needed.
                        _ = err
                    }
                }
            }
            Button(T("Cancel", "Cancelar"), role: .cancel) {}
        } message: {
            Text(T("Your profile, matches and conversations are permanently removed. This cannot be undone.",
                   "Tu perfil, tus matches y tus conversaciones se eliminan permanentemente. Esto no se puede deshacer."))
        }
    }

    // MARK: Pieces

    private var profileHeader: some View {
        VeloraCard {
            HStack(spacing: 16) {
                AvatarView(profile: state.profile, size: 68)
                VStack(alignment: .leading, spacing: 5) {
                    Text(state.profile.displayName.isEmpty
                         ? T("Your profile", "Tu perfil")
                         : state.profile.displayName)
                        .font(Velora.display(22))
                        .foregroundStyle(Velora.textPrimary)
                    HStack(spacing: 8) {
                        Text("\(state.profile.age)")
                            .font(Velora.label(13, .regular))
                            .foregroundStyle(Velora.textSecondary)
                        if state.profile.zodiac.showSignOnProfile {
                            ZodiacBadge(sign: state.profile.sign, compact: true)
                        }
                    }
                    if state.profile.privacy.profilePaused {
                        Text(T("Profile paused — you're hidden from discovery",
                               "Perfil en pausa: estás oculto en el descubrimiento"))
                            .font(Velora.label(11, .medium))
                            .foregroundStyle(Velora.ember)
                    }
                }
                Spacer()
            }
        }
    }

    private var accessCard: some View {
        VeloraCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionEyebrow(text: T("Access", "Acceso"))
                switch state.purchases.accessState {
                case .lifetime:
                    Label(T("Lifetime access unlocked", "Acceso de por vida desbloqueado"),
                          systemImage: "infinity")
                        .font(Velora.label(15, .semibold))
                        .foregroundStyle(Velora.gold)
                case .trial(let days):
                    VStack(alignment: .leading, spacing: 10) {
                        Text(T("\(days) days left in your free trial",
                               "Te quedan \(days) días de prueba gratuita"))
                            .font(Velora.label(15, .semibold))
                            .foregroundStyle(Velora.textPrimary)
                        Button(T("Unlock forever · \(state.purchases.priceLabel)",
                                 "Desbloquear para siempre · \(state.purchases.priceLabel)")) {
                            showPaywall = true
                        }
                        .buttonStyle(GoldButtonStyle(filled: false))
                    }
                case .trialExpired:
                    VStack(alignment: .leading, spacing: 10) {
                        Text(T("Your free trial has ended", "Tu prueba gratuita terminó"))
                            .font(Velora.label(15, .semibold))
                            .foregroundStyle(Velora.ember)
                        Button(T("Unlock forever · \(state.purchases.priceLabel)",
                                 "Desbloquear para siempre · \(state.purchases.priceLabel)")) {
                            showPaywall = true
                        }
                        .buttonStyle(GoldButtonStyle())
                    }
                case .none:
                    VStack(alignment: .leading, spacing: 10) {
                        Text(T("Checking your access…", "Comprobando tu acceso…"))
                            .font(Velora.label(15, .semibold))
                            .foregroundStyle(Velora.textSecondary)
                        Button(T("Unlock forever · \(state.purchases.priceLabel)",
                                 "Desbloquear para siempre · \(state.purchases.priceLabel)")) {
                            showPaywall = true
                        }
                        .buttonStyle(GoldButtonStyle(filled: false))
                    }
                }
                Button(T("Restore purchase", "Restaurar compra")) {
                    Task { await state.purchases.restorePurchases() }
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
    }

    private func settingsGroup<Content: View>(
        _ title: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionEyebrow(text: title)
                .padding(.leading, 4)
            VStack(spacing: 2) {
                content()
            }
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Velora.surfaceRaised.opacity(0.6))
            }
        }
    }

    private func row(
        _ title: String, symbol: String, detail: String? = nil,
        destructive: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            rowLabel(title, symbol: symbol, detail: detail, destructive: destructive)
        }
        .buttonStyle(.plain)
    }

    private func rowLabel(
        _ title: String, symbol: String, detail: String? = nil, destructive: Bool = false
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(destructive ? Velora.ember : Velora.gold)
                .frame(width: 24)
            Text(title)
                .font(Velora.label(15, .regular))
                .foregroundStyle(destructive ? Velora.ember : Velora.textPrimary)
            Spacer()
            if let detail {
                Text(detail)
                    .font(Velora.label(13, .regular))
                    .foregroundStyle(Velora.textMuted)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Velora.textMuted)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

// MARK: - Sub screens

struct PreferencesScreen: View {
    @Environment(AppState.self) private var state
    @State private var draft = DiscoveryPreferences()

    var body: some View {
        ZStack {
            VeloraBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    MessageBanner(
                        text: T("These are mandatory filters. Compatibility scoring can reorder people, but never show someone outside them.",
                                "Son filtros obligatorios. La compatibilidad puede reordenar, pero nunca mostrar a alguien fuera de ellos."),
                        tone: .info
                    )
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
                            SelectablePill(title: goal.localizedName, isSelected: draft.goals.contains(goal)) {
                                draft.goals.toggleLookingFor(goal)
                            }
                        }
                    }
                    PreferenceControls(preferences: $draft)

                    Button(T("Show profiles I already reviewed", "Volver a ver perfiles ya revisados")) {
                        state.resetSeenProfiles()
                    }
                    .buttonStyle(GoldButtonStyle(filled: false))
                }
                .padding(20)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(T("Preferences", "Preferencias"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Velora.ink, for: .navigationBar)
        .onAppear { draft = state.preferences }
        .onDisappear {
            Task { await state.syncPreferencesToBackend(draft) }
        }
    }
}

struct ZodiacScreen: View {
    @Environment(AppState.self) private var state
    @State private var settings = ZodiacSettings()
    @State private var showOnProfile: Bool = true

    var body: some View {
        ZStack {
            VeloraBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VeloraCard {
                        HStack(spacing: 14) {
                            Text(state.profile.sign.glyph)
                                .font(.system(size: 34))
                                .foregroundStyle(Velora.goldSoft)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(state.profile.sign.localizedName)
                                    .font(Velora.display(20))
                                    .foregroundStyle(Velora.textPrimary)
                                Text("\(state.profile.sign.element.localizedName) · \(state.profile.sign.dateRangeDescription)")
                                    .font(Velora.label(12, .regular))
                                    .foregroundStyle(Velora.textSecondary)
                            }
                            Spacer()
                        }
                    }
                    ZodiacPreferenceControls(settings: $settings, showOnProfile: $showOnProfile)
                    Text(ZodiacCompatibility.disclaimer)
                        .font(Velora.label(12, .regular))
                        .foregroundStyle(Velora.textMuted)
                }
                .padding(20)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(T("Zodiac", "Zodiaco"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Velora.ink, for: .navigationBar)
        .onAppear {
            settings = state.preferences.zodiac
            showOnProfile = state.profile.zodiac.showSignOnProfile
        }
        .onDisappear {
            state.preferences.zodiac = settings
            state.profile.zodiac.showSignOnProfile = showOnProfile
            state.profile.zodiac.mode = settings.mode
        }
    }
}

struct PrivacyScreen: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var appState = state

        ZStack {
            VeloraBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    privacyToggle(
                        T("Pause my profile", "Pausar mi perfil"),
                        T("You stop appearing in discovery. Existing matches stay.",
                          "Dejas de aparecer en el descubrimiento. Tus matches se mantienen."),
                        isOn: $appState.profile.privacy.profilePaused
                    )
                    privacyToggle(
                        T("Hide my exact location", "Ocultar mi ubicación exacta"),
                        T("Others only see an approximate distance, never a precise position.",
                          "Los demás solo ven una distancia aproximada, nunca una posición precisa."),
                        isOn: $appState.profile.privacy.hideExactLocation
                    )
                    privacyToggle(
                        T("Hide my age", "Ocultar mi edad"),
                        T("Your age still applies to filters, it just isn't displayed.",
                          "Tu edad sigue aplicándose a los filtros, solo no se muestra."),
                        isOn: $appState.profile.privacy.hideAge
                    )
                    privacyToggle(
                        T("Incognito browsing", "Navegación de incógnito"),
                        T("Only people you show interest in can see you.",
                          "Solo te ven las personas en las que muestras interés."),
                        isOn: $appState.profile.privacy.incognito
                    )
                    privacyToggle(
                        T("Read receipts", "Confirmaciones de lectura"),
                        T("Let matches know when you've read their message.",
                          "Permite que tus matches sepan cuándo leíste su mensaje."),
                        isOn: $appState.profile.privacy.allowReadReceipts
                    )

                    Text(T("VELORA uploads approximate coordinates only for matching. Exact position is never shown to other users.",
                           "VELORA sube coordenadas aproximadas solo para el matching. La posición exacta nunca se muestra a otros usuarios."))
                        .font(Velora.label(12, .regular))
                        .foregroundStyle(Velora.textMuted)
                        .padding(.top, 10)
                }
                .padding(20)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(T("Privacy", "Privacidad"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Velora.ink, for: .navigationBar)
        .onDisappear {
            Task { await state.syncPrivacyToBackend() }
        }
    }

    private func privacyToggle(_ title: String, _ subtitle: String, isOn: Binding<Bool>) -> some View {
        VeloraCard(padding: 16) {
            Toggle(isOn: isOn) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Velora.label(15, .medium))
                        .foregroundStyle(Velora.textPrimary)
                    Text(subtitle)
                        .font(Velora.label(12, .regular))
                        .foregroundStyle(Velora.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Velora.gold)
        }
    }
}

struct BlockedScreen: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ZStack {
            VeloraBackdrop()
            if state.blockedProfileIDs.isEmpty {
                EmptyStateView(
                    symbol: "hand.raised",
                    title: T("Nobody is blocked", "No hay nadie bloqueado"),
                    message: T("People you block never appear in your feed and can't message you.",
                               "Las personas que bloqueas nunca aparecen en tu feed ni pueden escribirte.")
                )
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        Text(T("\(state.blockedProfileIDs.count) people blocked · \(state.reports.count) reports sent",
                               "\(state.blockedProfileIDs.count) personas bloqueadas · \(state.reports.count) reportes enviados"))
                            .font(Velora.label(14, .regular))
                            .foregroundStyle(Velora.textSecondary)
                            .padding(.top, 20)
                        Text(T("Blocks are permanent in this version and are also enforced by the backend once connected.",
                               "Los bloqueos son permanentes en esta versión y también se aplican en el backend cuando esté conectado."))
                            .font(Velora.label(12, .regular))
                            .foregroundStyle(Velora.textMuted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 30)
                    }
                }
            }
        }
        .navigationTitle(T("Blocked", "Bloqueados"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Velora.ink, for: .navigationBar)
    }
}

struct SecurityLogScreen: View {
    @Bindable private var log = SafetyLog.shared

    var body: some View {
        ZStack {
            VeloraBackdrop()
            if log.entries.isEmpty {
                EmptyStateView(
                    symbol: "checkmark.shield",
                    title: T("Nothing to review", "Nada que revisar"),
                    message: T("Security-relevant actions on your account appear here.",
                               "Aquí aparecen las acciones relevantes para la seguridad de tu cuenta.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(log.entries.reversed()) { entry in
                            HStack(spacing: 12) {
                                Image(systemName: "circle.fill")
                                    .font(.system(size: 5))
                                    .foregroundStyle(Velora.gold)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.event.rawValue)
                                        .font(Velora.label(14, .medium))
                                        .foregroundStyle(Velora.textPrimary)
                                    Text(entry.at.formatted(date: .abbreviated, time: .shortened))
                                        .font(Velora.label(11, .regular))
                                        .foregroundStyle(Velora.textMuted)
                                }
                                Spacer()
                            }
                            .padding(12)
                            .background {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.03))
                            }
                        }
                    }
                    .padding(20)
                }
            }
        }
        .navigationTitle(T("Security activity", "Actividad de seguridad"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Velora.ink, for: .navigationBar)
    }
}

extension Bundle {
    var appVersionLabel: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(version) (\(build))"
    }
}
