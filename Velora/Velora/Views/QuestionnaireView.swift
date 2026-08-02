//
//  QuestionnaireView.swift
//  VELORA
//
//  Optional compatibility questionnaire. Answers stay private.
//

import SwiftUI

struct QuestionnaireView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var answers = QuestionnaireAnswers()

    private var grouped: [(QuestionCategory, [CompatibilityQuestion])] {
        QuestionCategory.allCases.compactMap { category in
            let questions = QuestionBank.all.filter { $0.category == category }
            return questions.isEmpty ? nil : (category, questions)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        header

                        ForEach(grouped, id: \.0) { category, questions in
                            VStack(alignment: .leading, spacing: 16) {
                                SectionEyebrow(text: category.localizedName)
                                ForEach(questions) { question in
                                    questionBlock(question)
                                }
                            }
                        }

                        Text(T("Your answers are private. Other people only see the resulting compatibility score and a short, generic explanation.",
                               "Tus respuestas son privadas. Las demás personas solo ven la puntuación resultante y una explicación breve y genérica."))
                            .font(Velora.label(12, .regular))
                            .foregroundStyle(Velora.textMuted)
                            .padding(.bottom, 30)
                    }
                    .padding(20)
                }
            }
            .navigationTitle(T("Compatibility", "Compatibilidad"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Cancel", "Cancelar")) { dismiss() }
                        .foregroundStyle(Velora.textSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("Save", "Guardar")) {
                        state.profile.questionnaire = answers
                        state.rebuildDeck()
                        dismiss()
                    }
                    .foregroundStyle(Velora.gold)
                    .fontWeight(.semibold)
                }
            }
            .toolbarBackground(Velora.ink, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .onAppear { answers = state.profile.questionnaire }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T("A few optional questions", "Unas preguntas opcionales"))
                .font(Velora.display(28))
                .foregroundStyle(Velora.textPrimary)
            Text(T("Values, communication and lifestyle carry far more weight than astrology in your match score. Skip anything you'd rather not answer.",
                   "Los valores, la comunicación y el estilo de vida pesan mucho más que la astrología en tu compatibilidad. Salta lo que prefieras no responder."))
                .font(Velora.label(14, .regular))
                .foregroundStyle(Velora.textSecondary)

            HStack(spacing: 10) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(Velora.goldSheen)
                            .frame(width: geometry.size.width * answers.completionRatio)
                    }
                }
                .frame(height: 4)
                Text("\(Int(answers.completionRatio * 100))%")
                    .font(Velora.label(12, .semibold))
                    .foregroundStyle(Velora.gold)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: answers.completionRatio)
        }
    }

    private func questionBlock(_ question: CompatibilityQuestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(question.prompt)
                .font(Velora.label(15, .medium))
                .foregroundStyle(Velora.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    SelectablePill(title: option, isSelected: answers[question.id] == index) {
                        if answers[question.id] == index {
                            answers.answers.removeValue(forKey: question.id)
                        } else {
                            answers[question.id] = index
                        }
                    }
                }
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.03))
        }
    }
}

