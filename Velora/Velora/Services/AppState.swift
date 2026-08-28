//
//  AppState.swift
//  VELORA
//
//  Root application store. Owns session, profile, preferences, the discovery
//  deck, matches and safety state, and persists them locally.
//
//  BACKEND INTEGRATION
//  Everything here is written against small seams so a server can be dropped in:
//    • people          → `DirectoryService` (swap `SampleDirectory` → `RemoteDirectory`)
//    • time windows    → `ServerClock` (call `sync(serverDate:)` on each response)
//    • purchases       → `PurchaseService` (StoreKit + server receipt validation)
//    • safety/audit    → `SafetyLog` (mirror entries to the backend)
//  Persistence below is a local cache, not the source of truth.
//

import Foundation
import SwiftUI

@Observable
final class AppState {
    // MARK: Services
    let auth = AuthService()
    let purchases = PurchaseService()
    private(set) var directory: DirectoryService

    // MARK: Persisted user state
    var profile: Profile {
        didSet { persist() }
    }
    var preferences: DiscoveryPreferences {
        didSet {
            persist()
            rebuildDeck()
        }
    }
    var hasAcceptedLegal: Bool {
        didSet { persist() }
    }
    var hasCompletedOnboarding: Bool {
        didSet { persist() }
    }

    // MARK: Runtime state
    private(set) var candidates: [DirectoryCandidate] = []
    private(set) var deck: [ScoredCandidate] = []
    private(set) var matches: [Match] = []
    private(set) var seenProfileIDs: Set<UUID> = []
    private(set) var likedProfileIDs: Set<UUID> = []
    private(set) var blockedProfileIDs: Set<UUID> = []
    private(set) var reports: [SafetyReport] = []
    private(set) var lastFilterSummary: FilterSummary = .init(total: 0, shown: 0, reasons: [:])
    var authError: String?
    var isAuthenticating: Bool = false
    var syncError: String?
    var isSyncing: Bool = false
    /// Bumps when auth session changes so root UI always refreshes.
    private(set) var sessionTick: Int = 0

    func noteSessionChanged() {
        sessionTick += 1
    }

    /// Newest match to celebrate with the "It's a match" overlay.
    var pendingMatchCelebration: Match?

    struct ScoredCandidate: Identifiable, Sendable {
        var id: UUID { candidate.profile.id }
        let candidate: DirectoryCandidate
        let result: CompatibilityResult

        var profile: Profile { candidate.profile }
    }

    struct FilterSummary: Sendable {
        let total: Int
        let shown: Int
        let reasons: [String: Int]
    }

    var isUsingDemoData: Bool { !directory.isLive }

    // MARK: Init

    init(directory: DirectoryService? = nil) {
        // Con token → backend live; sin token → demo local.
        if let directory {
            self.directory = directory
        } else if AuthTokenStore.accessToken != nil {
            self.directory = RemoteDirectory()
        } else {
            self.directory = SampleDirectory()
        }
        let cache = PersistedState.load()
        self.profile = cache?.profile ?? Profile()
        self.preferences = cache?.preferences ?? DiscoveryPreferences()
        self.hasAcceptedLegal = cache?.hasAcceptedLegal ?? false
        self.hasCompletedOnboarding = cache?.hasCompletedOnboarding ?? false
        self.matches = cache?.matches ?? []
        self.seenProfileIDs = cache?.seenProfileIDs ?? []
        self.likedProfileIDs = cache?.likedProfileIDs ?? []
        self.blockedProfileIDs = cache?.blockedProfileIDs ?? []
    }

    // MARK: Lifecycle

    func bootstrap() async {
        ServerClock.shared.tick()
        if AuthTokenStore.shouldRefreshAccessToken {
            do {
                try await VeloraApiClient.refreshSession()
            } catch {
                syncError = error.localizedDescription
            }
        }
        await purchases.loadProducts()
        await purchases.syncEntitlementWithBackend(startTrialIfNeeded: true)
        PushNotificationService.requestAuthorizationAndRegister()
        PushNotificationService.registerWithBackendIfPossible()
        await refreshDirectory()
        evaluateMatchLifecycles()
        startRealtimeIfNeeded()
    }

    /// Switch discovery source after a successful backend login.
    func useBackendDirectory() {
        directory = RemoteDirectory()
    }

    func refreshDirectory() async {
        do {
            candidates = try await directory.candidates()
            syncError = nil
        } catch {
            candidates = []
            syncError = error.localizedDescription
        }
        rebuildDeck()
    }

