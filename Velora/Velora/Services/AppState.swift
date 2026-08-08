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
    let directory: DirectoryService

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

    init(directory: DirectoryService = SampleDirectory()) {
        self.directory = directory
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
        purchases.startTrialIfNeeded()
        await purchases.loadProducts()
        await purchases.refreshEntitlements()
        candidates = (try? await directory.candidates()) ?? []
        rebuildDeck()
        evaluateMatchLifecycles()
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
    }

    func like(_ scored: ScoredCandidate) {
        seenProfileIDs.insert(scored.profile.id)
        likedProfileIDs.insert(scored.profile.id)
        deck.removeAll { $0.id == scored.id }

        // Demo reciprocity: high-affinity people like you back immediately.
        // With a backend, the match is created server-side on mutual interest.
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
        return .sent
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
    }

    func report(profileID: UUID, reason: ReportReason, note: String) {
        reports.append(SafetyReport(
            reportedProfileID: profileID, reason: reason,
            note: String(note.prefix(500)), createdAt: ServerClock.shared.now
        ))
        SafetyLog.shared.record(.userReported, detail: reason.rawValue)
        block(profileID: profileID)
    }

    // MARK: Account

    func signOut() {
        auth.signOut()
        SafetyLog.shared.record(.signOut)
    }

    /// Deletes the account and every locally cached trace of it.
    func deleteAccount() {
        auth.deleteAccount()
        profile = Profile()
        preferences = DiscoveryPreferences()
        matches = []
        seenProfileIDs = []
        likedProfileIDs = []
        blockedProfileIDs = []
        reports = []
        hasCompletedOnboarding = false
        hasAcceptedLegal = false
        PersistedState.clear()
        SafetyLog.shared.record(.accountDeleted)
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

