//
//  DailyHoroscope.swift
//  VELORA
//
//  Deterministic daily readings per sign. Same sign + same calendar day always
//  yields the same text, so the reading feels stable across relaunches.
//  Entertainment only — see ZodiacCompatibility.disclaimer.
//

import Foundation

struct DailyHoroscope: Sendable {
    let sign: ZodiacSign
    let date: Date
    let title: String
    let mood: String
    let love: String
    let energy: String
    let advice: String
    let luckyFocus: String

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.locale = LanguageStore.shared.current.locale
        formatter.dateStyle = .full
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

enum DailyHoroscopeEngine {
    /// Reading for `sign` on `date` (defaults to “today” in the active locale calendar).
    static func reading(for sign: ZodiacSign, on date: Date = Date()) -> DailyHoroscope {
        let day = dayIndex(for: date)
        let seed = sign.wheelIndex * 97 + day

        return DailyHoroscope(
            sign: sign,
            date: date,
            title: pick(titles, seed: seed),
            mood: pick(moods(for: sign), seed: seed &+ 11),
            love: pick(loveLines(for: sign), seed: seed &+ 23),
            energy: pick(energyLines(for: sign), seed: seed &+ 37),
            advice: pick(adviceLines(for: sign), seed: seed &+ 53),
            luckyFocus: pick(foci(for: sign), seed: seed &+ 71)
        )
    }

    /// Top signs ranked by affinity with `sign` (excluding self).
    static func mostCompatibleSigns(with sign: ZodiacSign, limit: Int = 4) -> [(ZodiacSign, ZodiacAffinity)] {
        ZodiacSign.allCases
            .filter { $0 != sign }
            .map { ($0, ZodiacCompatibility.affinity(sign, $0)) }
            .sorted { $0.1.score > $1.1.score }
            .prefix(limit)
            .map { ($0.0, $0.1) }
    }

    // MARK: - Internals

    private static func dayIndex(for date: Date) -> Int {
        Calendar.gregorianUTC.ordinality(of: .day, in: .year, for: date) ?? 1
    }

    private static func pick(_ options: [String], seed: Int) -> String {
        guard !options.isEmpty else { return "" }
        let index = abs(seed) % options.count
        return options[index]
    }

    private static let titles: [String] = [
        T("A clear signal day", "Un día de señales claras"),
        T("Soft momentum", "Impulso suave"),
        T("Open heart, steady pace", "Corazón abierto, ritmo firme"),
        T("Quiet magnetism", "Magnetismo silencioso"),
        T("Lucky conversations", "Conversaciones afortunadas"),
        T("A warmer evening", "Una noche más cálida"),
        T("Trust your timing", "Confía en tu momento"),
        T("Something clicks", "Algo encaja")
    ]

    private static func moods(for sign: ZodiacSign) -> [String] {
        switch sign.element {
        case .fire:
            return [
                T("Bold and playful — you want honest sparks, not small talk.",
                  "Audaz y juguetón: quieres chispas honestas, no conversaciones vacías."),
                T("Warm confidence. People notice when you walk into a room.",
                  "Confianza cálida. La gente nota cuando entras en una habitación."),
                T("Restless in a good way — channel it toward one real connection.",
                  "Inquietud buena: canalízala hacia una conexión real.")
            ]
        case .earth:
            return [
                T("Grounded and selective. Quality over quantity feels right.",
                  "Con los pies en la tierra y selectivo. Hoy manda la calidad."),
                T("Calm presence. You don't need to force anything to be attractive.",
                  "Presencia calmada. No necesitas forzar nada para atraer."),
                T("Practical romance — a thoughtful message beats a grand gesture.",
                  "Romance práctico: un mensaje atento vale más que un gran gesto.")
            ]
        case .air:
            return [
                T("Curious and light. Wit opens more doors than intensity today.",
                  "Curioso y ligero. El ingenio abre más puertas que la intensidad."),
                T("Social breeze — short chats can turn into something lasting.",
                  "Brisa social: un chat breve puede volverse algo duradero."),
                T("Your mind is sparkling. Ask the question you've been holding.",
                  "Tu mente brilla. Haz la pregunta que llevas guardando.")
            ]
        case .water:
            return [
                T("Deeply receptive. You read between the lines with ease.",
                  "Muy receptivo. Lees entre líneas con facilidad."),
                T("Tender focus — protect your energy and let the right people closer.",
                  "Enfoque tierno: cuida tu energía y acerca a las personas correctas."),
                T("Emotional clarity after a quiet morning. Follow the feeling.",
                  "Claridad emocional tras una mañana tranquila. Sigue lo que sientes.")
            ]
        }
    }

