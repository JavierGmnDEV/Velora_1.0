//
//  OnboardingView.swift
//  VELORA
//
//  Profile creation. The feed stays locked until this is complete.
//

import SwiftUI

struct OnboardingView: View {
    @Environment(AppState.self) private var state

    @State private var step: Int = 0
    @State private var draft = Profile()
    @State private var preferences = DiscoveryPreferences()
    @State private var underageWarning: Bool = false
    @State private var finishError: String?
    @State private var showPhotoVerification = false
    @State private var isFinishing = false
    @State private var isLocating = false
    @State private var locationError: String?

    private let totalSteps = 7

    var body: some View {
        @Bindable var languageStore = LanguageStore.shared

        ZStack {
            VeloraBackdrop()

            VStack(spacing: 0) {
                progressBar
                    .padding(.horizontal, 24)
                    .padding(.top, 14)

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        stepContent
                    }
                    .padding(24)
                    .padding(.bottom, 30)
                }
                .scrollDismissesKeyboard(.interactively)

                footer
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            draft = state.profile
            preferences = state.preferences
            if let name = state.auth.session?.displayName, draft.displayName.isEmpty {
                draft.displayName = name
            }
        }
        .sheet(isPresented: $showPhotoVerification) {
            if VeloraFeatureFlags.selfieVerificationEnabled,
               let main = draft.photoNames.first,
               let image = ProfilePhotoStore.load(main) {
                PhotoVerificationSheet(
                    profileImage: image,
                    onVerified: {
                        draft.verification = .photoVerified
                        showPhotoVerification = false
                        SafetyLog.shared.record(.photoVerified, detail: "selfie-match")
                    },
                    onCancel: { showPhotoVerification = false }
                )
            }
        }
    }

    // MARK: Chrome

    private var progressBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button {
                    state.signOut()
                } label: {
                    Label(T("Back to start", "Ir al inicio"), systemImage: "house")
                        .font(Velora.label(14, .semibold))
                        .foregroundStyle(Velora.gold)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .disabled(isFinishing || state.isSyncing)
                .accessibilityLabel(T("Back to start", "Ir al inicio"))

                Spacer()

                Text("VELORA")
                    .font(Velora.display(14))
                    .tracking(4)
                    .foregroundStyle(Velora.gold.opacity(0.6))
            }

            SectionEyebrow(text: T("Step \(step + 1) of \(totalSteps)", "Paso \(step + 1) de \(totalSteps)"))
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(Velora.goldSheen)
                        .frame(width: geometry.size.width * CGFloat(step + 1) / CGFloat(totalSteps))
                }
            }
            .frame(height: 3)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: step)
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case 0: basicsStep
        case 1: identityStep
        case 2: photosStep
        case 3: interestsStep
        case 4: preferencesStep
        case 5: locationStep
        default: zodiacStep
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let finishError {
                MessageBanner(text: finishError, tone: .error)
            }

            HStack(spacing: 14) {
                if step > 0 {
                    Button(T("Back", "Atrás")) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { step -= 1 }
                    }
                    .buttonStyle(QuietButtonStyle())
                    .frame(width: 70)
                    .disabled(isFinishing)
                }
                Button {
                    advance()
                } label: {
                    if isFinishing || state.isSyncing {
                        ProgressView().tint(Velora.inkDeep)
                            .frame(maxWidth: .infinity, minHeight: 54)
                    } else {
                        Text(step == totalSteps - 1 ? T("Enter VELORA", "Entrar en VELORA") : T("Continue", "Continuar"))
                    }
                }
                .buttonStyle(GoldButtonStyle())
                .disabled(!canAdvance || isFinishing || state.isSyncing)
                .opacity(canAdvance && !isFinishing ? 1 : 0.45)
            }
        }
    }

    private var canAdvance: Bool {
        switch step {
        case 0:
            !draft.displayName.trimmingCharacters(in: .whitespaces).isEmpty && draft.isAdult
        case 2:
            !draft.photoNames.isEmpty
                && (!VeloraFeatureFlags.selfieVerificationEnabled || draft.verification.isVerified)
        case 3:
            draft.interests.count >= 3
                && !draft.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        default:
            true
        }
    }

    private func advance() {
        finishError = nil
        guard draft.isAdult else {
            underageWarning = true
            return
        }
        if step < totalSteps - 1 {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { step += 1 }
            return
        }

        // Last step — commit and unlock the main app.
        draft.zodiac.mode = preferences.zodiac.mode
        // Ensure profile meets the completeness contract used elsewhere.
        if draft.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            finishError = T(
                "Add a short bio in the interests step before entering VELORA.",
                "Añade una bio breve en el paso de intereses antes de entrar en VELORA."
            )
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { step = 3 }
            return
        }
        if draft.interests.count < 3 {
            finishError = T(
                "Pick at least three interests before entering VELORA.",
                "Elige al menos tres intereses antes de entrar en VELORA."
            )
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { step = 3 }
            return
        }
        if draft.photoNames.isEmpty {
            finishError = T(
                "Add at least one profile photo before entering VELORA.",
                "Añade al menos una foto de perfil antes de entrar en VELORA."
            )
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { step = 2 }
            return
        }
        if VeloraFeatureFlags.selfieVerificationEnabled, !draft.verification.isVerified {
            finishError = T(
                "Add a face photo and complete selfie verification before entering VELORA.",
                "Añade una foto de tu cara y completa la verificación con selfie antes de entrar en VELORA."
            )
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { step = 2 }
            return
        }

        Task {
            isFinishing = true
            defer { isFinishing = false }
            do {
                try await state.completeOnboardingToBackend(profile: draft, preferences: preferences)
            } catch {
                finishError = error.localizedDescription
            }
        }
    }

    // MARK: Steps

    private var basicsStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(
                title: T("Let's start with you", "Empecemos contigo"),
                subtitle: T("This is how people will see you on VELORA.",
                            "Así te verán las personas en VELORA.")
            )

            VeloraField(title: T("Display name", "Nombre visible"),
                        text: Binding(get: { draft.displayName }, set: { draft.displayName = $0 }),
                        symbol: "person")

            VStack(alignment: .leading, spacing: 10) {
                SectionEyebrow(text: T("Date of birth", "Fecha de nacimiento"))
                DatePicker(
                    "",
                    selection: Binding(get: { draft.birthDate }, set: { draft.birthDate = $0 }),
                    in: ...Date(),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                .tint(Velora.gold)
                .environment(\.locale, LanguageStore.shared.current.locale)

                HStack(spacing: 10) {
                    Text(T("Age", "Edad") + ": \(draft.age)")
                        .font(Velora.label(14, .medium))
                        .foregroundStyle(draft.isAdult ? Velora.textSecondary : Velora.ember)
                    if draft.isAdult {
                        ZodiacBadge(sign: draft.sign)
                    }
                }
            }

            if !draft.isAdult || underageWarning {
                MessageBanner(
                    text: T("VELORA is only for people aged 18 and over.",
                            "VELORA es solo para personas mayores de 18 años."),
                    tone: .error
                )
            }

            Text(T("Your birth date is used for your age and to calculate your zodiac sign. Your exact date is never shown to other people.",
                   "Tu fecha de nacimiento se usa para tu edad y para calcular tu signo. Nunca se muestra la fecha exacta a otras personas."))
                .font(Velora.label(12, .regular))
                .foregroundStyle(Velora.textMuted)
        }
    }

    private var identityStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            StepHeader(
                title: T("Who you are, who you'd like to meet",
                         "Quién eres y a quién quieres conocer"),
                subtitle: T("These are mandatory filters. We never show you outside them.",
                            "Son filtros obligatorios. Nunca te mostramos fuera de ellos.")
            )

            PillGroup(title: T("I am", "Soy")) {
                ForEach(Gender.allCases) { gender in
                    SelectablePill(title: gender.localizedName, isSelected: draft.gender == gender) {
                        draft.gender = gender
                    }
                }
            }

            PillGroup(title: T("I'd like to meet", "Quiero conocer a")) {
                ForEach(Gender.allCases) { gender in
                    SelectablePill(
                        title: gender.localizedName,
                        isSelected: preferences.interestedIn.contains(gender)
                    ) {
                        if preferences.interestedIn.contains(gender) {
                            if preferences.interestedIn.count > 1 { preferences.interestedIn.remove(gender) }
                        } else {
                            preferences.interestedIn.insert(gender)
                        }
                    }
                }
            }

            PillGroup(title: T("I'm looking for", "Busco")) {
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
                        preferences.goals = draft.goals
                    }
                }
            }
        }
    }

    private var photosStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(
                title: T("Your photos", "Tus fotos"),
                subtitle: T("A clear face shot as cover works best. Tap + to fill the next slot.",
                            "Una foto clara de tu cara como portada funciona mejor. Toca + para el siguiente hueco.")
            )

            ProfilePhotoGrid(
                photoNames: Binding(
                    get: { draft.photoNames },
                    set: { draft.photoNames = $0 }
                ),
                onChanged: {
                    if VeloraFeatureFlags.selfieVerificationEnabled,
                       draft.verification.isVerified {
                        draft.verification = .unverified
                    }
                }
            )

            if draft.photoNames.isEmpty {
                MessageBanner(
                    text: T("Cover photo required — face clearly visible.",
                            "Portada obligatoria: que se vea bien la cara."),
                    tone: .info
                )
            }

            if VeloraFeatureFlags.selfieVerificationEnabled {
                if draft.verification.isVerified {
                    MessageBanner(
                        text: T("Photo verified. You're good to continue.",
                                "Foto verificada. Ya puedes continuar."),
                        tone: .success
                    )
                } else if !draft.photoNames.isEmpty {
                    MessageBanner(
                        text: T("Next: take a selfie so we can confirm the photo is really you.",
                                "Siguiente: tómate un selfie para confirmar que la foto eres tú."),
                        tone: .info
                    )
                }

                Button {
                    showPhotoVerification = true
                } label: {
                    HStack {
                        Image(systemName: draft.verification.isVerified ? "checkmark.seal.fill" : "camera.viewfinder")
                        Text(draft.verification.isVerified
                             ? T("Verified — tap to re-check", "Verificado — tocar para repetir")
                             : T("Verify with a live selfie", "Verificar con un selfie en vivo"))
                        Spacer()
                    }
                }
                .buttonStyle(GoldButtonStyle(filled: !draft.verification.isVerified))
                .disabled(draft.photoNames.isEmpty)
                .opacity(draft.photoNames.isEmpty ? 0.45 : 1)

                Text(T("We only use the selfie to compare faces on your device. It is not shown on your profile.",
                       "Solo usamos el selfie para comparar rostros en tu dispositivo. No se muestra en tu perfil."))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)
            }
        }
    }

    private var interestsStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(
                title: T("What fills your week?", "¿Qué llena tu semana?"),
                subtitle: T("Pick at least three. Shared interests carry the most weight in your match score.",
                            "Elige al menos tres. Los intereses en común son lo que más pesa en tu compatibilidad.")
            )

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 10)], spacing: 10) {
                ForEach(Interest.allCases) { interest in
                    Button {
                        if draft.interests.contains(interest) {
                            draft.interests.remove(interest)
                        } else if draft.interests.count < 8 {
                            draft.interests.insert(interest)
                        }
                    } label: {
                        Chip(text: interest.localizedName,
                             icon: interest.symbolName,
                             highlighted: draft.interests.contains(interest))
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionEyebrow(text: T("About you", "Sobre ti"))
                TextEditor(text: Binding(get: { draft.bio }, set: { draft.bio = String($0.prefix(300)) }))
                    .scrollContentBackground(.hidden)
                    .frame(height: 110)
                    .padding(12)
                    .font(Velora.label(15, .regular))
                    .foregroundStyle(Velora.textPrimary)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(
                                        draft.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                            ? Velora.ember.opacity(0.45)
                                            : Velora.hairline.opacity(0.4),
                                        lineWidth: 1
                                    )
                            }
                    }
                Text(draft.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? T("Required · \(draft.bio.count)/300", "Obligatorio · \(draft.bio.count)/300")
                     : "\(draft.bio.count)/300")
                    .font(Velora.label(11, .regular))
                    .foregroundStyle(
                        draft.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? Velora.ember
                            : Velora.textMuted
                    )
            }

            VeloraField(title: T("Occupation (optional)", "Ocupación (opcional)"),
                        text: Binding(get: { draft.occupation }, set: { draft.occupation = $0 }),
                        symbol: "briefcase")

            Toggle(isOn: Binding(get: { draft.showOccupation }, set: { draft.showOccupation = $0 })) {
                Text(T("Show my occupation", "Mostrar mi ocupación"))
                    .font(Velora.label(14, .regular))
                    .foregroundStyle(Velora.textSecondary)
            }
            .tint(Velora.gold)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionEyebrow(text: T("Height", "Altura"))
                    Spacer()
                    Text("\(draft.heightCm) cm")
                        .font(Velora.display(16))
                        .foregroundStyle(Velora.gold)
                }
                Slider(
                    value: Binding(
                        get: { Double(draft.heightCm) },
                        set: { draft.heightCm = Int($0.rounded()) }
                    ),
                    in: 120...250,
                    step: 1
                )
                .tint(Velora.gold)
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionEyebrow(text: T("Religion", "Religión"))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ProfileReligion.allCases) { religion in
                            SelectablePill(
                                title: religion.localizedName,
                                isSelected: draft.religion == religion
                            ) {
                                draft.religion = religion
                            }
                        }
                    }
                }
            }
        }
    }

    private var preferencesStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            StepHeader(
                title: T("Your non-negotiables", "Tus condiciones"),
                subtitle: T("Nobody outside these limits will ever appear in your feed.",
                            "Nadie fuera de estos límites aparecerá en tu feed.")
            )
            PreferenceControls(preferences: $preferences)
        }
    }

    private var locationStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            StepHeader(
                title: T("Where are you?", "¿Dónde estás?"),
                subtitle: T("We use approximate location to show people near you. Your exact coordinates are never shown to anyone.",
                            "Usamos una ubicación aproximada para mostrar gente cerca. Tus coordenadas exactas nunca se muestran a nadie.")
            )

            VeloraField(
                title: T("City", "Ciudad"),
                text: Binding(get: { draft.cityLabel }, set: { draft.cityLabel = $0 }),
                symbol: "mappin.and.ellipse"
            )

            Button {
                Task { await requestLocationForDraft() }
            } label: {
                HStack {
                    if isLocating {
                        ProgressView().tint(Velora.inkDeep)
                    } else {
                        Image(systemName: "location.fill")
                        Text(T("Use my current location", "Usar mi ubicación actual"))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GoldButtonStyle(filled: false))
            .disabled(isLocating)

            if let locationError {
                MessageBanner(text: locationError, tone: .error)
            } else if draft.lastLatitude != nil {
                MessageBanner(
                    text: T("Location ready. You can still edit the city label above.",
                            "Ubicación lista. Puedes editar la ciudad arriba."),
                    tone: .info
                )
            }

            Text(T("If you deny permission, enter your city manually. Discovery works best with a real location.",
                   "Si deniegas el permiso, escribe tu ciudad. El descubrimiento funciona mejor con ubicación real."))
                .font(Velora.label(12, .regular))
                .foregroundStyle(Velora.textMuted)
        }
    }

    private var zodiacStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            StepHeader(
                title: T("Astrology, your way", "La astrología, a tu manera"),
                subtitle: T("Completely optional — and it never overrides the filters you just set.",
                            "Totalmente opcional, y nunca anula los filtros que acabas de configurar.")
            )

            VeloraCard {
                HStack(spacing: 14) {
                    Text(draft.sign.glyph)
                        .font(.system(size: 34))
                        .foregroundStyle(Velora.goldSoft)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.sign.localizedName)
                            .font(Velora.display(20))
                            .foregroundStyle(Velora.textPrimary)
                        Text("\(draft.sign.element.localizedName) · \(draft.sign.dateRangeDescription)")
                            .font(Velora.label(13, .regular))
                            .foregroundStyle(Velora.textSecondary)
                    }
                    Spacer()
                }
            }

            ZodiacPreferenceControls(
                settings: Binding(get: { preferences.zodiac }, set: { preferences.zodiac = $0 }),
                showOnProfile: Binding(get: { draft.zodiac.showSignOnProfile },
                                       set: { draft.zodiac.showSignOnProfile = $0 })
            )

            Text(ZodiacCompatibility.disclaimer)
                .font(Velora.label(12, .regular))
                .foregroundStyle(Velora.textMuted)
        }
    }

    private func requestLocationForDraft() async {
        locationError = nil
        isLocating = true
        defer { isLocating = false }
        do {
            let fix = try await LocationService.shared.requestOneShot()
            draft.lastLatitude = fix.latitude
            draft.lastLongitude = fix.longitude
            draft.lastLocationAccuracyM = fix.accuracyM
            if let city = fix.cityLabel, !city.isEmpty {
                draft.cityLabel = city
            }
        } catch {
            locationError = error.localizedDescription
        }
    }
}