    #if DEBUG
    func signInWithDevBackend(deviceId: String? = nil, email: String? = nil) async {
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }
        do {
            _ = try await auth.signInWithDevBackend(deviceId: deviceId, email: email)
            useBackendDirectory()
            // Tras --reset en el server, el cache local de seen/likes deja el feed vacío.
            seenProfileIDs.removeAll()
            likedProfileIDs.removeAll()
            matches = []
            if deviceId == VeloraConfig.testerDeviceId || email == VeloraConfig.testerEmail {
                hasCompletedOnboarding = true
                profile.displayName = "Javier"
                profile.gender = .man
                profile.bio = profile.bio.isEmpty ? "Tester principal de Velora." : profile.bio
                profile.cityLabel = profile.cityLabel.isEmpty ? "Miami" : profile.cityLabel
            }
            await purchases.syncEntitlementWithBackend(startTrialIfNeeded: true)
            PushNotificationService.requestAuthorizationAndRegister()
            PushNotificationService.registerWithBackendIfPossible()
            await hydrateSessionFromBackend()
            await refreshDirectory()
            await refreshMatchesFromBackend()
            await refreshInboxFromBackend()
            startRealtimeIfNeeded()
            sessionTick += 1
            persist()
        } catch {
            authError = error.localizedDescription
        }
    }

    func signInAsTesterJavier() async {
        await signInWithDevBackend(
            deviceId: VeloraConfig.testerDeviceId,
            email: VeloraConfig.testerEmail
        )
    }

    /// Create account with email/password, then attach the same identity on the backend.
    func registerWithEmail(email: String, password: String) async throws {
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }

        _ = try auth.signUp(email: email, password: password)
        purchases.startTrialIfNeeded()
        sessionTick += 1
        SafetyLog.shared.record(.signIn, detail: "provider=email-signup")

        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        await attachBackendSession(email: normalized)
    }

    /// Sign in with email/password and reconnect to the backend user for that email.
    func signInWithEmail(email: String, password: String) async throws {
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }

        _ = try auth.signIn(email: email, password: password)
        purchases.startTrialIfNeeded()
        sessionTick += 1
        SafetyLog.shared.record(.signIn, detail: "provider=email")

        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        await attachBackendSession(email: normalized)
    }

    private func attachBackendSession(email: String) async {
        let deviceId = AuthService.backendDeviceId(forEmail: email)
        do {
            _ = try await auth.signInWithDevBackend(deviceId: deviceId, email: email)
            useBackendDirectory()
            sessionTick += 1
            await purchases.syncEntitlementWithBackend(startTrialIfNeeded: true)
            PushNotificationService.requestAuthorizationAndRegister()
            PushNotificationService.registerWithBackendIfPossible()
            await hydrateSessionFromBackend()
            await refreshDirectory()
            await refreshMatchesFromBackend()
            await refreshInboxFromBackend()
            startRealtimeIfNeeded()
            persist()
        } catch {
            // Cuenta local ya válida; el API puede estar caído.
            syncError = error.localizedDescription
            directory = SampleDirectory()
            persist()
        }
    }

    #endif

    /// Rehydrate profile / prefs / privacy / onboarding from the API after login.
    func hydrateSessionFromBackend() async {
        guard AuthTokenStore.accessToken != nil else { return }
        do {
            if let token = AuthTokenStore.accessToken {
                _ = try? await VeloraApiClient.fetchMe(accessToken: token)
            }
            let remote = try await VeloraApiClient.fetchMyProfile()
            applyMyProfile(remote)
            if let prefs = try? await VeloraApiClient.fetchPreferences() {
                applyPreferences(prefs)
            }
            if let privacy = try? await VeloraApiClient.fetchPrivacy() {
                profile.privacy = privacy.toSettings()
            }
            syncError = nil
            persist()
        } catch {
            // Soft-fail: local cache remains.
            syncError = error.localizedDescription
        }
    }

    private func applyMyProfile(_ remote: VeloraApiClient.MyProfileDTO) {
        if let name = remote.displayName, !name.isEmpty {
            profile.displayName = name
        }
        if let birth = remote.birthDate {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyy-MM-dd"
            if let date = formatter.date(from: birth) {
                profile.birthDate = date
            }
        } else if let age = remote.age {
            profile.birthDate = Calendar.gregorianUTC.date(byAdding: .year, value: -age, to: Date()) ?? profile.birthDate
        }
        if let gender = remote.gender {
            profile.gender = Gender.fromApi(gender)
        }
        if let bio = remote.bio {
            profile.bio = bio
        }
        if let city = remote.cityDisplay {
            profile.cityLabel = city
        }
        if let occupation = remote.occupation {
            profile.occupation = occupation
        }
        if let showOccupation = remote.showOccupation {
            profile.showOccupation = showOccupation
        }
        if let height = remote.heightCm {
            profile.heightCm = height
        }
        profile.religion = ProfileReligion.fromApi(remote.religion)
        if let looking = remote.lookingFor {
            profile.goals = RelationshipGoal.fromApi(looking)
        }
        if let interests = remote.interests {
            profile.interests = Interest.fromApi(interests)
        }
        if remote.verificationStatus == "approved" {
            profile.verification = .photoVerified
        }
        if remote.onboardingCompletedAt != nil {
            hasCompletedOnboarding = true
        }
        if let id = UUID(uuidString: remote.userId) {
            profile.id = id
        }
        if let showZodiac = remote.showZodiacSign {
            profile.zodiac.showSignOnProfile = showZodiac
        }
    }

    private func applyPreferences(_ remote: VeloraApiClient.PreferencesDTO) {
        if let interested = remote.interestedIn, !interested.isEmpty {
            preferences.interestedIn = Set(interested.map { Gender.fromApi($0) })
        }
        if let minAge = remote.minAge { preferences.minAge = minAge }
        if let maxAge = remote.maxAge { preferences.maxAge = maxAge }
        if let maxDistance = remote.maxDistanceKm { preferences.maxDistanceKm = maxDistance }
        if let looking = remote.lookingFor {
            preferences.goals = RelationshipGoal.fromApi(looking)
        }
        if let verifiedOnly = remote.verifiedOnly { preferences.verifiedOnly = verifiedOnly }
        if let appleOnly = remote.appleOnly { preferences.appleOnly = appleOnly }
        if let dealbreakers = remote.dealbreakers { preferences.dealbreakers = dealbreakers }
        if let mode = remote.zodiacMode, let parsed = ZodiacPreferenceMode(rawValue: mode) {
            preferences.zodiac.mode = parsed
            profile.zodiac.mode = parsed
        }
        if let signs = remote.preferredZodiacSigns {
            preferences.zodiac.preferredSigns = Set(signs.compactMap(ZodiacSign.init(rawValue:)))
        }
        if let elements = remote.preferredZodiacElements {
            preferences.zodiac.preferredElements = Set(elements.compactMap(ZodiacElement.init(rawValue:)))
        }
        if let sort = remote.sortMode, let parsed = DiscoveryPreferences.SortMode(rawValue: sort) {
            preferences.sortMode = parsed
        }
    }

    func syncPrivacyToBackend() async {
        guard AuthTokenStore.accessToken != nil else {
            persist()
            return
        }
        do {
            let saved = try await VeloraApiClient.putPrivacy(profile.privacy)
            profile.privacy = saved.toSettings()
            syncError = nil
            persist()
        } catch {
            syncError = error.localizedDescription
        }
    }

    /// Push onboarding profile + photos + prefs + location to the server, then unlock the app.
    func completeOnboardingToBackend(profile: Profile, preferences: DiscoveryPreferences) async throws {
        guard AuthTokenStore.accessToken != nil else {
            // Sin token: solo local (no debería pasar si el registro enlazó el API).
            self.profile = profile
            self.preferences = preferences
            hasCompletedOnboarding = true
            rebuildDeck()
            persist()
            return
        }

        isSyncing = true
        syncError = nil
        defer { isSyncing = false }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let birthStr = formatter.string(from: profile.birthDate)

        var profile = profile

        try await VeloraApiClient.putProfile(
            displayName: profile.displayName,
            birthDate: birthStr,
            gender: profile.gender.apiValue,
            bio: profile.bio,
            cityDisplay: profile.cityLabel.isEmpty ? "Unknown" : profile.cityLabel,
            occupation: profile.occupation,
            showOccupation: profile.showOccupation,
            heightCm: min(250, max(120, profile.heightCm)),
            lookingFor: profile.goals.apiLookingFor,
            religion: profile.religion.rawValue,
            interests: profile.interests.map(\.localizedName),
            showZodiacSign: profile.zodiac.showSignOnProfile
        )

        let jpegs: [Data] = profile.photoNames.compactMap { id in
            ProfilePhotoStore.load(id)?.jpegData(compressionQuality: 0.85)
        }
        if !jpegs.isEmpty {
            try await VeloraApiClient.uploadPhotos(jpegDataList: jpegs)
        }

        if profile.lastLatitude == nil || profile.lastLongitude == nil,
           let fix = try? await LocationService.shared.requestOneShot() {
            profile.lastLatitude = fix.latitude
            profile.lastLongitude = fix.longitude
            profile.lastLocationAccuracyM = fix.accuracyM
            if profile.cityLabel.isEmpty, let city = fix.cityLabel {
                profile.cityLabel = city
            }
        }
        if let lat = profile.lastLatitude, let lon = profile.lastLongitude {
            try await VeloraApiClient.putLocation(
                lat: lat,
                lon: lon,
                accuracyM: profile.lastLocationAccuracyM
            )
        }
        // If still no location, skip putLocation (manual city only). Do not fake Miami.

        try await VeloraApiClient.putPreferences(
            interestedIn: preferences.interestedIn.map(\.apiValue),
            minAge: preferences.minAge,
            maxAge: preferences.maxAge,
            maxDistanceKm: max(1, preferences.maxDistanceKm),
            lookingFor: preferences.goals.apiLookingFor,
            verifiedOnly: preferences.verifiedOnly,
            appleOnly: preferences.appleOnly,
            dealbreakers: preferences.dealbreakers,
            zodiacMode: preferences.zodiac.mode.rawValue,
            preferredZodiacSigns: preferences.zodiac.preferredSigns.map(\.rawValue).sorted(),
            preferredZodiacElements: preferences.zodiac.preferredElements.map(\.rawValue).sorted(),
            sortMode: preferences.sortMode.rawValue
        )

        try await VeloraApiClient.completeProfile()

        await purchases.syncEntitlementWithBackend(startTrialIfNeeded: true)

        self.profile = profile
        self.preferences = preferences
        hasCompletedOnboarding = true
        useBackendDirectory()
        persist()
        await refreshDirectory()
        await refreshMatchesFromBackend()
    }

    func syncProfileToBackend(_ profile: Profile) async {
        guard AuthTokenStore.accessToken != nil else {
            self.profile = profile
            persist()
            return
        }
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }
        do {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyy-MM-dd"
            try await VeloraApiClient.putProfile(
                displayName: profile.displayName,
                birthDate: formatter.string(from: profile.birthDate),
                gender: profile.gender.apiValue,
                bio: profile.bio,
                cityDisplay: profile.cityLabel,
                occupation: profile.occupation,
                showOccupation: profile.showOccupation,
                heightCm: min(250, max(120, profile.heightCm)),
                lookingFor: profile.goals.apiLookingFor,
                religion: profile.religion.rawValue,
                interests: profile.interests.map(\.localizedName),
            showZodiacSign: profile.zodiac.showSignOnProfile
            )
            let jpegs: [Data] = profile.photoNames.compactMap { id in
                ProfilePhotoStore.load(id)?.jpegData(compressionQuality: 0.85)
            }
            if !jpegs.isEmpty {
                try await VeloraApiClient.uploadPhotos(jpegDataList: jpegs)
            }
            self.profile = profile
            persist()
        } catch {
            syncError = error.localizedDescription
        }
    }

    func syncPreferencesToBackend(_ preferences: DiscoveryPreferences) async {
        guard AuthTokenStore.accessToken != nil else {
            self.preferences = preferences
            persist()
            rebuildDeck()
            return
        }
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }
        do {
            try await VeloraApiClient.putPreferences(
                interestedIn: preferences.interestedIn.map(\.apiValue),
                minAge: preferences.minAge,
                maxAge: preferences.maxAge,
                maxDistanceKm: max(1, preferences.maxDistanceKm),
                lookingFor: preferences.goals.apiLookingFor,
                verifiedOnly: preferences.verifiedOnly,
                appleOnly: preferences.appleOnly,
                dealbreakers: preferences.dealbreakers,
            zodiacMode: preferences.zodiac.mode.rawValue,
            preferredZodiacSigns: preferences.zodiac.preferredSigns.map(\.rawValue).sorted(),
            preferredZodiacElements: preferences.zodiac.preferredElements.map(\.rawValue).sorted(),
            sortMode: preferences.sortMode.rawValue
            )
            self.preferences = preferences
            persist()
            rebuildDeck()
            await refreshDirectory()
        } catch {
            syncError = error.localizedDescription
        }
    }

    /// Persists zodiac mode / preferred signs and profile visibility after Settings / Signs.
    func syncZodiacToBackend(settings: ZodiacSettings, showOnProfile: Bool) async {
        preferences.zodiac = settings
        preferences.zodiac.showSignOnProfile = showOnProfile
        profile.zodiac.showSignOnProfile = showOnProfile
        profile.zodiac.mode = settings.mode
        await syncPreferencesToBackend(preferences)
        await syncProfileToBackend(profile)
    }

    // MARK: Discovery

    /// Rebuilds the deck: mandatory filters first, then soft ranking.
    func rebuildDeck() {
        var reasons: [String: Int] = [:]
        var scored: [ScoredCandidate] = []

        for candidate in candidates {
            if blockedProfileIDs.contains(candidate.profile.id) {
                reasons[CompatibilityEngine.Rejection.blocked.rawValue, default: 0] += 1
                continue
            }
            if seenProfileIDs.contains(candidate.profile.id) {
                reasons[CompatibilityEngine.Rejection.alreadySeen.rawValue, default: 0] += 1
                continue
            }

            // Backend feed already applied prefs/geo — don't re-filter age/distance locally.
            // Still apply strict zodiac so Settings changes take effect before refresh.
            if directory.isLive {
                if preferences.zodiac.mode == .strict,
                   !preferences.zodiac.accepts(candidate.profile.effectiveSign) {
                    reasons[CompatibilityEngine.Rejection.zodiacStrict.rawValue, default: 0] += 1
                    continue
                }
                let result = CompatibilityEngine.score(
                    viewer: profile,
                    viewerPreferences: preferences,
                    candidate: candidate.profile,
                    candidatePreferences: candidate.preferences
                )
                scored.append(ScoredCandidate(candidate: candidate, result: result))
                continue
            }

            if let rejection = CompatibilityEngine.rejectionReason(
                viewer: profile,
                viewerPreferences: preferences,
                candidate: candidate.profile,
                candidatePreferences: candidate.preferences
            ) {
                reasons[rejection.rawValue, default: 0] += 1
                continue
            }
            let result = CompatibilityEngine.score(
                viewer: profile,
                viewerPreferences: preferences,
                candidate: candidate.profile,
                candidatePreferences: candidate.preferences
            )
            scored.append(ScoredCandidate(candidate: candidate, result: result))
        }

        switch preferences.sortMode {
        case .overall:
            scored.sort { $0.result.overall > $1.result.overall }
        case .zodiac:
            scored.sort { ($0.result.zodiac ?? 0) > ($1.result.zodiac ?? 0) }
        case .distance:
            scored.sort { $0.profile.approximateDistanceKm < $1.profile.approximateDistanceKm }
        }

        deck = scored
        lastFilterSummary = FilterSummary(total: candidates.count, shown: scored.count, reasons: reasons)
    }

    /// Marks a profile as seen. Profiles never come back unless the user resets.
    func pass(_ scored: ScoredCandidate) {
        seenProfileIDs.insert(scored.profile.id)
        deck.removeAll { $0.id == scored.id }
        persist()
        if directory.isLive {
            Task {
                do {
                    _ = try await VeloraApiClient.swipe(targetUserId: scored.profile.id, action: "pass")
                } catch {
                    syncError = error.localizedDescription
                }
            }
        }
    }

    func like(_ scored: ScoredCandidate) {
        seenProfileIDs.insert(scored.profile.id)
        likedProfileIDs.insert(scored.profile.id)
        deck.removeAll { $0.id == scored.id }

        if directory.isLive {
            persist()
            Task { await likeOnBackend(scored) }
            return
        }

        // Demo reciprocity: high-affinity people like you back immediately.
        if scored.result.overall >= 60 {
            let match = Match(
                profile: scored.profile,
                createdAt: ServerClock.shared.now,
                compatibility: scored.result
            )
            matches.insert(match, at: 0)
            pendingMatchCelebration = match
        }
        persist()
    }

    private func likeOnBackend(_ scored: ScoredCandidate) async {
        do {
            let result = try await VeloraApiClient.swipe(targetUserId: scored.profile.id, action: "like")
            if result.matchCreated {
                let match = Match(
                    id: UUID(uuidString: result.matchId ?? "") ?? UUID(),
                    profile: scored.profile,
                    createdAt: ServerClock.shared.now,
                    compatibility: scored.result,
                    conversationId: UUID(uuidString: result.conversationId ?? "")
                )
                matches.insert(match, at: 0)
                pendingMatchCelebration = match
                persist()
            }
        } catch {
            syncError = error.localizedDescription
        }
    }

    func resetSeenProfiles() {
        seenProfileIDs.removeAll()
        likedProfileIDs.removeAll()
        rebuildDeck()
        persist()
    }

    // MARK: Messaging

    nonisolated enum SendOutcome: Equatable, Sendable {
        case sent
        case rejected(String)
    }

    /// Enforces the opening-message rule technically, not just visually:
    /// at most five consecutive messages until the other person replies.
    @discardableResult
    func send(_ text: String, in matchID: UUID) -> SendOutcome {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .rejected(T("Write a message first.", "Escribe un mensaje primero."))
        }
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else {
            return .rejected(T("This match is no longer available.", "Este match ya no está disponible."))
        }
        var match = matches[index]

        guard !match.isEnded else {
            return .rejected(T("This match has ended.", "Este match ha terminado."))
        }

        if !match.canSendMessages {
            SafetyLog.shared.record(.messageRejected, detail: "opening_limit")
            return .rejected(T(
                "You've used your five opening messages. Wait for a reply before writing again.",
                "Ya usaste tus cinco mensajes iniciales. Espera una respuesta antes de escribir de nuevo."
            ))
        }

        switch ContentModerator.screen(trimmed, conversationOpen: match.isConversationOpen) {
        case .blocked(let reason):
            return .rejected(reason)
        case .allowed:
            break
        }

        let clientMessageId = UUID()
        let optimistic = Message(
            clientMessageId: clientMessageId,
            sender: .me,
            text: trimmed,
            sentAt: ServerClock.shared.now,
            kind: .text,
            deliveryStatus: directory.isLive ? .pending : .sent
        )
        match.messages.append(optimistic)
        match.lifecycle = match.lifecycle == .ended ? .ended : .active
        match.stageDeadline = nil
        match.lastMessagePreview = trimmed
        if let sent = match.serverQuickMessagesSent, !match.isConversationOpen {
            match.serverQuickMessagesSent = sent + 1
            match.serverCanSend = (sent + 1) < Match.openingMessageLimit
        }
        matches[index] = match
        persist()

        if directory.isLive, let conversationId = match.conversationId {
            Task { await deliverMessage(matchId: matchID, clientMessageId: clientMessageId, conversationId: conversationId, body: trimmed, kind: .text, attachmentId: nil) }
        }
        return .sent
    }

    @discardableResult
    func sendImage(_ imageData: Data, caption: String = "", viewOnce: Bool = false, in matchID: UUID) -> SendOutcome {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else {
            return .rejected(T("This match is no longer available.", "Este match ya no está disponible."))
        }
        var match = matches[index]
        guard !match.isEnded else {
            return .rejected(T("This match has ended.", "Este match ha terminado."))
        }
        if !match.canSendMessages {
            return .rejected(T(
                "You've used your five opening messages. Wait for a reply before writing again.",
                "Ya usaste tus cinco mensajes iniciales. Espera una respuesta antes de escribir de nuevo."
            ))
        }

        let trimmedCaption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        let clientMessageId = UUID()
        let optimistic = Message(
            clientMessageId: clientMessageId,
            sender: .me,
            text: trimmedCaption,
            sentAt: ServerClock.shared.now,
            kind: .image,
            viewOnce: viewOnce,
            deliveryStatus: directory.isLive ? .pending : .sent
        )
        match.messages.append(optimistic)
        match.lastMessagePreview = optimistic.previewText
        if let sent = match.serverQuickMessagesSent, !match.isConversationOpen {
            match.serverQuickMessagesSent = sent + 1
            match.serverCanSend = (sent + 1) < Match.openingMessageLimit
        }
        matches[index] = match
        persist()

        if directory.isLive, let conversationId = match.conversationId {
            Task {
                do {
                    let attachmentId = try await VeloraApiClient.uploadChatAttachment(conversationId: conversationId, jpegData: imageData)
                    ChatAttachmentStore.save(imageData, attachmentId: attachmentId)
                    if let matchIndex = matches.firstIndex(where: { $0.id == matchID }),
                       let msgIndex = matches[matchIndex].messages.firstIndex(where: { $0.clientMessageId == clientMessageId }) {
                        matches[matchIndex].messages[msgIndex].attachmentId = attachmentId
                    }
                    await deliverMessage(
                        matchId: matchID,
                        clientMessageId: clientMessageId,
                        conversationId: conversationId,
                        body: trimmedCaption,
                        kind: .image,
                        attachmentId: attachmentId,
                        viewOnce: viewOnce
                    )
                } catch {
                    markMessageFailed(matchId: matchID, clientMessageId: clientMessageId, error: error.localizedDescription)
                }
            }
        }
        return .sent
    }

    func retryMessage(in matchID: UUID, messageID: UUID) {
        guard let matchIndex = matches.firstIndex(where: { $0.id == matchID }),
              let messageIndex = matches[matchIndex].messages.firstIndex(where: { $0.id == messageID }),
              matches[matchIndex].messages[messageIndex].deliveryStatus == .failed,
              let clientMessageId = matches[matchIndex].messages[messageIndex].clientMessageId,
              let conversationId = matches[matchIndex].conversationId
        else { return }

        matches[matchIndex].messages[messageIndex].deliveryStatus = .pending
        persist()

        let message = matches[matchIndex].messages[messageIndex]
        Task {
            if message.kind == .image, let attachmentId = message.attachmentId {
                await deliverMessage(
                    matchId: matchID,
                    clientMessageId: clientMessageId,
                    conversationId: conversationId,
                    body: message.text,
                    kind: .image,
                    attachmentId: attachmentId,
                    viewOnce: message.viewOnce
                )
            } else {
                await deliverMessage(
                    matchId: matchID,
                    clientMessageId: clientMessageId,
                    conversationId: conversationId,
                    body: message.text,
                    kind: .text,
                    attachmentId: nil
                )
            }
        }
    }

    private func deliverMessage(
        matchId: UUID,
        clientMessageId: UUID,
        conversationId: UUID,
        body: String,
        kind: Message.Kind,
        attachmentId: UUID?,
        viewOnce: Bool = false
    ) async {
        do {
            let dto = try await VeloraApiClient.sendMessage(
                conversationId: conversationId,
                body: body,
                clientMessageId: clientMessageId,
                messageKind: kind.rawValue,
                attachmentId: attachmentId,
                viewOnce: viewOnce
            )
            confirmOutboundMessage(matchId: matchId, clientMessageId: clientMessageId, dto: dto)
            syncError = nil
        } catch {
            markMessageFailed(matchId: matchId, clientMessageId: clientMessageId, error: error.localizedDescription)
        }
    }

    private func confirmOutboundMessage(matchId: UUID, clientMessageId: UUID, dto: VeloraApiClient.MessageDTO) {
        guard let matchIndex = matches.firstIndex(where: { $0.id == matchId }),
              let messageIndex = matches[matchIndex].messages.firstIndex(where: { $0.clientMessageId == clientMessageId })
        else { return }
        let mapped = mapMessageDTO(dto)
        matches[matchIndex].messages[messageIndex] = mapped
        matches[matchIndex].lastMessagePreview = mapped.previewText
        persist()
    }

    private func markMessageFailed(matchId: UUID, clientMessageId: UUID, error: String) {
        guard let matchIndex = matches.firstIndex(where: { $0.id == matchId }),
              let messageIndex = matches[matchIndex].messages.firstIndex(where: { $0.clientMessageId == clientMessageId })
        else { return }
        matches[matchIndex].messages[messageIndex].deliveryStatus = .failed
        syncError = error
        persist()
    }

    // MARK: Realtime (WebSocket)

    func startRealtimeIfNeeded() {
        guard directory.isLive, AuthTokenStore.accessToken != nil else { return }
        VeloraRealtimeService.shared.onEvent = { [weak self] type, data in
            Task { @MainActor in
                await self?.handleRealtimeEvent(type: type, data: data)
            }
        }
        VeloraRealtimeService.shared.connect()
    }

    func stopRealtime() {
        VeloraRealtimeService.shared.disconnect()
    }

    func reconnectRealtimeIfNeeded() {
        guard directory.isLive, AuthTokenStore.accessToken != nil else { return }
        VeloraRealtimeService.shared.reconnect()
    }

    private func handleRealtimeEvent(type: String, data: [String: Any]) async {
        switch type {
        case "message.created":
            applyMessageCreated(data)
        case "conversation.state_updated":
            applyConversationStateUpdated(data)
        case "match.created":
            await refreshMatchesFromBackend()
            await refreshInboxFromBackend()
        case "match.ended":
            await refreshMatchesFromBackend()
            await refreshInboxFromBackend()
        default:
            break
        }
    }

    private func applyMessageCreated(_ data: [String: Any]) {
        guard let conversationId = uuid(from: data["conversation_id"]),
              let messageId = uuid(from: data["message_id"]),
              let matchIndex = matches.firstIndex(where: { $0.conversationId == conversationId })
        else { return }

        let me = AuthTokenStore.backendUserId?.lowercased()
        let senderId = (data["sender_id"] as? String)?.lowercased()
        let isFromMe = senderId == me

        if !isFromMe {
            matches[matchIndex].unreadCount += 1
        }

        let body = data["body"] as? String ?? ""
        let kindRaw = data["message_kind"] as? String ?? "text"
        let kind = Message.Kind(rawValue: kindRaw) ?? .text
        let preview = Message(
            sender: .them,
            text: body,
            sentAt: ServerClock.shared.now,
            kind: kind,
            viewOnce: data["view_once"] as? Bool ?? false
        ).previewText
        matches[matchIndex].lastMessagePreview = preview

        if matches[matchIndex].messages.contains(where: { $0.id == messageId }) {
            persist()
            return
        }

        if isFromMe,
           let clientId = data["client_message_id"] as? String,
           let clientUUID = UUID(uuidString: clientId),
           let existingIndex = matches[matchIndex].messages.firstIndex(where: { $0.clientMessageId == clientUUID }) {
            matches[matchIndex].messages[existingIndex] = messageFromRealtimePayload(data, messageId: messageId, sender: .me)
            persist()
            return
        }

        let sender: Message.Sender = isFromMe ? .me : .them
        matches[matchIndex].messages.append(messageFromRealtimePayload(data, messageId: messageId, sender: sender))
        matches[matchIndex].messages.sort {
            let left = $0.sequenceNumber ?? Int($0.sentAt.timeIntervalSince1970)
            let right = $1.sequenceNumber ?? Int($1.sentAt.timeIntervalSince1970)
            return left < right
        }
        if sender == .them {
            matches[matchIndex].serverHasReceivedReply = true
            matches[matchIndex].serverCanSend = true
        }
        persist()
    }

    private func applyConversationStateUpdated(_ data: [String: Any]) {
        guard let conversationId = uuid(from: data["conversation_id"]),
              let userId = (data["user_id"] as? String)?.lowercased(),
              let myId = AuthTokenStore.backendUserId?.lowercased(),
              userId == myId,
              let matchIndex = matches.firstIndex(where: { $0.conversationId == conversationId })
        else { return }

        if let quick = data["quick_messages_sent"] as? Int {
            matches[matchIndex].serverQuickMessagesSent = quick
        } else if let quick = data["quick_messages_sent"] as? Double {
            matches[matchIndex].serverQuickMessagesSent = Int(quick)
        }
        if let hasReply = data["has_received_reply"] as? Bool {
            matches[matchIndex].serverHasReceivedReply = hasReply
        }
        if let canSend = data["can_send"] as? Bool {
            matches[matchIndex].serverCanSend = canSend
        }
        persist()
    }

    private func messageFromRealtimePayload(_ data: [String: Any], messageId: UUID, sender: Message.Sender) -> Message {
        let body = data["body"] as? String ?? ""
        let kind = Message.Kind(rawValue: data["message_kind"] as? String ?? "text") ?? .text
        let attachmentId = uuid(from: data["attachment_id"])
        let viewOnce = data["view_once"] as? Bool ?? false
        let viewedAt = parseInstant(data["viewed_at"])
        let createdAt = parseInstant(data["created_at"]) ?? ServerClock.shared.now
        let sequence = intValue(data["sequence_number"])
        let clientId = uuid(from: data["client_message_id"])
        return Message(
            id: messageId,
            clientMessageId: clientId,
            sender: sender,
            text: body,
            sentAt: createdAt,
            kind: kind,
            attachmentId: attachmentId,
            viewOnce: viewOnce,
            viewedAt: viewedAt,
            deliveryStatus: .sent,
            sequenceNumber: sequence
        )
    }

    private func mapMessageDTO(_ dto: VeloraApiClient.MessageDTO) -> Message {
        let me = AuthTokenStore.backendUserId?.lowercased()
        let sender: Message.Sender = dto.senderUserId.lowercased() == me ? .me : .them
        return Message(
            id: UUID(uuidString: dto.id) ?? UUID(),
            clientMessageId: dto.clientMessageId.flatMap(UUID.init(uuidString:)),
            sender: sender,
            text: dto.body,
            sentAt: ISO8601DateFormatter().date(from: dto.createdAt ?? "") ?? ServerClock.shared.now,
            kind: Message.Kind(rawValue: dto.messageKind ?? "text") ?? .text,
            attachmentId: dto.attachmentId.flatMap(UUID.init(uuidString:)),
            viewOnce: dto.viewOnce ?? false,
            viewedAt: dto.viewedAt.flatMap { ISO8601DateFormatter().date(from: $0) },
            deliveryStatus: .sent,
            sequenceNumber: dto.sequenceNumber
        )
    }

    func markMessageMediaViewed(matchId: UUID, messageId: UUID) async {
        guard directory.isLive,
              let matchIndex = matches.firstIndex(where: { $0.id == matchId }),
              let conversationId = matches[matchIndex].conversationId,
              let messageIndex = matches[matchIndex].messages.firstIndex(where: { $0.id == messageId })
        else { return }

        do {
            let dto = try await VeloraApiClient.markMessageMediaViewed(
                conversationId: conversationId,
                messageId: messageId
            )
            matches[matchIndex].messages[messageIndex] = mapMessageDTO(dto)
            if let attachmentId = matches[matchIndex].messages[messageIndex].attachmentId {
                ChatAttachmentStore.remove(attachmentId)
            }
            persist()
        } catch {
            syncError = error.localizedDescription
        }
    }

    private func parseInstant(_ value: Any?) -> Date? {
        guard let raw = value as? String else { return nil }
        return ISO8601DateFormatter().date(from: raw)
    }

    private func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let double = value as? Double { return Int(double) }
        if let string = value as? String, let int = Int(string) { return int }
        return nil
    }

    private func uuid(from value: Any?) -> UUID? {
        guard let raw = value as? String else { return nil }
        return UUID(uuidString: raw)
    }

    func refreshConversationFromBackend(matchId: UUID) async {
        guard directory.isLive,
              let index = matches.firstIndex(where: { $0.id == matchId }),
              let conversationId = matches[index].conversationId
        else { return }

        do {
            let remote = try await VeloraApiClient.fetchMessages(conversationId: conversationId)
            matches[index].messages = remote
                .sorted { ($0.sequenceNumber ?? 0) < ($1.sequenceNumber ?? 0) }
                .map(mapMessageDTO)
            persist()
            syncError = nil
        } catch {
            // Si Camila ya hizo unmatch, el match puede haber desaparecido.
            await refreshMatchesFromBackend()
            syncError = error.localizedDescription
        }
    }

    /// Demo-only helper that simulates the other person answering, so the
    /// five-message rule and the unlocked state can be exercised end to end.
    #if DEBUG
    func simulateReply(in matchID: UUID) {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else { return }
        var match = matches[index]
        guard !match.isEnded, match.hasMessageFromMe else { return }
        let replies = [
            T("Ha! Okay, you have my attention.", "¡Ja! Bien, tienes mi atención."),
            T("That's a good opening, I'll admit it.", "Buen comienzo, lo admito."),
            T("Tell me more — but first, coffee or wine?", "Cuéntame más, pero antes: ¿café o vino?")
        ]
        match.messages.append(
            Message(sender: .them,
                    text: replies.randomElement() ?? replies[0],
                    sentAt: ServerClock.shared.now)
        )
        match.lifecycle = .active
        match.stageDeadline = nil
        matches[index] = match
        persist()
    }
    #endif

    func markMessagesRead(in matchID: UUID) {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else { return }
        guard matches[index].privacyAllowsReceipts(profile.privacy) else { return }
        matches[index].unreadCount = 0
        for messageIndex in matches[index].messages.indices
        where matches[index].messages[messageIndex].readAt == nil
            && matches[index].messages[messageIndex].sender == .them {
            matches[index].messages[messageIndex].readAt = ServerClock.shared.now
        }
        persist()

        // Sync read cursor to backend when live.
        guard !isUsingDemoData,
              let conversationId = matches[index].conversationId,
              let lastFromThem = matches[index].messages.last(where: { $0.sender == .them })
        else { return }
        let messageId = lastFromThem.id
        Task {
            try? await VeloraApiClient.markConversationRead(
                conversationId: conversationId,
                messageId: messageId
            )
        }
    }

    // MARK: Deep links (push / velora://)

    /// Match to open from `velora://match/{id}` or `velora://conversation/{id}`.
    var pendingOpenMatchID: UUID?

    /// Preferred tab after a deep link (`messages` / `matches`).
    var pendingTabRaw: String?

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "velora" else { return }
        let host = (url.host ?? "").lowercased()
        let pathID = url.path.split(separator: "/").map(String.init).first
        let idString = pathID ?? url.pathComponents.dropFirst().first
        guard let idString, let uuid = UUID(uuidString: idString) else { return }

        switch host {
        case "match":
            pendingOpenMatchID = uuid
            pendingTabRaw = "matches"
        case "conversation", "chat", "message", "messages":
            if let match = matches.first(where: { $0.conversationId == uuid || $0.id == uuid }) {
                pendingOpenMatchID = match.id
            } else {
                pendingOpenMatchID = uuid
            }
            pendingTabRaw = "messages"
        default:
            break
        }
    }

    func consumePendingOpenMatchID() -> UUID? {
        defer { pendingOpenMatchID = nil }
        return pendingOpenMatchID
    }

    // MARK: Match lifecycle (abandoned matches)

    /// Advances every match through the inactivity rules using server time.
    /// Solo en modo demo local: contra API real no hay lifecycle server-side aún
    /// y expirar matches solo en el cliente desincroniza con el backend.
    func evaluateMatchLifecycles() {
        guard isUsingDemoData else { return }
        let now = ServerClock.shared.now
        var changed = false

        for index in matches.indices {
            var match = matches[index]
            guard !match.isEnded else { continue }

            let silence = now.timeIntervalSince(match.lastActivity)

            // I sent 5 opening messages and they stayed silent for a day →
            // we nudge them (and note it locally so the sender can see it).
            if !match.iOweReply,
               match.unansweredFromMe >= Match.openingMessageLimit,
               silence >= MatchWindow.silenceAfterOpeningLimit,
               !match.openingReminderSent {
                match.openingReminderSent = true
                match.messages.append(Message(
                    sender: .system,
                    text: T(
                        "We reminded \(match.profile.displayName) that you wrote 5 times. We asked if they want to continue this match.",
                        "Recordamos a \(match.profile.displayName) que escribiste 5 veces. Le preguntamos si quiere continuar este match."
                    ),
                    sentAt: now
                ))
                matches[index] = match
                changed = true
                continue
            }

            // Only the side that owes a reply sees the "continue?" decision.
            guard match.iOweReply else {
                if match.lifecycle != .active && match.lifecycle != .awaitingConfirmation {
                    match.lifecycle = .active
                    changed = true
                    matches[index] = match
                }
                continue
            }

            let openingLimitHit = match.unansweredFromThem >= Match.openingMessageLimit
            let silenceThreshold = openingLimitHit
                ? MatchWindow.silenceAfterOpeningLimit
                : MatchWindow.silenceBeforeConfirmation

            switch match.lifecycle {
            case .active:
                if silence >= silenceThreshold {
                    match.lifecycle = .awaitingConfirmation
                    match.stageDeadline = now.addingTimeInterval(MatchWindow.confirmationDeadline)
                    match.openingReminderSent = true
                    match.messages.append(Message(
                        sender: .system,
                        text: openingLimitHit
                            ? T(
                                "\(match.profile.displayName) sent 5 messages with no reply for a day. Do you want to continue this match?",
                                "\(match.profile.displayName) envió 5 mensajes sin respuesta en un día. ¿Quieres continuar este match?"
                              )
                            : T(
                                "It's been a while since \(match.profile.displayName) wrote to you. Do you want to keep this match?",
                                "Ha pasado un tiempo desde que \(match.profile.displayName) te escribió. ¿Quieres mantener este match?"
                              ),
                        sentAt: now
                    ))
                    changed = true
                }
            case .awaitingConfirmation:
                if let deadline = match.stageDeadline, now >= deadline {
                    end(&match, reason: .expiredNoConfirmation)
                    changed = true
                }
            case .graceExtended:
                if let deadline = match.stageDeadline {
                    if now >= deadline {
                        end(&match, reason: .expiredNoReply)
                        changed = true
                    } else if deadline.timeIntervalSince(now) <= MatchWindow.finalNoticeLead {
                        match.lifecycle = .finalNotice
                        changed = true
                    }
                }
            case .finalNotice:
                if let deadline = match.stageDeadline, now >= deadline {
                    end(&match, reason: .expiredNoReply)
                    changed = true
                }
            case .ended:
                break
            }
            matches[index] = match
        }
        if changed { persist() }
    }

    /// User answered "yes, keep this match" → seven extra days.
    func confirmContinuation(of matchID: UUID) {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else { return }
        var match = matches[index]
        match.lifecycle = .graceExtended
        match.stageDeadline = ServerClock.shared.now.addingTimeInterval(MatchWindow.graceAfterConfirmation)
        match.messages.append(Message(
            sender: .system,
            text: T("You kept this match. You have 7 more days to reply.",
                    "Mantuviste este match. Tienes 7 días más para responder."),
            sentAt: ServerClock.shared.now
        ))
        matches[index] = match
        persist()
    }

    /// User answered "no" → the match ends now, with an explanation for both.
    func declineContinuation(of matchID: UUID) {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else { return }
        var match = matches[index]
        end(&match, reason: .declinedContinuation)
        matches[index] = match
        persist()
    }

    func unmatch(_ matchID: UUID) {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else { return }
        var match = matches[index]
        end(&match, reason: .unmatched)
        matches[index] = match
        persist()
        if directory.isLive {
            Task { try? await VeloraApiClient.unmatch(matchId: matchID) }
        }
    }

    func removeEndedMatch(_ matchID: UUID) {
        matches.removeAll { $0.id == matchID }
        persist()
    }

    private func end(_ match: inout Match, reason: MatchEndReason) {
        match.lifecycle = .ended
        match.endReason = reason
        match.stageDeadline = nil
        match.messages.append(Message(
            sender: .system,
            text: reason.localizedExplanation,
            sentAt: ServerClock.shared.now
        ))
        SafetyLog.shared.record(.matchExpired, detail: reason.rawValue)
    }

    /// Test/demo helper: rewinds a match's activity so the inactivity flow can
    /// be observed without waiting two days.
    #if DEBUG
    func debugAgeMatch(_ matchID: UUID, byDays days: Int) {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else { return }
        let shift = TimeInterval(-days * 24 * 3600)
        for messageIndex in matches[index].messages.indices {
            matches[index].messages[messageIndex].sentAt.addTimeInterval(shift)
        }
        matches[index].createdAt.addTimeInterval(shift)
        if let deadline = matches[index].stageDeadline {
            matches[index].stageDeadline = deadline.addingTimeInterval(shift)
        }
        evaluateMatchLifecycles()
    }
    #endif

    // MARK: Safety

    func block(profileID: UUID) {
        blockedProfileIDs.insert(profileID)
        deck.removeAll { $0.profile.id == profileID }
        for index in matches.indices where matches[index].profile.id == profileID && !matches[index].isEnded {
            var match = matches[index]
            end(&match, reason: .blocked)
            matches[index] = match
        }
        SafetyLog.shared.record(.userBlocked)
        persist()
        if directory.isLive {
            Task { try? await VeloraApiClient.blockUser(userId: profileID) }
        }
    }

    func report(profileID: UUID, reason: ReportReason, note: String) {
        Task { await reportAsync(profileID: profileID, reason: reason, note: note) }
    }

    func reportAsync(profileID: UUID, reason: ReportReason, note: String) async {
        let trimmed = String(note.prefix(500))
        if directory.isLive {
            do {
                try await VeloraApiClient.reportUser(
                    userId: profileID,
                    reasonCode: reason.apiReasonCode,
                    freeText: trimmed.isEmpty ? nil : trimmed
                )
                syncError = nil
            } catch {
                syncError = error.localizedDescription
                return
            }
        }
        reports.append(SafetyReport(
            reportedProfileID: profileID, reason: reason,
            note: trimmed, createdAt: ServerClock.shared.now
        ))
        SafetyLog.shared.record(.userReported, detail: reason.apiReasonCode)
        block(profileID: profileID)
    }

    // MARK: Account

    func refreshMatchesFromBackend() async {
        guard directory.isLive else { return }
        do {
            let remoteMatches = try await VeloraApiClient.fetchMatches()
            var built: [Match] = []
            for item in remoteMatches {
                let conversationId = UUID(uuidString: item.conversationId)
                var match = Match(
                    id: UUID(uuidString: item.matchId) ?? UUID(),
                    profile: item.otherUser.toProfile(),
                    createdAt: ISO8601DateFormatter().date(from: item.matchedAt ?? "") ?? ServerClock.shared.now,
                    conversationId: conversationId
                )
                if let conversationId {
                    let messages = (try? await VeloraApiClient.fetchMessages(conversationId: conversationId)) ?? []
                    match.messages = messages
                        .sorted { ($0.sequenceNumber ?? 0) < ($1.sequenceNumber ?? 0) }
                        .map(mapMessageDTO)
                }
                built.append(match)
            }
            matches = built
            syncError = nil
            persist()
            await refreshInboxFromBackend()
        } catch {
            syncError = error.localizedDescription
        }
    }

    /// Merge `GET /v1/conversations` previews / unread into local matches.
    func refreshInboxFromBackend() async {
        guard directory.isLive, AuthTokenStore.accessToken != nil else { return }
        do {
            let inbox = try await VeloraApiClient.fetchInbox()
            var byMatchId: [UUID: Int] = [:]
            for (index, match) in matches.enumerated() {
                byMatchId[match.id] = index
            }
            for item in inbox {
                let matchId = UUID(uuidString: item.matchId) ?? UUID()
                let conversationId = UUID(uuidString: item.conversationId)
                if let index = byMatchId[matchId] {
                    matches[index].lastMessagePreview = item.lastMessagePreview
                    matches[index].unreadCount = item.unreadCount ?? 0
                    matches[index].serverQuickMessagesSent = item.quickMessagesSent
                    matches[index].serverHasReceivedReply = item.hasReceivedReply
                    matches[index].serverCanSend = item.canSend
                    if matches[index].conversationId == nil {
                        matches[index].conversationId = conversationId
                    }
                    if matches[index].messages.isEmpty,
                       let preview = item.lastMessagePreview,
                       !preview.isEmpty {
                        matches[index].messages = [
                            Message(sender: .them, text: preview, sentAt: ServerClock.shared.now)
                        ]
                    }
                } else {
                    var match = Match(
                        id: matchId,
                        profile: item.otherUser.toProfile(),
                        createdAt: ServerClock.shared.now,
                        conversationId: conversationId
                    )
                    match.lastMessagePreview = item.lastMessagePreview
                    match.unreadCount = item.unreadCount ?? 0
                    match.serverQuickMessagesSent = item.quickMessagesSent
                    match.serverHasReceivedReply = item.hasReceivedReply
                    match.serverCanSend = item.canSend
                    if let preview = item.lastMessagePreview, !preview.isEmpty {
                        match.messages = [
                            Message(sender: .them, text: preview, sentAt: ServerClock.shared.now)
                        ]
                    }
                    matches.append(match)
                }
            }
            syncError = nil
            persist()
        } catch {
            syncError = error.localizedDescription
        }
    }

    func signOut() {
        stopRealtime()
        PushNotificationService.unregisterFromBackend()
        auth.signOut()
        directory = SampleDirectory()
        purchases.clearServerEntitlementCache()
        syncError = nil
        authError = nil
        sessionTick += 1
        SafetyLog.shared.record(.signOut)
    }

    /// Deletes the account on the server (when live), then clears local state.
    func deleteAccount() {
        Task { await deleteAccountAsync() }
    }

    @discardableResult
    func deleteAccountAsync() async -> Bool {
        if directory.isLive || AuthTokenStore.accessToken != nil {
            do {
                try await VeloraApiClient.deleteAccount()
            } catch {
                syncError = error.localizedDescription
                return false
            }
        }
        PushNotificationService.unregisterFromBackend()
        stopRealtime()
        auth.deleteAccountLocalOnly()
        profile = Profile()
        preferences = DiscoveryPreferences()
        matches = []
        seenProfileIDs = []
        likedProfileIDs = []
        blockedProfileIDs = []
        reports = []
        hasCompletedOnboarding = false
        hasAcceptedLegal = false
        directory = SampleDirectory()
        PersistedState.clear()
        sessionTick += 1
        SafetyLog.shared.record(.accountDeleted)
        return true
    }

    /// Completes Apple Sign-In against the backend and arms trial/push.
    func finishAppleSignIn(identityToken: String, displayName: String?, email: String?) async throws {
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }
        _ = try await auth.signInWithAppleBackend(
            identityToken: identityToken,
            displayName: displayName,
            email: email
        )
        if let displayName, !displayName.isEmpty, profile.displayName.isEmpty {
            profile.displayName = displayName
        }
        useBackendDirectory()
        await purchases.syncEntitlementWithBackend(startTrialIfNeeded: true)
        PushNotificationService.requestAuthorizationAndRegister()
        PushNotificationService.registerWithBackendIfPossible()
        await hydrateSessionFromBackend()
        await refreshDirectory()
        await refreshMatchesFromBackend()
        await refreshInboxFromBackend()
        startRealtimeIfNeeded()
        persist()
        noteSessionChanged()
        SafetyLog.shared.record(.signIn, detail: "provider=apple")
    }

    // MARK: Persistence

    private func persist() {
        PersistedState(
            profile: profile,
            preferences: preferences,
            hasAcceptedLegal: hasAcceptedLegal,
            hasCompletedOnboarding: hasCompletedOnboarding,
            matches: matches,
            seenProfileIDs: seenProfileIDs,
            likedProfileIDs: likedProfileIDs,
            blockedProfileIDs: blockedProfileIDs
        ).save()
    }
}

