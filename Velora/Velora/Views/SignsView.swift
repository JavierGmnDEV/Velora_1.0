//
//  SignsView.swift
//  VELORA
//
//  Zodiac hub: daily reading, most compatible people & signs, plus preferences.
//

import SwiftUI

struct SignsView: View {
    @Environment(AppState.self) private var state
    @State private var settings = ZodiacSettings()
    @State private var showOnProfile: Bool = true
    @State private var openProfile: AppState.ScoredCandidate?

    private var sign: ZodiacSign { state.profile.sign }
    private var reading: DailyHoroscope { DailyHoroscopeEngine.reading(for: sign) }

    private var topCompatiblePeople: [(AppState.ScoredCandidate, ZodiacAffinity)] {
        state.candidates
            .filter { !state.blockedProfileIDs.contains($0.profile.id) }
            .map { candidate -> (AppState.ScoredCandidate, ZodiacAffinity) in
                let affinity = ZodiacCompatibility.affinity(sign, candidate.profile.sign)
                let scored = AppState.ScoredCandidate(
                    candidate: candidate,
                    result: CompatibilityEngine.score(
                        viewer: state.profile,
                        viewerPreferences: state.preferences,
                        candidate: candidate.profile,
                        candidatePreferences: candidate.preferences
                    )
                )
                return (scored, affinity)
            }
            .sorted { $0.1.score > $1.1.score }
            .prefix(5)
            .map { ($0.0, $0.1) }
    }

    private var topSigns: [(ZodiacSign, ZodiacAffinity)] {
        DailyHoroscopeEngine.mostCompatibleSigns(with: sign)
    }

    var body: some View {
        ZStack {
            VeloraBackdrop(animated: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    heroCard
                    dailyReadingCard
                    compatiblePeopleSection
                    compatibleSignsSection

                    SectionEyebrow(text: T("Preferences", "Preferencias"))
                    ZodiacPreferenceControls(settings: $settings, showOnProfile: $showOnProfile)

                    Text(ZodiacCompatibility.disclaimer)
                        .font(Velora.label(12, .regular))
                        .foregroundStyle(Velora.textMuted)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .navigationBarHidden(true)
        .sheet(item: $openProfile) { scored in
            ProfileDetailView(scored: scored)
        }
        .onAppear {
            settings = state.preferences.zodiac
            showOnProfile = state.profile.zodiac.showSignOnProfile
        }
        .onDisappear {
            state.preferences.zodiac = settings
            state.profile.zodiac.showSignOnProfile = showOnProfile
            state.profile.zodiac.mode = settings.mode
        }
    }

    // MARK: - Header / hero

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(T("Signs", "Signos"))
                .font(Velora.display(34))
                .foregroundStyle(Velora.textPrimary)
            Text(reading.formattedDate)
                .font(Velora.label(13, .regular))
                .foregroundStyle(Velora.textMuted)
        }
    }

