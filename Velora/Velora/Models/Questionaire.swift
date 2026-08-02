//
//  Questionnaire.swift
//  VELORA
//
//  Optional compatibility questionnaire. Answers are private: they are used to
//  compute a score and a short explanation, and are never shown to other users.
//

import Foundation

enum QuestionCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case values, communication, lifestyle, family, social

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .values: T("Values", "Valores")
        case .communication: T("Communication", "Comunicación")
        case .lifestyle: T("Lifestyle", "Estilo de vida")
        case .family: T("Family & future", "Familia y futuro")
        case .social: T("Social life", "Vida social")
        }
    }
}

/// A single multiple-choice question with an ordinal scale, so two answers can
/// be compared by distance rather than strict equality.
struct CompatibilityQuestion: Identifiable, Sendable {
    let id: String
    let category: QuestionCategory
    let english: String
    let spanish: String
    let optionsEN: [String]
    let optionsES: [String]
    /// Contribution of this question inside its category (0...1).
    let weight: Double

    var prompt: String { T(english, spanish) }
    var options: [String] { LanguageStore.shared.current == .english ? optionsEN : optionsES }
}

enum QuestionBank {
    static let all: [CompatibilityQuestion] = [
        .init(id: "q_pace", category: .values,
              english: "How fast do you like a relationship to move?",
              spanish: "¿A qué ritmo te gusta que avance una relación?",
              optionsEN: ["Slowly, step by step", "At a natural pace", "Quickly when it feels right"],
              optionsES: ["Despacio, paso a paso", "A un ritmo natural", "Rápido cuando se siente bien"],
              weight: 1.0),
        .init(id: "q_conflict", category: .communication,
              english: "When there is a disagreement, you prefer to…",
              spanish: "Cuando hay un desacuerdo, prefieres…",
              optionsEN: ["Talk it out immediately", "Take a moment, then talk", "Let it cool down for a day"],
              optionsES: ["Hablarlo de inmediato", "Tomar un momento y hablar", "Dejarlo enfriar un día"],
              weight: 1.0),
        .init(id: "q_texting", category: .communication,
              english: "Your ideal messaging rhythm is…",
              spanish: "Tu ritmo ideal de mensajes es…",
              optionsEN: ["All day, constantly", "A few times a day", "Once a day is plenty"],
              optionsES: ["Todo el día, constante", "Varias veces al día", "Una vez al día es suficiente"],
              weight: 0.7),
        .init(id: "q_energy", category: .social,
              english: "A perfect Saturday night looks like…",
              spanish: "Un sábado perfecto por la noche es…",
              optionsEN: ["Dinner at home", "Small gathering with friends", "Out until late"],
              optionsES: ["Cena en casa", "Reunión pequeña con amigos", "Salir hasta tarde"],
              weight: 0.8),
        .init(id: "q_children", category: .family,
              english: "Do you want children?",
              spanish: "¿Quieres tener hijos?",
              optionsEN: ["Yes, I do", "Open to it", "No, I don't", "Prefer not to say"],
              optionsES: ["Sí, quiero", "Estoy abierto/a", "No quiero", "Prefiero no decirlo"],
              weight: 1.4),
        .init(id: "q_pets", category: .lifestyle,
              english: "Pets in your life?",
              spanish: "¿Mascotas en tu vida?",
              optionsEN: ["I have pets", "I love them", "Not for me", "Prefer not to say"],
              optionsES: ["Tengo mascotas", "Me encantan", "No es lo mío", "Prefiero no decirlo"],
              weight: 0.6),
        .init(id: "q_alcohol", category: .lifestyle,
              english: "Alcohol?",
              spanish: "¿Alcohol?",
              optionsEN: ["Socially", "Rarely", "Never", "Prefer not to say"],
              optionsES: ["Socialmente", "Rara vez", "Nunca", "Prefiero no decirlo"],
              weight: 0.7),
        .init(id: "q_smoking", category: .lifestyle,
              english: "Smoking?",
              spanish: "¿Fumas?",
              optionsEN: ["Yes", "Occasionally", "No", "Prefer not to say"],
              optionsES: ["Sí", "Ocasionalmente", "No", "Prefiero no decirlo"],
              weight: 0.9),
        .init(id: "q_faith", category: .values,
              english: "Faith or spirituality in your life?",
              spanish: "¿Fe o espiritualidad en tu vida?",
              optionsEN: ["Very important", "Somewhat important", "Not important", "Prefer not to say"],
              optionsES: ["Muy importante", "Algo importante", "Poco importante", "Prefiero no decirlo"],
              weight: 0.9),
        .init(id: "q_ambition", category: .values,
              english: "Work and ambition mean…",
              spanish: "El trabajo y la ambición significan…",
              optionsEN: ["Career comes first", "Balance above all", "Life outside work comes first"],
              optionsES: ["La carrera es lo primero", "Equilibrio ante todo", "La vida fuera del trabajo primero"],
              weight: 0.9),
        .init(id: "q_home", category: .lifestyle,
              english: "Where would you like to live in five years?",
              spanish: "¿Dónde te gustaría vivir en cinco años?",
              optionsEN: ["Same city", "Another city", "Another country", "No idea yet"],
              optionsES: ["La misma ciudad", "Otra ciudad", "Otro país", "Aún no lo sé"],
              weight: 0.8),
        .init(id: "q_love_language", category: .communication,
              english: "You feel most appreciated through…",
              spanish: "Te sientes más valorado/a con…",
              optionsEN: ["Quality time", "Words", "Small gestures", "Physical closeness"],
              optionsES: ["Tiempo de calidad", "Palabras", "Pequeños gestos", "Cercanía física"],
              weight: 0.8)
    ]

    static func question(id: String) -> CompatibilityQuestion? {
        all.first { $0.id == id }
    }
}

/// Private answer set. Keys are question ids, values are option indexes.
struct QuestionnaireAnswers: Codable, Equatable, Sendable {
    var answers: [String: Int] = [:]

    var completionRatio: Double {
        guard !QuestionBank.all.isEmpty else { return 0 }
        return Double(answers.count) / Double(QuestionBank.all.count)
    }

    var isMeaningful: Bool { answers.count >= 4 }

    subscript(id: String) -> Int? {
        get { answers[id] }
        set { answers[id] = newValue }
    }
}

