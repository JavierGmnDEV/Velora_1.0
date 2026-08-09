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
            persist()
        } catch {
            // Cuenta local ya válida; el API puede estar caído.
            syncError = error.localizedDescription
            directory = SampleDirectory()
            persist()
        }
    }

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
            interests: profile.interests.map(\.localizedName)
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
            dealbreakers: preferences.dealbreakers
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
                interests: profile.interests.map(\.localizedName)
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
                dealbreakers: preferences.dealbreakers
            )
            self.preferences = preferences
            persist()
            rebuildDeck()
            await refreshDirectory()
        } catch {
            syncError = error.localizedDescription
        }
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

            // Backend feed already applied prefs/geo — don't re-filter locally or Sofía/Camila desaparecen.
            if directory.isLive {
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
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else {
            return .rejected(T("This match is no longer available.", "Este match ya no está disponible."))
        }
        var match = matches[index]

        guard !match.isEnded else {
            return .rejected(T("This match has ended.", "Este match ha terminado."))
        }

        if !match.isConversationOpen, match.unansweredFromMe >= Match.openingMessageLimit {
            SafetyLog.shared.record(.messageRejected, detail: "opening_limit")
            return .rejected(T(
                "You've used your five opening messages. Wait for a reply before writing again.",
                "Ya usaste tus cinco mensajes iniciales. Espera una respuesta antes de escribir de nuevo."
            ))
        }

        switch ContentModerator.screen(text, conversationOpen: match.isConversationOpen) {
        case .blocked(let reason):
            return .rejected(reason)
        case .allowed:
            break
        }

        match.messages.append(
            Message(sender: .me,
                    text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                    sentAt: ServerClock.shared.now)
        )
        match.lifecycle = match.lifecycle == .ended ? .ended : .active
        match.stageDeadline = nil
        matches[index] = match
        persist()

        if directory.isLive, let conversationId = match.conversationId {
            let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchId = match.id
            Task {
                do {
                    _ = try await VeloraApiClient.sendMessage(conversationId: conversationId, body: body)
                    // Dar tiempo a Sofía (bot) a responder y traer el hilo.
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    await refreshConversationFromBackend(matchId: matchId)
                } catch {
                    syncError = error.localizedDescription
                }
            }
        }
        return .sent
    }

    func refreshConversationFromBackend(matchId: UUID) async {
        guard directory.isLive,
              let index = matches.firstIndex(where: { $0.id == matchId }),
              let conversationId = matches[index].conversationId
        else { return }

        do {
            let remote = try await VeloraApiClient.fetchMessages(conversationId: conversationId)
            let me = AuthTokenStore.backendUserId?.lowercased()
            let mapped = remote
                .sorted { ($0.sequenceNumber ?? 0) < ($1.sequenceNumber ?? 0) }
                .map { dto -> Message in
                    let sender: Message.Sender =
                        dto.senderUserId.lowercased() == me ? .me : .them
                    return Message(
                        id: UUID(uuidString: dto.id) ?? UUID(),
                        sender: sender,
                        text: dto.body,
                        sentAt: ISO8601DateFormatter().date(from: dto.createdAt ?? "") ?? ServerClock.shared.now
                    )
                }
            matches[index].messages = mapped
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

    func markMessagesRead(in matchID: UUID) {
        guard let index = matches.firstIndex(where: { $0.id == matchID }) else { return }
        guard matches[index].privacyAllowsReceipts(profile.privacy) else { return }
        for messageIndex in matches[index].messages.indices
        where matches[index].messages[messageIndex].readAt == nil
            && matches[index].messages[messageIndex].sender == .them {
            matches[index].messages[messageIndex].readAt = ServerClock.shared.now
        }
        persist()
    }

    // MARK: Match lifecycle (abandoned matches)

    /// Advances every match through the inactivity rules using server time.
    func evaluateMatchLifecycles() {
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
            let me = AuthTokenStore.backendUserId?.lowercased()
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
                        .map { dto in
                            let sender: Message.Sender = {
                                if dto.senderUserId.lowercased() == me { return .me }
                                return .them
                            }()
                            return Message(
                                id: UUID(uuidString: dto.id) ?? UUID(),
                                sender: sender,
                                text: dto.body,
                                sentAt: ISO8601DateFormatter().date(from: dto.createdAt ?? "") ?? ServerClock.shared.now
                            )
                        }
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

