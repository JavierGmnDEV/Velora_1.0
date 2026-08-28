//
//  CompatibilityEngine.swift
//  VELORA
//
//  Two clearly separated stages:
//
//  1. `passesMandatoryFilters` — hard, mutual gate. A profile that fails is
//     NEVER shown, whatever its score. Astrology can only participate here when
//     the user explicitly set the zodiac mode to `.strict`.
//  2. `score` — soft ranking. Weighted, explainable, and zodiac carries a small
//     optional weight that can be removed entirely.
//

import Foundation

/// Tunable weights so the ranking model can be adjusted (or served remotely)
/// without touching the call sites.
struct CompatibilityWeights: Sendable {
    var interests: Double = 0.28
    var values: Double = 0.26
    var goals: Double = 0.22
    var lifestyle: Double = 0.16
    /// Deliberately small: astrology is a light, optional signal.
    var zodiac: Double = 0.08

    static let `default` = CompatibilityWeights()
    /// Weights used when either side disabled astrology; zodiac mass is
    /// redistributed to the substantive signals.
    static let withoutZodiac = CompatibilityWeights(
        interests: 0.30, values: 0.28, goals: 0.24, lifestyle: 0.18, zodiac: 0
    )
}

enum CompatibilityEngine {

    // MARK: - Stage 1: mandatory, mutual filters

    /// Reasons a candidate was excluded. Useful for tests and diagnostics.
    enum Rejection: String, Sendable {
        case notAdult, agePreference, distancePreference, genderPreference
        case relationshipGoal, zodiacStrict, paused, blocked, alreadySeen
    }

    /// Mutual gate: **both** users must satisfy each other's essential filters.
    static func rejectionReason(
        viewer: Profile,
        viewerPreferences: DiscoveryPreferences,
        candidate: Profile,
        candidatePreferences: DiscoveryPreferences
    ) -> Rejection? {
        guard viewer.isAdult, candidate.isAdult else { return .notAdult }
        guard !candidate.privacy.profilePaused else { return .paused }

        // Age — both directions.
        guard (viewerPreferences.minAge...viewerPreferences.maxAge).contains(candidate.age) else {
            return .agePreference
        }
        guard (candidatePreferences.minAge...candidatePreferences.maxAge).contains(viewer.age) else {
            return .agePreference
        }

        // Distance — the stricter of the two radii wins.
        let radius = min(viewerPreferences.maxDistanceKm, candidatePreferences.maxDistanceKm)
        guard candidate.approximateDistanceKm <= radius else { return .distancePreference }

        // Gender / who each side wants to meet — both directions.
        guard viewerPreferences.interestedIn.contains(candidate.gender) else { return .genderPreference }
        guard candidatePreferences.interestedIn.contains(viewer.gender) else { return .genderPreference }

        // Relationship intent — both directions; any compatible pair across sets is enough.
        guard viewerPreferences.goals.isCompatible(with: candidate.goals),
              candidate.goals.isCompatible(with: viewerPreferences.goals) else {
            return .relationshipGoal
        }

        // Zodiac is a hard filter ONLY when explicitly set to strict.
        if viewerPreferences.zodiac.mode == .strict,
           !viewerPreferences.zodiac.accepts(candidate.effectiveSign) {
            return .zodiacStrict
        }
        if candidatePreferences.zodiac.mode == .strict,
           !candidatePreferences.zodiac.accepts(viewer.effectiveSign) {
            return .zodiacStrict
        }

        return nil
    }

    static func passesMandatoryFilters(
        viewer: Profile,
        viewerPreferences: DiscoveryPreferences,
        candidate: Profile,
        candidatePreferences: DiscoveryPreferences
    ) -> Bool {
        rejectionReason(
            viewer: viewer,
            viewerPreferences: viewerPreferences,
            candidate: candidate,
            candidatePreferences: candidatePreferences
        ) == nil
    }

    // MARK: - Stage 2: explainable soft score

    static func score(
        viewer: Profile,
        viewerPreferences: DiscoveryPreferences,
        candidate: Profile,
        candidatePreferences: DiscoveryPreferences
    ) -> CompatibilityResult {
        let shared = Array(viewer.interests.intersection(candidate.interests))
            .sorted { $0.rawValue < $1.rawValue }

        let interestScore = interestAffinity(viewer.interests, candidate.interests)
        let (valueScore, lifestyleScore) = questionnaireAffinity(
            viewer.questionnaire, candidate.questionnaire
        )
        let goalScore = goalAffinity(viewerPreferences.goals, candidate.goals)

        // Zodiac participates only when both sides allow it.
        let zodiacEnabled = viewerPreferences.zodiac.mode != .off
            && candidate.zodiac.allowsAffinityDisplay
        var affinity: ZodiacAffinity? = zodiacEnabled
            ? ZodiacCompatibility.affinity(viewer.effectiveSign, candidate.effectiveSign)
            : nil
        if zodiacEnabled, let server = candidate.serverZodiacAffinity, let local = affinity {
            affinity = ZodiacAffinity(
                score: server,
                headline: local.headline,
                strength: local.strength,
                challenge: local.challenge
            )
        }

        let weights = zodiacEnabled ? CompatibilityWeights.default : .withoutZodiac
        let weighted =
            Double(interestScore) * weights.interests
            + Double(valueScore) * weights.values
            + Double(goalScore) * weights.goals
            + Double(lifestyleScore) * weights.lifestyle
            + Double(affinity?.score ?? 0) * weights.zodiac

        let overall = Int(weighted.rounded())

        let (en, es) = explanation(
            overall: overall,
            shared: shared,
            goalScore: goalScore,
            valueScore: valueScore,
            zodiac: affinity,
            candidate: candidate
        )

        return CompatibilityResult(
            overall: max(1, min(99, overall)),
            interests: interestScore,
            values: valueScore,
            goals: goalScore,
            lifestyle: lifestyleScore,
            zodiac: affinity?.score,
            sharedInterests: shared,
            explanationEN: en,
            explanationES: es
        )
    }

