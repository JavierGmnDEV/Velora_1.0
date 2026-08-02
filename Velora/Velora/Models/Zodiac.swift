//
//  Zodiac.swift
//  VELORA
//
//  Western zodiac sign derivation, elements and *optional* affinity scoring.
//
//  IMPORTANT PRODUCT RULE: zodiac affinity is entertainment and social discovery
//  only. It is never used to infer sensitive attributes, and it can never relax
//  or override the mandatory preference filters (age, distance, gender, goal).
//

import Foundation

enum ZodiacElement: String, Codable, CaseIterable, Sendable {
    case fire, earth, air, water

    var localizedName: String {
        switch self {
        case .fire: T("Fire", "Fuego")
        case .earth: T("Earth", "Tierra")
        case .air: T("Air", "Aire")
        case .water: T("Water", "Agua")
        }
    }

    var symbolName: String {
        switch self {
        case .fire: "flame.fill"
        case .earth: "leaf.fill"
        case .air: "wind"
        case .water: "drop.fill"
        }
    }
}

enum ZodiacSign: String, Codable, CaseIterable, Identifiable, Sendable {
    case aries, taurus, gemini, cancer, leo, virgo
    case libra, scorpio, sagittarius, capricorn, aquarius, pisces

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .aries: T("Aries", "Aries")
        case .taurus: T("Taurus", "Tauro")
        case .gemini: T("Gemini", "Géminis")
        case .cancer: T("Cancer", "Cáncer")
        case .leo: T("Leo", "Leo")
        case .virgo: T("Virgo", "Virgo")
        case .libra: T("Libra", "Libra")
        case .scorpio: T("Scorpio", "Escorpio")
        case .sagittarius: T("Sagittarius", "Sagitario")
        case .capricorn: T("Capricorn", "Capricornio")
        case .aquarius: T("Aquarius", "Acuario")
        case .pisces: T("Pisces", "Piscis")
        }
    }

    var glyph: String {
        switch self {
        case .aries: "♈︎"
        case .taurus: "♉︎"
        case .gemini: "♊︎"
        case .cancer: "♋︎"
        case .leo: "♌︎"
        case .virgo: "♍︎"
        case .libra: "♎︎"
        case .scorpio: "♏︎"
        case .sagittarius: "♐︎"
        case .capricorn: "♑︎"
        case .aquarius: "♒︎"
        case .pisces: "♓︎"
        }
    }

    var element: ZodiacElement {
        switch self {
        case .aries, .leo, .sagittarius: .fire
        case .taurus, .virgo, .capricorn: .earth
        case .gemini, .libra, .aquarius: .air
        case .cancer, .scorpio, .pisces: .water
        }
    }

    /// Zero-based position on the zodiac wheel, used for aspect math.
    var wheelIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    var dateRangeDescription: String {
        switch self {
        case .aries: T("Mar 21 – Apr 19", "21 mar – 19 abr")
        case .taurus: T("Apr 20 – May 20", "20 abr – 20 may")
        case .gemini: T("May 21 – Jun 20", "21 may – 20 jun")
        case .cancer: T("Jun 21 – Jul 22", "21 jun – 22 jul")
        case .leo: T("Jul 23 – Aug 22", "23 jul – 22 ago")
        case .virgo: T("Aug 23 – Sep 22", "23 ago – 22 sep")
        case .libra: T("Sep 23 – Oct 22", "23 sep – 22 oct")
        case .scorpio: T("Oct 23 – Nov 21", "23 oct – 21 nov")
        case .sagittarius: T("Nov 22 – Dec 21", "22 nov – 21 dic")
        case .capricorn: T("Dec 22 – Jan 19", "22 dic – 19 ene")
        case .aquarius: T("Jan 20 – Feb 18", "20 ene – 18 feb")
        case .pisces: T("Feb 19 – Mar 20", "19 feb – 20 mar")
        }
    }

    /// Derives the western sun sign from a birth date, inclusive on both
    /// boundary days. Boundary days are covered by the unit tests.
    static func from(birthDate: Date, calendar: Calendar = .gregorianUTC) -> ZodiacSign {
        let parts = calendar.dateComponents([.month, .day], from: birthDate)
        guard let month = parts.month, let day = parts.day else { return .aries }
        return from(month: month, day: day)
    }

    static func from(month: Int, day: Int) -> ZodiacSign {
        switch (month, day) {
        case (1, 1...19): return .capricorn
        case (1, _): return .aquarius
        case (2, 1...18): return .aquarius
        case (2, _): return .pisces
        case (3, 1...20): return .pisces
        case (3, _): return .aries
        case (4, 1...19): return .aries
        case (4, _): return .taurus
        case (5, 1...20): return .taurus
        case (5, _): return .gemini
        case (6, 1...20): return .gemini
        case (6, _): return .cancer
        case (7, 1...22): return .cancer
        case (7, _): return .leo
        case (8, 1...22): return .leo
        case (8, _): return .virgo
        case (9, 1...22): return .virgo
        case (9, _): return .libra
        case (10, 1...22): return .libra
        case (10, _): return .scorpio
        case (11, 1...21): return .scorpio
        case (11, _): return .sagittarius
        case (12, 1...21): return .sagittarius
        default: return .capricorn
        }
    }
}

