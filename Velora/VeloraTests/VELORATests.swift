///
//  VELORATests.swift
//  VELORATests
//
//  Covers the rules that must never silently break: zodiac derivation,
//  mandatory preference enforcement, the five-message rule and match expiry.
//

import Testing
import Foundation
@testable import Velora

// MARK: - Helpers

@MainActor
private func makeProfile(
    name: String = "Test",
    birth: (Int, Int, Int) = (1994, 6, 15),
    gender: Gender = .woman,
    goal: RelationshipGoal = .longTerm,
    distance: Int = 5,
    interests: Set<Interest> = [.travel, .coffee, .art]
) -> Profile {
    var profile = Profile()
    profile.displayName = name
    profile.birthDate = Calendar.gregorianUTC.date(
        from: DateComponents(year: birth.0, month: birth.1, day: birth.2)
    ) ?? Date()
    profile.gender = gender
    profile.goals = [goal]
    profile.approximateDistanceKm = distance
    profile.interests = interests
    profile.bio = "A perfectly reasonable bio."
    // Onboarding completeness: ≥1 photo + selfie gate when the flag is on.
    profile.photoNames = ["seed-1", "seed-2"]
    profile.verification = .photoVerified
    return profile
}

@MainActor
private func makePreferences(
    interestedIn: Set<Gender> = [.woman, .man, .nonBinary, .other],
    minAge: Int = 18,
    maxAge: Int = 80,
    distance: Int = 100,
    goal: RelationshipGoal = .longTerm
) -> DiscoveryPreferences {
    var preferences = DiscoveryPreferences()
    preferences.interestedIn = interestedIn
    preferences.minAge = minAge
    preferences.maxAge = maxAge
    preferences.maxDistanceKm = distance
    preferences.goals = [goal]
    return preferences
}

// MARK: - Zodiac

@Suite("Zodiac derivation")
struct ZodiacTests {

    @Test("All twelve signs are derived from representative dates")
    func allTwelveSigns() {
        let expectations: [(Int, Int, ZodiacSign)] = [
            (1, 5, .capricorn), (2, 2, .aquarius), (3, 5, .pisces), (4, 2, .aries),
            (5, 5, .taurus), (6, 5, .gemini), (7, 5, .cancer), (8, 5, .leo),
            (9, 5, .virgo), (10, 5, .libra), (11, 5, .scorpio), (12, 5, .sagittarius)
        ]
        for (month, day, expected) in expectations {
            #expect(ZodiacSign.from(month: month, day: day) == expected)
        }
    }

    @Test("Boundary days resolve to the correct sign on both sides")
    func boundaryDays() {
        let boundaries: [(Int, Int, ZodiacSign)] = [
            (1, 19, .capricorn), (1, 20, .aquarius),
            (2, 18, .aquarius), (2, 19, .pisces),
            (3, 20, .pisces), (3, 21, .aries),
            (4, 19, .aries), (4, 20, .taurus),
            (5, 20, .taurus), (5, 21, .gemini),
            (6, 20, .gemini), (6, 21, .cancer),
            (7, 22, .cancer), (7, 23, .leo),
            (8, 22, .leo), (8, 23, .virgo),
            (9, 22, .virgo), (9, 23, .libra),
            (10, 22, .libra), (10, 23, .scorpio),
            (11, 21, .scorpio), (11, 22, .sagittarius),
            (12, 21, .sagittarius), (12, 22, .capricorn),
            (12, 31, .capricorn), (1, 1, .capricorn)
        ]
        for (month, day, expected) in boundaries {
            #expect(ZodiacSign.from(month: month, day: day) == expected,
                    "\(month)/\(day) should be \(expected.rawValue)")
        }
    }

    @Test("Elements are assigned in the classic four-triplicity pattern")
    func elements() {
        #expect(ZodiacSign.aries.element == .fire)
        #expect(ZodiacSign.taurus.element == .earth)
        #expect(ZodiacSign.gemini.element == .air)
        #expect(ZodiacSign.cancer.element == .water)
        for element in ZodiacElement.allCases {
            #expect(ZodiacSign.allCases.filter { $0.element == element }.count == 3)
        }
    }

    @Test("Affinity is symmetric and bounded")
    func affinityBounds() {
        for a in ZodiacSign.allCases {
            for b in ZodiacSign.allCases {
                let forward = ZodiacCompatibility.affinity(a, b).score
                let backward = ZodiacCompatibility.affinity(b, a).score
                #expect(forward == backward)
                #expect((0...100).contains(forward))
            }
        }
    }

    @MainActor
    @Test("The sign is hidden when the owner disables visibility")
    func visibilityRespected() {
        var profile = makeProfile(birth: (1994, 3, 30))
        #expect(profile.sign == .aries)
        profile.zodiac.showSignOnProfile = true
        #expect(profile.publicSign == .aries)
        profile.zodiac.showSignOnProfile = false
        #expect(profile.publicSign == nil)
    }
}

