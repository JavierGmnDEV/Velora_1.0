//
//  ReportSheet.swift
//  VELORA
//
//  Report + block flow. Reporting always blocks, and both actions end any
//  existing match immediately.
//

import SwiftUI

struct ReportSheet: View {
    let profile: Profile
    var onSubmit: (ReportReason, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason = .fakeProfile
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(T("Why are you reporting \(profile.displayName)?",
                               "¿Por qué reportas a \(profile.displayName)?"))
                            .font(Velora.display(24))
                            .foregroundStyle(Velora.textPrimary)

                        VStack(spacing: 8) {
                            ForEach(ReportReason.allCases) { option in
                                Button {
                                    reason = option
                                } label: {
                                    HStack {
                                        Text(option.localizedName)
                                            .font(Velora.label(15, .regular))
                                            .foregroundStyle(Velora.textPrimary)
                                        Spacer()
                                        Image(systemName: reason == option ? "largecircle.fill.circle" : "circle")
                                            .foregroundStyle(reason == option ? Velora.gold : Velora.textMuted)
                                    }
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 16)
                                    .background {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(Color.white.opacity(reason == option ? 0.08 : 0.03))
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            SectionEyebrow(text: T("Details (optional)", "Detalles (opcional)"))
                            TextEditor(text: $note)
                                .scrollContentBackground(.hidden)
                                .frame(height: 100)
                                .padding(10)
                                .font(Velora.label(15, .regular))
                                .foregroundStyle(Velora.textPrimary)
                                .background {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.white.opacity(0.05))
                                }
                        }

                        Text(T("Reporting also blocks this person and ends the match. Our safety team reviews every report.",
                               "Reportar también bloquea a esta persona y termina el match. Nuestro equipo revisa cada reporte."))
                            .font(Velora.label(13, .regular))
                            .foregroundStyle(Velora.textMuted)

                        Button(T("Submit report", "Enviar reporte")) {
                            onSubmit(reason, note)
                            dismiss()
                        }
                        .buttonStyle(GoldButtonStyle())
                    }
                    .padding(20)
                }
            }
            .navigationTitle(T("Report", "Reportar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Cancel", "Cancelar")) { dismiss() }
                        .foregroundStyle(Velora.textSecondary)
                }
            }
            .toolbarBackground(Velora.ink, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }
}