extension Calendar {
    /// Stable calendar for date math that must not shift with the device time zone.
    static var gregorianUTC: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }
}

// MARK: - Affinity

/// Result of comparing two signs: a 0–100 affinity plus a short, human
/// explanation of strengths and challenges.
struct ZodiacAffinity: Sendable {
    let score: Int
    let headline: String
    let strength: String
    let challenge: String
}

enum ZodiacCompatibility {
    /// Classic aspect model: same element and trine aspects score highest,
    /// squares and oppositions score lowest, with a stable deterministic result.
    static func affinity(_ a: ZodiacSign, _ b: ZodiacSign) -> ZodiacAffinity {
        let distance = abs(a.wheelIndex - b.wheelIndex)
        let aspect = min(distance, 12 - distance)

        let base: Int
        switch aspect {
        case 0: base = a == b ? 78 : 78          // conjunction
        case 4: base = 94                          // trine
        case 2: base = 86                          // sextile
        case 6: base = 72                          // opposition — attraction with friction
        case 5: base = 62                          // quincunx
        case 1: base = 58                          // semi-sextile
        case 3: base = 54                          // square
        default: base = 60
        }

        let elementBonus = a.element == b.element ? 4 : 0
        let score = max(35, min(98, base + elementBonus))

        return ZodiacAffinity(
            score: score,
            headline: headline(for: aspect),
            strength: strength(a, b, aspect: aspect),
            challenge: challenge(a, b, aspect: aspect)
        )
    }

    private static func headline(for aspect: Int) -> String {
        switch aspect {
        case 4: T("Natural harmony", "Armonía natural")
        case 2: T("Easy chemistry", "Química fácil")
        case 0: T("Mirrored energy", "Energía reflejada")
        case 6: T("Magnetic opposites", "Opuestos magnéticos")
        case 3: T("Creative tension", "Tensión creativa")
        default: T("Curious pairing", "Combinación curiosa")
        }
    }

    private static func strength(_ a: ZodiacSign, _ b: ZodiacSign, aspect: Int) -> String {
        if a.element == b.element {
            return T(
                "You share the \(a.element.localizedName.lowercased()) element, so you tend to read each other's mood without explaining it.",
                "Comparten el elemento \(a.element.localizedName.lowercased()), así que suelen entender el estado de ánimo del otro sin explicarlo."
            )
        }
        switch aspect {
        case 4, 2:
            return T(
                "\(a.localizedName) and \(b.localizedName) usually build momentum together — plans turn into real plans.",
                "\(a.localizedName) y \(b.localizedName) suelen avanzar juntos: los planes se convierten en planes reales."
            )
        case 6:
            return T(
                "Opposite signs balance each other: what one avoids, the other handles naturally.",
                "Los signos opuestos se equilibran: lo que uno evita, el otro lo maneja con naturalidad."
            )
        default:
            return T(
                "Different rhythms can keep the conversation interesting for a long time.",
                "Ritmos distintos pueden mantener la conversación interesante durante mucho tiempo."
            )
        }
    }

    private static func challenge(_ a: ZodiacSign, _ b: ZodiacSign, aspect: Int) -> String {
        switch aspect {
        case 3:
            return T(
                "Both like to lead. Agreeing early on who decides what avoids friction.",
                "A ambos les gusta llevar la iniciativa. Acordar pronto quién decide qué evita fricciones."
            )
        case 6:
            return T(
                "Your paces differ. Saying what you need out loud matters more than usual here.",
                "Sus ritmos son distintos. Decir en voz alta lo que necesitan importa más de lo habitual."
            )
        case 0:
            return T(
                "Very similar habits can mean nobody pushes the other out of routine.",
                "Hábitos muy parecidos pueden hacer que nadie saque al otro de la rutina."
            )
        default:
            return T(
                "Give each other room: you process decisions on different timelines.",
                "Dense espacio: procesan las decisiones en tiempos diferentes."
            )
        }
    }

    static var disclaimer: String {
        T(
            "Zodiac affinity in VELORA is for social discovery and entertainment. It is not a scientific assessment and does not predict the success of a relationship.",
            "La afinidad zodiacal en VELORA tiene fines sociales y de entretenimiento. No es una evaluación científica ni predice el éxito de una relación."
        )
    }
}