// MARK: - Mandatory filters

@Suite("Mandatory preference enforcement")
@MainActor
struct FilterTests {

    @Test("A candidate outside the age range is rejected")
    func ageRange() {
        let viewer = makeProfile(birth: (1990, 1, 1))
        let candidate = makeProfile(name: "Young", birth: (2005, 1, 1), gender: .man)
        let reason = CompatibilityEngine.rejectionReason(
            viewer: viewer,
            viewerPreferences: makePreferences(minAge: 30, maxAge: 45),
            candidate: candidate,
            candidatePreferences: makePreferences()
        )
        #expect(reason == .agePreference)
    }

    @Test("The stricter of the two distance radii applies")
    func distance() {
        let viewer = makeProfile()
        let candidate = makeProfile(name: "Far", gender: .man, distance: 80)
        #expect(CompatibilityEngine.rejectionReason(
            viewer: viewer,
            viewerPreferences: makePreferences(distance: 100),
            candidate: candidate,
            candidatePreferences: makePreferences(distance: 20)
        ) == .distancePreference)
    }

    @Test("Gender preference is enforced in both directions")
    func mutualGender() {
        let viewer = makeProfile(gender: .woman)
        let candidate = makeProfile(name: "Him", gender: .man)
        // The candidate does not want to meet women.
        #expect(CompatibilityEngine.rejectionReason(
            viewer: viewer,
            viewerPreferences: makePreferences(interestedIn: [.man]),
            candidate: candidate,
            candidatePreferences: makePreferences(interestedIn: [.man])
        ) == .genderPreference)
    }

    @Test("Incompatible relationship goals are rejected")
    func goals() {
        let viewer = makeProfile(goal: .longTerm)
        let candidate = makeProfile(name: "Casual", gender: .man, goal: .casual)
        #expect(CompatibilityEngine.rejectionReason(
            viewer: viewer,
            viewerPreferences: makePreferences(goal: .longTerm),
            candidate: candidate,
            candidatePreferences: makePreferences(goal: .casual)
        ) == .relationshipGoal)
    }

    @Test("Strict zodiac mode hides non-selected signs")
    func strictZodiac() {
        let viewer = makeProfile(birth: (1994, 3, 30))     // Aries
        let candidate = makeProfile(name: "Cancer", birth: (1994, 7, 5), gender: .man)
        var preferences = makePreferences()
        preferences.zodiac = ZodiacSettings(showSignOnProfile: true, mode: .strict,
                                            preferredElements: [.fire])
        #expect(CompatibilityEngine.rejectionReason(
            viewer: viewer, viewerPreferences: preferences,
            candidate: candidate, candidatePreferences: makePreferences()
        ) == .zodiacStrict)
    }

    @Test("Remote zodiac sign is used for strict filtering when birth date is approximate")
    func remoteSignUsedForStrictFilter() {
        let viewer = makeProfile(birth: (1994, 3, 30)) // Aries
        var candidate = makeProfile(name: "FeedUser", birth: (1994, 1, 1), gender: .man)
        // Feed only has age → synthetic Jan 1 birth would look like Capricorn without remote sign.
        candidate.remoteZodiacSign = .leo
        var preferences = makePreferences()
        preferences.zodiac = ZodiacSettings(
            showSignOnProfile: true,
            mode: .strict,
            preferredElements: [.fire]
        )
        #expect(CompatibilityEngine.rejectionReason(
            viewer: viewer, viewerPreferences: preferences,
            candidate: candidate, candidatePreferences: makePreferences()
        ) == nil)
        candidate.remoteZodiacSign = .cancer
        #expect(CompatibilityEngine.rejectionReason(
            viewer: viewer, viewerPreferences: preferences,
            candidate: candidate, candidatePreferences: makePreferences()
        ) == .zodiacStrict)
    }

    @Test("Server zodiac affinity overrides local score when present")
    func serverAffinityPreferred() {
        let viewer = makeProfile(birth: (1994, 3, 30))
        var candidate = makeProfile(name: "Match", birth: (1994, 8, 5), gender: .man,
                                    interests: [.travel, .coffee, .art])
        candidate.zodiac.showSignOnProfile = true
        candidate.serverZodiacAffinity = 91
        var preferences = makePreferences()
        preferences.zodiac.mode = .soft
        let score = CompatibilityEngine.score(
            viewer: viewer, viewerPreferences: preferences,
            candidate: candidate, candidatePreferences: makePreferences()
        )
        #expect(score.zodiac == 91)
        #expect(score.isStrongZodiacMatch)
    }

    @Test("publicSign uses remoteZodiacSign when the owner shows it")
    func publicSignUsesRemote() {
        var profile = makeProfile(birth: (1994, 1, 1))
        profile.remoteZodiacSign = .scorpio
        profile.zodiac.showSignOnProfile = true
        #expect(profile.publicSign == .scorpio)
        profile.zodiac.showSignOnProfile = false
        #expect(profile.publicSign == nil)
    }

    @Test("Astrology never overrides essential filters")
    func astrologyCannotBypassFilters() {
        let viewer = makeProfile(birth: (1994, 3, 30))
        // Same fire element, perfect trine — but far too far away.
        let candidate = makeProfile(name: "Leo", birth: (1994, 8, 5), gender: .man, distance: 400)
        var preferences = makePreferences(distance: 25)
        preferences.zodiac = ZodiacSettings(showSignOnProfile: true, mode: .strict,
                                            preferredElements: [.fire])
        #expect(CompatibilityEngine.rejectionReason(
            viewer: viewer, viewerPreferences: preferences,
            candidate: candidate, candidatePreferences: makePreferences()
        ) == .distancePreference)
    }

    @Test("A paused profile is never shown")
    func pausedProfile() {
        var candidate = makeProfile(name: "Paused", gender: .man)
        candidate.privacy.profilePaused = true
        #expect(CompatibilityEngine.rejectionReason(
            viewer: makeProfile(), viewerPreferences: makePreferences(),
            candidate: candidate, candidatePreferences: makePreferences()
        ) == .paused)
    }

    @Test("A fully compatible candidate passes and scores")
    func compatiblePasses() {
        let viewer = makeProfile()
        let candidate = makeProfile(name: "Match", gender: .man,
                                    interests: [.travel, .coffee, .art])
        #expect(CompatibilityEngine.passesMandatoryFilters(
            viewer: viewer, viewerPreferences: makePreferences(),
            candidate: candidate, candidatePreferences: makePreferences()
        ))
        let score = CompatibilityEngine.score(
            viewer: viewer, viewerPreferences: makePreferences(),
            candidate: candidate, candidatePreferences: makePreferences()
        )
        #expect((1...99).contains(score.overall))
        #expect(score.sharedInterests.count == 3)
        #expect(!score.explanationEN.isEmpty)
        #expect(!score.explanationES.isEmpty)
    }

    @Test("Disabling zodiac removes it from the score entirely")
    func zodiacDisabled() {
        let viewer = makeProfile()
        var candidate = makeProfile(name: "NoAstro", gender: .man)
        candidate.zodiac = ZodiacSettings(showSignOnProfile: false, mode: .off)
        let result = CompatibilityEngine.score(
            viewer: viewer, viewerPreferences: makePreferences(),
            candidate: candidate, candidatePreferences: makePreferences()
        )
        #expect(result.zodiac == nil)
    }
}