// MARK: - Shared building blocks

struct StepHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Velora.display(30))
                .foregroundStyle(Velora.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(Velora.label(14, .regular))
                .foregroundStyle(Velora.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PillGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionEyebrow(text: title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                content
            }
        }
    }
}

/// Mandatory-preference editor shared by onboarding and settings.
struct PreferenceControls: View {
    @Binding var preferences: DiscoveryPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionEyebrow(text: T("Age range", "Rango de edad"))
                    Spacer()
                    Text("\(preferences.minAge) – \(preferences.maxAge)")
                        .font(Velora.display(16))
                        .foregroundStyle(Velora.gold)
                }
                HStack(spacing: 12) {
                    Slider(value: Binding(
                        get: { Double(preferences.minAge) },
                        set: { preferences.minAge = min(Int($0), preferences.maxAge - 1) }
                    ), in: 18...79, step: 1)
                    Slider(value: Binding(
                        get: { Double(preferences.maxAge) },
                        set: { preferences.maxAge = max(Int($0), preferences.minAge + 1) }
                    ), in: 19...80, step: 1)
                }
                .tint(Velora.gold)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionEyebrow(text: T("Maximum distance", "Distancia máxima"))
                    Spacer()
                    Text(DistanceUnits.format(km: preferences.maxDistanceKm))
                        .font(Velora.display(16))
                        .foregroundStyle(Velora.gold)
                }
                Slider(value: Binding(
                    get: { DistanceUnits.sliderValue(fromKilometers: preferences.maxDistanceKm) },
                    set: { preferences.maxDistanceKm = DistanceUnits.kilometers(fromSlider: $0) }
                ), in: DistanceUnits.sliderRange, step: 1)
                .tint(Velora.gold)
                Text(
                    DistanceUnits.usesMetric
                        ? T("Shown in kilometres for your region.", "Se muestra en kilómetros según tu región.")
                        : T("Shown in miles for your region.", "Se muestra en millas según tu región.")
                )
                    .font(Velora.label(11, .regular))
                    .foregroundStyle(Velora.textMuted)
            }

            PillGroup(title: T("Sort profiles by", "Ordenar perfiles por")) {
                ForEach(DiscoveryPreferences.SortMode.allCases) { mode in
                    SelectablePill(title: mode.localizedName, isSelected: preferences.sortMode == mode) {
                        preferences.sortMode = mode
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                SectionEyebrow(text: T("Safety filters", "Filtros de seguridad"))
                Toggle(isOn: $preferences.verifiedOnly) {
                    Text(T("Verified profiles only", "Solo perfiles verificados"))
                        .font(Velora.label(14, .regular))
                        .foregroundStyle(Velora.textPrimary)
                }
                .tint(Velora.gold)
                Toggle(isOn: $preferences.appleOnly) {
                    Text(T("Apple Sign-In users only", "Solo usuarios con Apple"))
                        .font(Velora.label(14, .regular))
                        .foregroundStyle(Velora.textPrimary)
                }
                .tint(Velora.gold)
            }

            VStack(alignment: .leading, spacing: 12) {
                SectionEyebrow(text: T("Dealbreakers", "Tratos innegociables"))
                ForEach(DealbreakerKey.allCases) { key in
                    Toggle(isOn: Binding(
                        get: { preferences.isDealbreakerEnabled(key) },
                        set: { preferences.setDealbreaker(key, enabled: $0) }
                    )) {
                        Text(key.localizedExcludeTitle)
                            .font(Velora.label(14, .regular))
                            .foregroundStyle(Velora.textPrimary)
                    }
                    .tint(Velora.gold)
                }
            }

            Text(T("Sorting changes the order only. It can never show someone outside your mandatory filters.",
                   "El orden solo cambia la secuencia. Nunca mostrará a alguien fuera de tus filtros obligatorios."))
                .font(Velora.label(12, .regular))
                .foregroundStyle(Velora.textMuted)
        }
    }
}