    private var heroCard: some View {
        VeloraCard {
            HStack(spacing: 16) {
                Text(sign.glyph)
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(Velora.goldSoft)
                    .frame(width: 72, height: 72)
                    .background {
                        Circle()
                            .fill(Velora.gold.opacity(0.12))
                            .overlay { Circle().strokeBorder(Velora.gold.opacity(0.35), lineWidth: 1) }
                    }

                VStack(alignment: .leading, spacing: 6) {
                    Text(sign.localizedName)
                        .font(Velora.display(26))
                        .foregroundStyle(Velora.textPrimary)
                    Text("\(sign.element.localizedName) · \(sign.dateRangeDescription)")
                        .font(Velora.label(13, .regular))
                        .foregroundStyle(Velora.textSecondary)
                    Chip(text: T("Your sign", "Tu signo"), icon: "sparkles", highlighted: true)
                        .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Daily reading

    private var dailyReadingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionEyebrow(text: T("Daily reading", "Lectura diaria"))
                Spacer()
                Chip(text: reading.luckyFocus, icon: "star.fill", highlighted: false)
            }

            VeloraCard {
                VStack(alignment: .leading, spacing: 16) {
                    Text(reading.title)
                        .font(Velora.display(22))
                        .foregroundStyle(Velora.goldSheen)

                    Text(reading.mood)
                        .font(Velora.label(15, .regular))
                        .foregroundStyle(Velora.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    readingBlock(
                        title: T("Love", "Amor"),
                        symbol: "heart.fill",
                        tint: Velora.ember,
                        text: reading.love
                    )
                    readingBlock(
                        title: T("Energy", "Energía"),
                        symbol: "bolt.fill",
                        tint: Velora.gold,
                        text: reading.energy
                    )
                    readingBlock(
                        title: T("Advice", "Consejo"),
                        symbol: "leaf.fill",
                        tint: Velora.jade,
                        text: reading.advice
                    )
                }
            }
        }
    }

    private func readingBlock(title: String, symbol: String, tint: Color, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title.uppercased())
                    .font(Velora.label(11, .semibold))
                    .tracking(1.2)
                    .foregroundStyle(tint.opacity(0.9))
            }
            Text(text)
                .font(Velora.label(14, .regular))
                .foregroundStyle(Velora.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Compatible people

    private var compatiblePeopleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow(text: T("Most compatible with you", "Con quién eres más compatible"))
            Text(T("Ranked by zodiac affinity among people near you.",
                   "Ordenados por afinidad zodiacal entre personas cerca de ti."))
                .font(Velora.label(12, .regular))
                .foregroundStyle(Velora.textMuted)

            if topCompatiblePeople.isEmpty {
                VeloraCard {
                    Text(T("No profiles with a visible sign yet. Keep exploring Discover.",
                           "Aún no hay perfiles con signo visible. Sigue explorando en Descubrir."))
                        .font(Velora.label(14, .regular))
                        .foregroundStyle(Velora.textSecondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(topCompatiblePeople.enumerated()), id: \.element.0.id) { index, pair in
                        let (scored, affinity) = pair
                        Button {
                            openProfile = scored
                        } label: {
                            CompatiblePersonRow(
                                rank: index + 1,
                                profile: scored.profile,
                                affinity: affinity
                            )
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }

    // MARK: - Compatible signs

    private var compatibleSignsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow(text: T("Best matching signs", "Signos con mejor match"))

            VStack(spacing: 10) {
                ForEach(Array(topSigns.enumerated()), id: \.element.0.id) { index, pair in
                    let (other, affinity) = pair
                    VeloraCard(padding: 14) {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(Velora.label(13, .bold))
                                .foregroundStyle(Velora.gold)
                                .frame(width: 22)

                            Text(other.glyph)
                                .font(.system(size: 28))
                                .foregroundStyle(Velora.goldSoft)
                                .frame(width: 40)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(other.localizedName)
                                    .font(Velora.label(15, .semibold))
                                    .foregroundStyle(Velora.textPrimary)
                                Text(affinity.headline)
                                    .font(Velora.label(12, .regular))
                                    .foregroundStyle(Velora.textSecondary)
                                Text(affinity.strength)
                                    .font(Velora.label(11, .regular))
                                    .foregroundStyle(Velora.textMuted)
                                    .lineLimit(2)
                            }

                            Spacer(minLength: 0)

                            CompatibilityRing(score: affinity.score, size: 46)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Row

private struct CompatiblePersonRow: View {
    let rank: Int
    let profile: Profile
    let affinity: ZodiacAffinity

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(Velora.label(13, .bold))
                .foregroundStyle(Velora.gold)
                .frame(width: 22)

            AvatarView(profile: profile, size: 52)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("\(profile.displayName), \(profile.age)")
                        .font(Velora.label(15, .semibold))
                        .foregroundStyle(Velora.textPrimary)
                    if let theirSign = profile.publicSign {
                        Text(theirSign.glyph)
                            .font(.system(size: 14))
                            .foregroundStyle(Velora.gold.opacity(0.85))
                    }
                }
                Text(affinity.headline)
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textSecondary)
                Text("\(profile.sign.localizedName) · \(profile.sign.element.localizedName)")
                    .font(Velora.label(11, .regular))
                    .foregroundStyle(Velora.textMuted)
            }

            Spacer(minLength: 0)

            CompatibilityRing(score: affinity.score, size: 48)
        }
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Velora.surfaceRaised.opacity(0.75))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Velora.hairline.opacity(0.45), lineWidth: 1)
                }
        }
    }
}