// MARK: - Messaging

@Suite("Opening message rule")
@MainActor
struct MessagingTests {

    private func freshMatch() -> Match {
        Match(profile: makeProfile(name: "Them", gender: .man), createdAt: Date())
    }

    @Test("Exactly five unanswered messages are allowed")
    func fiveMessageLimit() {
        var match = freshMatch()
        for index in 1...5 {
            #expect(match.remainingOpeningMessages == Match.openingMessageLimit - (index - 1))
            match.messages.append(Message(sender: .me, text: "Hello \(index)", sentAt: Date()))
        }
        #expect(match.remainingOpeningMessages == 0)
        #expect(match.unansweredFromMe == 5)
        #expect(!match.isConversationOpen)
    }

    @Test("A reply unlocks the conversation")
    func replyUnlocks() {
        var match = freshMatch()
        for index in 1...5 {
            match.messages.append(Message(sender: .me, text: "Hi \(index)", sentAt: Date()))
        }
        match.messages.append(Message(sender: .them, text: "Hey", sentAt: Date()))
        #expect(match.isConversationOpen)
        #expect(match.unansweredFromMe == 0)
        #expect(match.remainingOpeningMessages == Int.max)
    }

    @Test("Abusive content is blocked before delivery")
    func abusiveBlocked() {
        if case .allowed = ContentModerator.screen("you are an idiot", conversationOpen: true) {
            Issue.record("Abusive message should be blocked")
        }
    }