/// Zodiac configuration shared by onboarding and settings.
struct ZodiacPreferenceControls: View {
    @Binding var settings: ZodiacSettings
    @Binding var showOnProfile: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Toggle(isOn: $showOnProfile) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("Show my sign on my profile", "Mostrar mi signo en mi perfil"))
                        .font(Velora.label(15, .medium))
                        .foregroundStyle(Velora.textPrimary)
                    Text(T("Others only see affinity with you if this is on.",
                           "Los demás solo ven afinidad contigo si esto está activo."))
                        .font(Velora.label(12, .regular))
                        .foregroundStyle(Velora.textMuted)
                }
            }
            .tint(Velora.gold)

            VStack(alignment: .leading, spacing: 10) {
                SectionEyebrow(text: T("How much should it matter?", "¿Cuánto debe importar?"))
                ForEach(ZodiacPreferenceMode.allCases) { mode in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { settings.mode = mode }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: settings.mode == mode ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(settings.mode == mode ? Velora.gold : Velora.textMuted)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(mode.localizedName)
                                    .font(Velora.label(15, .medium))
                                    .foregroundStyle(Velora.textPrimary)
                                Text(mode.localizedDetail)
                                    .font(Velora.label(12, .regular))
                                    .foregroundStyle(Velora.textMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.white.opacity(settings.mode == mode ? 0.07 : 0.03))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            if settings.mode != .off {
                VStack(alignment: .leading, spacing: 10) {
                    SectionEyebrow(text: T("Preferred elements", "Elementos preferidos"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], spacing: 8) {
                        ForEach(ZodiacElement.allCases, id: \.self) { element in
                            Button {
                                toggle(element)
                            } label: {
                                Chip(text: element.localizedName,
                                     icon: element.symbolName,
                                     highlighted: settings.preferredElements.contains(element))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    SectionEyebrow(text: T("Preferred signs", "Signos preferidos"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(ZodiacSign.allCases) { sign in
                            Button {
                                toggle(sign)
                            } label: {
                                Chip(text: "\(sign.glyph)  \(sign.localizedName)",
                                     highlighted: settings.preferredSigns.contains(sign))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .transition(.opacity)
            }

            if settings.mode == .strict {
                MessageBanner(
                    text: T("Strict mode hides everyone outside your selection — even highly compatible people.",
                            "El modo estricto oculta a todos fuera de tu selección, incluso a personas muy compatibles."),
                    tone: .info
                )
            }
        }
    }

    private func toggle(_ element: ZodiacElement) {
        if settings.preferredElements.contains(element) {
            settings.preferredElements.remove(element)
        } else {
            settings.preferredElements.insert(element)
        }
    }

    private func toggle(_ sign: ZodiacSign) {
        if settings.preferredSigns.contains(sign) {
            settings.preferredSigns.remove(sign)
        } else {
            settings.preferredSigns.insert(sign)
        }
    }
}