    private static func loveLines(for sign: ZodiacSign) -> [String] {
        let name = sign.localizedName
        return [
            T("In love, \(name) thrives when honesty comes early. A sincere opener beats a perfect line.",
              "En el amor, \(name) brilla cuando la honestidad llega pronto. Una apertura sincera gana a la frase perfecta."),
            T("Someone with complementary energy may message first. Stay open without rushing the story.",
              "Alguien con energía complementaria puede escribir primero. Mantente abierto sin precipitar la historia."),
            T("Chemistry shows up in small details today — shared humor, similar pace, matching intentions.",
              "La química aparece en detalles: humor compartido, ritmo parecido, intenciones alineadas."),
            T("If you're already talking to someone, a vulnerable sentence unlocks more than another compliment.",
              "Si ya hablas con alguien, una frase vulnerable abre más que otro cumplido."),
            T("Attraction favors patience. Let interest breathe before planning the next step.",
              "La atracción premia la paciencia. Deja que el interés respire antes del siguiente paso.")
        ]
    }

    private static func energyLines(for sign: ZodiacSign) -> [String] {
        switch sign.element {
        case .fire:
            return [
                T("High voltage until mid-afternoon — then slow down and listen more than you speak.",
                  "Alta energía hasta media tarde: luego baja el ritmo y escucha más de lo que hablas."),
                T("Your initiative is magnetic. Use it to start one conversation you'd usually postpone.",
                  "Tu iniciativa atrae. Úsala para empezar una conversación que sueles posponer.")
            ]
        case .earth:
            return [
                T("Steady stamina. Consistency in how you show up matters more than intensity.",
                  "Resistencia estable. La constancia en cómo te muestras importa más que la intensidad."),
                T("A practical win early in the day frees emotional space for connection later.",
                  "Un logro práctico temprano libera espacio emocional para conectar después.")
            ]
        case .air:
            return [
                T("Ideas move fast. Capture one insight about what you really want from dating.",
                  "Las ideas van rápido. Ancla una intuición sobre lo que quieres de verdad al conocer gente."),
                T("Social energy peaks in short bursts — quality exchanges over endless scrolling.",
                  "La energía social llega a ráfagas: mejor intercambios de calidad que scroll infinito.")
            ]
        case .water:
            return [
                T("Sensitivity is your strength. Choose environments that feel emotionally safe.",
                  "La sensibilidad es tu fuerza. Elige entornos que se sientan emocionalmente seguros."),
                T("A quiet reset (walk, music, journaling) sharpens your intuition with people.",
                  "Un reset tranquilo (paseo, música, escribir) afila tu intuición con la gente.")
            ]
        }
    }

    private static func adviceLines(for sign: ZodiacSign) -> [String] {
        [
            T("Lead with curiosity: ask what made them smile this week.",
              "Lidera con curiosidad: pregunta qué les hizo sonreír esta semana."),
            T("Don't hide your intentions. Clear goals attract clearer matches.",
              "No ocultes tus intenciones. Metas claras atraen matches más claros."),
            T("Reply when you feel present — rushed messages rarely land well.",
              "Responde cuando estés presente: los mensajes apresurados rara vez funcionan."),
            T("Celebrate small compatibility signals instead of hunting for perfection.",
              "Celebra señales pequeñas de compatibilidad en lugar de buscar la perfección."),
            T("If something feels off, trust it. Your filters exist for a reason.",
              "Si algo no encaja, confía. Tus filtros existen por una razón.")
        ]
    }

    private static func foci(for sign: ZodiacSign) -> [String] {
        switch sign.element {
        case .fire: [
            T("Courageous honesty", "Honestidad valiente"),
            T("Shared adventure", "Aventura compartida"),
            T("Playful flirtation", "Coqueteo juguetón")
        ]
        case .earth: [
            T("Reliable presence", "Presencia fiable"),
            T("Slow-burn chemistry", "Química de fuego lento"),
            T("Everyday tenderness", "Ternura cotidiana")
        ]
        case .air: [
            T("Witty conversation", "Conversación ingeniosa"),
            T("Mental spark", "Chispa mental"),
            T("New perspectives", "Nuevas perspectivas")
        ]
        case .water: [
            T("Emotional safety", "Seguridad emocional"),
            T("Deep listening", "Escucha profunda"),
            T("Gentle intimacy", "Intimidad suave")
        ]
        }
    }
}