    @Test("Off-platform links are blocked before the first reply and allowed after")
    func linkPolicy() {
        #expect(ContentModerator.screen("add me on whatsapp", conversationOpen: false) != .allowed)
        #expect(ContentModerator.screen("here it is https://example.com", conversationOpen: true) == .allowed)
    }

    @Test("Empty and filler messages are rejected")
    func spamGuards() {
        #expect(ContentModerator.screen("   ", conversationOpen: true) != .allowed)
        #expect(ContentModerator.screen("aaaaaaaaaaaaaaaa", conversationOpen: true) != .allowed)
    }
}

// MARK: - Match lifecycle

@Suite("Abandoned match lifecycle")
@MainActor
struct MatchLifecycleTests {

    @Test("Two days of silence triggers the confirmation prompt")
    func confirmationPrompt() {
        var match = Match(profile: makeProfile(name: "Them", gender: .man),
                          createdAt: Date().addingTimeInterval(-3 * 86_400))
        match.messages = [
            Message(sender: .them, text: "Hi there",
                    sentAt: Date().addingTimeInterval(-3 * 86_400))
        ]
        #expect(match.iOweReply)
        let silence = Date().timeIntervalSince(match.lastActivity)
        #expect(silence >= MatchWindow.silenceBeforeConfirmation)
    }

    @Test("Ending a match records a reason and an explanation for both sides")
    func endReasons() {
        for reason in [MatchEndReason.declinedContinuation, .expiredNoReply,
                       .expiredNoConfirmation, .unmatched, .blocked] {
            #expect(!reason.localizedExplanation.isEmpty)
        }
    }

    @Test("Window durations follow the product rules")
    func windows() {
        #expect(MatchWindow.silenceBeforeConfirmation == 2 * 24 * 3600)
        #expect(MatchWindow.graceAfterConfirmation == 7 * 24 * 3600)
    }

    @Test("Server time never moves backwards")
    func monotonicClock() {
        let first = ServerClock.shared.now
        ServerClock.shared.tick()
        #expect(ServerClock.shared.now >= first)
    }
}

// MARK: - Access & account

@Suite("Access model")
@MainActor
struct AccessTests {

    @Test("Trial state exposes full access, expired state does not")
    func accessStates() {
        #expect(AccessState.trial(daysRemaining: 12).hasFullAccess)
        #expect(AccessState.lifetime.hasFullAccess)
        #expect(!AccessState.trialExpired.hasFullAccess)
    }

    @Test("Trial length and product identifier are configuration, not constants")
    func configurable() {
        let configuration = AccessConfiguration(
            trialDays: 14, lifetimeProductID: "com.example.other", fallbackPriceLabel: "$4.99"
        )
        #expect(configuration.trialDays == 14)
        #expect(configuration.lifetimeProductID == "com.example.other")
    }

    @Test("Credentials are validated before any network call")
    func credentialValidation() {
        #expect(AuthService.isValidEmail("someone@velora.app"))
        #expect(!AuthService.isValidEmail("not-an-email"))
        #expect(AuthService.isStrongEnough("velora2026"))
        #expect(!AuthService.isStrongEnough("short"))
    }

    @Test("Profiles are incomplete until the required fields are filled")
    func profileCompleteness() {
        var profile = Profile()
        #expect(!profile.isComplete)
        profile = makeProfile()
        #expect(profile.isComplete)
        #expect(profile.isAdult)
    }

    @Test("Distance labels are rounded and never precise")
    func distancePrivacy() {
        var profile = makeProfile()
        profile.approximateDistanceKm = 0
        #expect(!profile.distanceLabel.isEmpty)
        profile.approximateDistanceKm = 37
        let label = profile.distanceLabel
        #expect(!label.isEmpty)
        // Coarse bucket only — never the exact stored kilometre value.
        #expect(!label.contains("37"))
    }
}
