//
//  ProfileDetailView.swift
//  VELORA
//
//  Full profile with an explainable compatibility breakdown.
//

import SwiftUI

struct ProfileDetailView: View {
    let scored: AppState.ScoredCandidate

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var showReport: Bool = false

    private var profile: Profile { scored.profile }
    private var result: CompatibilityResult { scored.result }

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        photo
                        identity
                        compatibilityCard
                        if let sign = profile.publicSign,
                           state.preferences.zodiac.mode != .off,
                           let affinity = result.zodiac {
                            zodiacCard(sign: sign, affinity: affinity)
                        }
                        aboutCard
                        interestsCard
                        detailsCard
                        safetyRow
                    }
                    .padding(20)
                    .padding(.bottom, 100)
                }
                .scrollIndicators(.hidden)
            }
            .safeAreaInset(edge: .bottom) { decisionBar }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Close", "Cerrar")) { dismiss() }
                        .foregroundStyle(Velora.textSecondary)
                }
            }
            .toolbarBackground(Velora.ink, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showReport) {
            ReportSheet(profile: profile) { reason, note in
                state.report(profileID: profile.id, reason: reason, note: note)
                dismiss()
            }
        }
    }

    private var photo: some View {
        ProfilePhotoView(profile: profile, cornerRadius: 26)
            .frame(height: 430)
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(profile.displayName)
                    .font(Velora.display(32, .medium))
                    .foregroundStyle(Velora.textPrimary)
                if !profile.privacy.hideAge {
                    Text("\(profile.age)")
                        .font(Velora.display(26, .light))
                        .foregroundStyle(Velora.textSecondary)
                }
            }
            HStack(spacing: 8) {
                VerifiedBadge(state: profile.verification)
                if let sign = profile.publicSign { ZodiacBadge(sign: sign) }
            }
            HStack(spacing: 14) {
                Label(profile.cityLabel, systemImage: "mappin.and.ellipse")
                Label(profile.distanceLabel, systemImage: "location")
            }
            .font(Velora.label(13, .regular))
            .foregroundStyle(Velora.textSecondary)
        }
    }

    private var compatibilityCard: some View {
        VeloraCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    CompatibilityRing(score: result.overall, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        SectionEyebrow(text: T("Compatibility", "Compatibilidad"))
                        Text(result.explanation)
                            .font(Velora.label(14, .regular))
                            .foregroundStyle(Velora.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                VStack(spacing: 10) {
                    ScoreBar(label: T("Shared interests", "Intereses comunes"), value: result.interests)
                    ScoreBar(label: T("Values & communication", "Valores y comunicación"), value: result.values)
                    ScoreBar(label: T("Relationship goals", "Objetivos de relación"), value: result.goals)
                    ScoreBar(label: T("Lifestyle", "Estilo de vida"), value: result.lifestyle)
                    if let zodiac = result.zodiac {
                        ScoreBar(label: T("Zodiac (light weight)", "Zodiaco (peso reducido)"),
                                 value: zodiac, tint: Velora.emberSheen)
                    }
                }

                Text(T("Private questionnaire answers are never shown — only the resulting score.",
                       "Las respuestas privadas del cuestionario nunca se muestran, solo el resultado."))
                    .font(Velora.label(11, .regular))
                    .foregroundStyle(Velora.textMuted)
            }
        }
    }

    private func zodiacCard(sign: ZodiacSign, affinity: Int) -> some View {
        let detail = ZodiacCompatibility.affinity(state.profile.sign, sign)
        return VeloraCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionEyebrow(text: T("Zodiac affinity", "Afinidad zodiacal"))
                    Spacer()
                    Text("\(affinity)%")
                        .font(Velora.display(20))
                        .foregroundStyle(Velora.goldSoft)
                }
                HStack(spacing: 10) {
                    Text(state.profile.sign.glyph).font(.system(size: 26))
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 11))
                        .foregroundStyle(Velora.textMuted)
                    Text(sign.glyph).font(.system(size: 26))
                    Text(detail.headline)
                        .font(Velora.display(17))
                        .foregroundStyle(Velora.textPrimary)
                }
                .foregroundStyle(Velora.goldSoft)

                Label(detail.strength, systemImage: "sparkle")
                    .font(Velora.label(13, .regular))
                    .foregroundStyle(Velora.textSecondary)
                Label(detail.challenge, systemImage: "exclamationmark.circle")
                    .font(Velora.label(13, .regular))
                    .foregroundStyle(Velora.textSecondary)

                Text(ZodiacCompatibility.disclaimer)
                    .font(Velora.label(11, .regular))
                    .foregroundStyle(Velora.textMuted)
            }
        }
    }

    private var aboutCard: some View {
        VeloraCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionEyebrow(text: T("About", "Sobre"))
                Text(profile.bio)
                    .font(Velora.label(15, .regular))
                    .foregroundStyle(Velora.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var interestsCard: some View {
        VeloraCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionEyebrow(text: T("Interests", "Intereses"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                    ForEach(Array(profile.interests).sorted { $0.rawValue < $1.rawValue }) { interest in
                        Chip(text: interest.localizedName,
                             icon: interest.symbolName,
                             highlighted: result.sharedInterests.contains(interest))
                    }
                }
            }
        }
    }

    private var detailsCard: some View {
        VeloraCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionEyebrow(text: T("Details", "Detalles"))
                DetailRow(label: T("Looking for", "Busca"), value: RelationshipGoal.summary(of: profile.goals))
                if profile.showOccupation, !profile.occupation.isEmpty {
                    DetailRow(label: T("Occupation", "Ocupación"), value: profile.occupation)
                }
                DetailRow(label: T("Languages", "Idiomas"),
                          value: profile.languages.sorted().joined(separator: ", "))
                DetailRow(label: T("Identity", "Identidad"), value: profile.gender.localizedName)
            }
        }
    }

    private var safetyRow: some View {
        HStack(spacing: 12) {
            Button {
                state.block(profileID: profile.id)
                dismiss()
            } label: {
                Label(T("Block", "Bloquear"), systemImage: "hand.raised")
            }
            Button {
                showReport = true
            } label: {
                Label(T("Report", "Reportar"), systemImage: "flag")
            }
        }
        .font(Velora.label(14, .medium))
        .foregroundStyle(Velora.textMuted)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private var decisionBar: some View {
        HStack(spacing: 14) {
            Button {
                state.pass(scored)
                dismiss()
            } label: {
                Label(T("Pass", "Pasar"), systemImage: "xmark")
            }
            .buttonStyle(GoldButtonStyle(filled: false))

            Button {
                Haptics.tap(.success)
                state.like(scored)
                dismiss()
            } label: {
                Label(T("Interested", "Me interesa"), systemImage: "heart.fill")
            }
            .buttonStyle(GoldButtonStyle())
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial)
    }
}

struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .font(Velora.label(13, .regular))
                .foregroundStyle(Velora.textMuted)
            Spacer(minLength: 12)
            Text(value)
                .font(Velora.label(14, .medium))
                .foregroundStyle(Velora.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct ScoreBar: View {
    let label: String
    let value: Int
    var tint: LinearGradient = Velora.goldSheen
    @State private var animated: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textSecondary)
                Spacer()
                Text("\(value)")
                    .font(Velora.label(12, .semibold))
                    .foregroundStyle(Velora.textPrimary)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(tint)
                        .frame(width: animated ? geometry.size.width * CGFloat(value) / 100 : 0)
                }
            }
            .frame(height: 5)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.15)) { animated = true }
        }
    }
}
