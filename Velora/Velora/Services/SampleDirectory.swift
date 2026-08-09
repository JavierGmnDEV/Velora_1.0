//
//  SampleDirectory.swift
//  VELORA
//
//  ⚠️ DEMO DATA ONLY — NOT A PRODUCTION SERVICE.
//
//  This file is the single place where simulated people live. It exists so the
//  screens can be exercised before the backend is connected. `DirectoryService`
//  is the protocol the real implementation must adopt; swapping
//  `SampleDirectory` for `RemoteDirectory` is the only change required.
//

import Foundation

/// Candidate returned by a directory: a profile plus the preferences that
/// profile has set (needed for the mutual filter check).
nonisolated struct DirectoryCandidate: Identifiable, Sendable {
    var id: UUID { profile.id }
    let profile: Profile
    let preferences: DiscoveryPreferences
}

/// Contract for whatever supplies discoverable people.
protocol DirectoryService {
    func candidates() async throws -> [DirectoryCandidate]
    /// Whether this source contains real users. `false` gates the demo banner.
    var isLive: Bool { get }
}

/// Networked directory backed by `/v1/discovery/feed`.
struct RemoteDirectory: DirectoryService {
    var isLive: Bool { true }

    func candidates() async throws -> [DirectoryCandidate] {
        let profiles = try await VeloraApiClient.fetchFeed()
        return profiles.map { profile in
            var preferences = DiscoveryPreferences()
            preferences.interestedIn = Set(Gender.allCases)
            preferences.minAge = 18
            preferences.maxAge = 99
            preferences.goals = profile.goals.isEmpty ? [.stillFiguringOut] : profile.goals
            preferences.maxDistanceKm = 200
            return DirectoryCandidate(profile: profile, preferences: preferences)
        }
    }
}

struct SampleDirectory: DirectoryService {
    var isLive: Bool { false }