extension Match {
    func privacyAllowsReceipts(_ privacy: PrivacySettings) -> Bool { privacy.allowReadReceipts }
}

/// Local cache of the user's state. Not a substitute for the backend.
private struct PersistedState: Codable {
    var profile: Profile
    var preferences: DiscoveryPreferences
    var hasAcceptedLegal: Bool
    var hasCompletedOnboarding: Bool
    var matches: [Match]
    var seenProfileIDs: Set<UUID>
    var likedProfileIDs: Set<UUID>
    var blockedProfileIDs: Set<UUID>

    private static let key = "velora.state.v1"

    static func load() -> PersistedState? {
        guard var data = UserDefaults.standard.data(forKey: key) else { return nil }
        data = migrateLegacyGoalsJSON(data)
        return try? JSONDecoder().decode(PersistedState.self, from: data)
    }

    /// Migrates legacy single `goal` fields into `goals` arrays so older caches still load.
    private static func migrateLegacyGoalsJSON(_ data: Data) -> Data {
        guard var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return data
        }
        migrateGoalField(in: &root, key: "profile")
        migrateGoalField(in: &root, key: "preferences")
        return (try? JSONSerialization.data(withJSONObject: root)) ?? data
    }

    private static func migrateGoalField(in root: inout [String: Any], key: String) {
        guard var nested = root[key] as? [String: Any] else { return }
        if nested["goals"] == nil, let legacy = nested["goal"] as? String {
            nested["goals"] = [legacy]
            nested.removeValue(forKey: "goal")
            root[key] = nested
        }
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