    // MARK: Components

    private static func interestAffinity(_ a: Set<Interest>, _ b: Set<Interest>) -> Int {
        guard !a.isEmpty, !b.isEmpty else { return 50 }
        let shared = Double(a.intersection(b).count)
        let union = Double(a.union(b).count)
        let jaccard = shared / union
        // Map a realistic overlap range (0…0.5) onto 40…96.
        return Int((40 + min(1, jaccard / 0.5) * 56).rounded())
    }

    /// Returns (valuesScore, lifestyleScore) derived from private answers.
    private static func questionnaireAffinity(
        _ a: QuestionnaireAnswers, _ b: QuestionnaireAnswers
    ) -> (Int, Int) {
        var buckets: [QuestionCategory: (matched: Double, total: Double)] = [:]

        for question in QuestionBank.all {
            guard let answerA = a[question.id], let answerB = b[question.id] else { continue }
            let optionCount = max(1, question.optionsEN.count - 1)
            let distance = Double(abs(answerA - answerB)) / Double(optionCount)
            let closeness = 1 - distance
            var bucket = buckets[question.category] ?? (0, 0)
            bucket.matched += closeness * question.weight
            bucket.total += question.weight
            buckets[question.category] = bucket
        }

        func score(_ categories: [QuestionCategory]) -> Int {
            let selected = categories.compactMap { buckets[$0] }
            let total = selected.reduce(0.0) { $0 + $1.total }
            guard total > 0 else { return 55 } // neutral when unanswered
            let matched = selected.reduce(0.0) { $0 + $1.matched }
            return Int(((matched / total) * 100).rounded())
        }

        return (score([.values, .communication]), score([.lifestyle, .family, .social]))
    }

    private static func goalAffinity(_ a: Set<RelationshipGoal>, _ b: Set<RelationshipGoal>) -> Int {
        guard !a.isEmpty, !b.isEmpty else { return 50 }
        var best = 40
        for mine in a {
            for theirs in b {
                if mine == theirs { best = max(best, 96) }
                else if mine.isCompatible(with: theirs) { best = max(best, 78) }
            }
        }
        return best
    }

    // MARK: Explanation

    private static func explanation(
        overall: Int,
        shared: [Interest],
        goalScore: Int,
        valueScore: Int,
        zodiac: ZodiacAffinity?,
        candidate: Profile
    ) -> (String, String) {
        var partsEN: [String] = []
        var partsES: [String] = []

        if shared.count >= 2 {
            let names = shared.prefix(2).map(\.localizedName).joined(separator: ", ")
            partsEN.append("shared interests (\(names))")
            partsES.append("intereses en común (\(names))")
        } else if let first = shared.first {
            partsEN.append("a shared interest in \(first.localizedName.lowercased())")
            partsES.append("un interés común por \(first.localizedName.lowercased())")
        }

        if goalScore >= 90 {
            partsEN.append("the same relationship goal")
            partsES.append("el mismo objetivo de relación")
        } else if goalScore >= 70 {
            partsEN.append("compatible relationship goals")
            partsES.append("objetivos de relación compatibles")
        }

        if valueScore >= 75 {
            partsEN.append("similar values and communication style")
            partsES.append("valores y estilo de comunicación parecidos")
        }

        if let zodiac, zodiac.score >= 80, let sign = candidate.publicSign {
            partsEN.append("zodiac affinity with \(sign.localizedName)")
            partsES.append("afinidad zodiacal con \(sign.localizedName)")
        }

        guard !partsEN.isEmpty else {
            return (
                "Different profiles that could still surprise you — start with a question about their photos.",
                "Perfiles distintos que aún podrían sorprenderte: empieza con una pregunta sobre sus fotos."
            )
        }

        let level = overall >= 80
            ? ("High compatibility", "Compatibilidad alta")
            : overall >= 65 ? ("Good compatibility", "Buena compatibilidad")
                            : ("Some compatibility", "Cierta compatibilidad")

        return (
            "\(level.0) because of " + partsEN.joined(separator: ", ") + ".",
            "\(level.1) por " + partsES.joined(separator: ", ") + "."
        )
    }
}