    func candidates() async throws -> [DirectoryCandidate] { Self.people }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.gregorianUTC.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }

    private static func openPreferences(
        interestedIn: Set<Gender>,
        minAge: Int,
        maxAge: Int,
        goals: Set<RelationshipGoal>,
        distance: Int = 120
    ) -> DiscoveryPreferences {
        var preferences = DiscoveryPreferences()
        preferences.interestedIn = interestedIn
        preferences.minAge = minAge
        preferences.maxAge = maxAge
        preferences.goals = goals
        preferences.maxDistanceKm = distance
        return preferences
    }

    static let people: [DirectoryCandidate] = [
        DirectoryCandidate(
            profile: {
                var p = Profile()
                p.displayName = "Sofía"
                p.birthDate = date(1996, 7, 14) // Cancer
                p.gender = .woman
                p.goals = [.longTerm]
                p.bio = T("Architect by day, terrible guitarist by night. I judge cities by their bakeries.",
                          "Arquitecta de día, guitarrista terrible de noche. Juzgo las ciudades por sus panaderías.")
                p.occupation = T("Architect", "Arquitecta")
                p.interests = [.travel, .coffee, .art, .cooking, .cinema]
                p.languages = ["Español", "English", "Italiano"]
                p.cityLabel = T("Madrid, Centro", "Madrid, Centro")
                p.approximateDistanceKm = 3
                p.photoNames = ["woman_rooftop_portrait"]
                p.verification = .photoVerified
                p.zodiac = ZodiacSettings(showSignOnProfile: true, mode: .soft)
                p.questionnaire = QuestionnaireAnswers(answers: [
                    "q_pace": 1, "q_conflict": 1, "q_texting": 1, "q_energy": 1,
                    "q_children": 1, "q_pets": 1, "q_alcohol": 0, "q_smoking": 2,
                    "q_faith": 1, "q_ambition": 1, "q_home": 0, "q_love_language": 0
                ])
                return p
            }(),
            preferences: openPreferences(interestedIn: [.man, .woman, .nonBinary], minAge: 26, maxAge: 44, goals: [.longTerm])
        ),
        DirectoryCandidate(
            profile: {
                var p = Profile()
                p.displayName = "Mateo"
                p.birthDate = date(1993, 11, 8) // Scorpio
                p.gender = .man
                p.goals = [.longTermOpenToShort]
                p.bio = T("Sound engineer. I'll take you to the small venue before the band gets famous.",
                          "Ingeniero de sonido. Te llevo a la sala pequeña antes de que la banda sea famosa.")
                p.occupation = T("Sound engineer", "Ingeniero de sonido")
                p.interests = [.liveMusic, .cinema, .wine, .travel, .photography]
                p.languages = ["Español", "English"]
                p.cityLabel = T("Madrid, Malasaña", "Madrid, Malasaña")
                p.approximateDistanceKm = 7
                p.photoNames = ["man_in_wine_bar"]
                p.verification = .idVerified
                p.zodiac = ZodiacSettings(showSignOnProfile: true, mode: .soft)
                p.questionnaire = QuestionnaireAnswers(answers: [
                    "q_pace": 1, "q_conflict": 0, "q_texting": 1, "q_energy": 2,
                    "q_children": 1, "q_pets": 0, "q_alcohol": 0, "q_smoking": 1,
                    "q_faith": 2, "q_ambition": 1, "q_home": 0, "q_love_language": 3
                ])
                return p
            }(),
            preferences: openPreferences(interestedIn: [.woman, .nonBinary], minAge: 25, maxAge: 40, goals: [.longTermOpenToShort])
        ),
        DirectoryCandidate(
            profile: {
                var p = Profile()
                p.displayName = "Lucía"
                p.birthDate = date(1994, 3, 30) // Aries
                p.gender = .woman
                p.goals = [.longTerm]
                p.bio = T("Emergency doctor, marathon runner, extremely competitive about board games.",
                          "Médica de urgencias, maratoniana y muy competitiva con los juegos de mesa.")
                p.occupation = T("Doctor", "Médica")
                p.interests = [.running, .hiking, .reading, .coffee, .travel, .yoga]
                p.languages = ["Español", "English", "Français"]
                p.cityLabel = T("Madrid, Chamberí", "Madrid, Chamberí")
                p.approximateDistanceKm = 12
                p.photoNames = ["woman_laughing_city_street"]
                p.verification = .photoVerified
                p.zodiac = ZodiacSettings(showSignOnProfile: true, mode: .strict, preferredElements: [.fire, .air])
                p.questionnaire = QuestionnaireAnswers(answers: [
                    "q_pace": 2, "q_conflict": 0, "q_texting": 0, "q_energy": 1,
                    "q_children": 0, "q_pets": 0, "q_alcohol": 1, "q_smoking": 2,
                    "q_faith": 2, "q_ambition": 0, "q_home": 0, "q_love_language": 0
                ])
                return p
            }(),
            preferences: openPreferences(interestedIn: [.man, .woman], minAge: 28, maxAge: 45, goals: [.longTerm], distance: 40)
        ),
        DirectoryCandidate(
            profile: {
                var p = Profile()
                p.displayName = "Daniel"
                p.birthDate = date(1997, 9, 2) // Virgo
                p.gender = .man
                p.goals = [.longTerm]
                p.bio = T("Bookshop owner. Ask me for a recommendation and clear your weekend.",
                          "Dueño de una librería. Pídeme una recomendación y despeja el fin de semana.")
                p.occupation = T("Bookseller", "Librero")
                p.interests = [.reading, .coffee, .theatre, .cooking, .languages]
                p.languages = ["Español", "English", "Português"]
                p.cityLabel = T("Madrid, Lavapiés", "Madrid, Lavapiés")
                p.approximateDistanceKm = 5
                p.photoNames = ["man_with_glasses_bookshop"]
                p.verification = .photoVerified
                p.zodiac = ZodiacSettings(showSignOnProfile: false, mode: .off)
                p.questionnaire = QuestionnaireAnswers(answers: [
                    "q_pace": 0, "q_conflict": 1, "q_texting": 2, "q_energy": 0,
                    "q_children": 0, "q_pets": 1, "q_alcohol": 1, "q_smoking": 2,
                    "q_faith": 1, "q_ambition": 2, "q_home": 0, "q_love_language": 1
                ])
                return p
            }(),
            preferences: openPreferences(interestedIn: [.woman, .nonBinary, .other], minAge: 24, maxAge: 40, goals: [.longTerm])
        ),
        DirectoryCandidate(
            profile: {
                var p = Profile()
                p.displayName = "Noa"
                p.birthDate = date(1995, 1, 28) // Aquarius
                p.gender = .nonBinary
                p.goals = [.longTermOpenToShort]
                p.bio = T("Product designer. Weekend potter, weekday minimalist. Dogs > small talk.",
                          "Diseñadora de producto. Ceramista los fines de semana. Perros > charla trivial.")
                p.occupation = T("Product designer", "Diseñadora de producto")
                p.interests = [.art, .photography, .pets, .gaming, .coffee, .dancing]
                p.languages = ["Español", "English"]
                p.cityLabel = T("Madrid, Chueca", "Madrid, Chueca")
                p.approximateDistanceKm = 9
                p.photoNames = ["androgynous_person_blazer"]
                p.verification = .idVerified
                p.zodiac = ZodiacSettings(showSignOnProfile: true, mode: .soft, preferredElements: [.air, .fire])
                p.questionnaire = QuestionnaireAnswers(answers: [
                    "q_pace": 1, "q_conflict": 1, "q_texting": 1, "q_energy": 1,
                    "q_children": 2, "q_pets": 0, "q_alcohol": 0, "q_smoking": 2,
                    "q_faith": 2, "q_ambition": 1, "q_home": 1, "q_love_language": 2
                ])
                return p
            }(),
            preferences: openPreferences(interestedIn: [.woman, .nonBinary, .man, .other], minAge: 24, maxAge: 42, goals: [.longTermOpenToShort])
        ),
        DirectoryCandidate(
            profile: {
                var p = Profile()
                p.displayName = "Carmen"
                p.birthDate = date(1979, 5, 19) // Taurus
                p.gender = .woman
                p.goals = [.longTerm]
                p.bio = T("Restarted at fifty-something and never felt better. Looking for calm company and long dinners.",
                          "Volví a empezar pasados los cuarenta y nunca me sentí mejor. Busco compañía tranquila y cenas largas.")
                p.occupation = T("Notary", "Notaria")
                p.interests = [.wine, .cooking, .theatre, .travel, .volunteering]
                p.languages = ["Español"]
                p.cityLabel = T("Madrid, Salamanca", "Madrid, Salamanca")
                p.approximateDistanceKm = 15
                p.photoNames = ["woman_by_window_portrait"]
                p.verification = .photoVerified
                p.zodiac = ZodiacSettings(showSignOnProfile: true, mode: .soft)
                p.questionnaire = QuestionnaireAnswers(answers: [
                    "q_pace": 0, "q_conflict": 1, "q_texting": 2, "q_energy": 0,
                    "q_children": 2, "q_pets": 1, "q_alcohol": 0, "q_smoking": 2,
                    "q_faith": 0, "q_ambition": 1, "q_home": 0, "q_love_language": 0
                ])
                return p
            }(),
            preferences: openPreferences(interestedIn: [.man, .woman], minAge: 40, maxAge: 62, goals: [.longTerm], distance: 60)
        )
    ]
}

