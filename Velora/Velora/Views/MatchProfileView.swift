//
//  MatchProfileView.swift
//  VELORA
//
//  Full match profile: photo gallery + details. Opened from the Matches
//  status strip (WhatsApp-style squares) or conversation rows.
//

import SwiftUI

struct MatchProfileView: View {
    let match: Match
    var onMessage: (() -> Void)?

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var photoIndex: Int = 0
    @State private var showReport: Bool = false
    @State private var showFullPhoto: Bool = false

    private var profile: Profile { match.profile }
    private var photoCount: Int {
        max(profile.remotePhotoURLs.count, profile.photoNames.count, 1)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        photoGallery
                        identity
                        if !profile.bio.isEmpty { aboutCard }
                        if !profile.interests.isEmpty { interestsCard }
                        detailsCard
                        if let compatibility = match.compatibility {
                            compatibilityNote(compatibility)
                        }
                        safetyRow
                    }
                    .padding(20)
                    .padding(.bottom, 110)
                }
                .scrollIndicators(.hidden)
            }
            .safeAreaInset(edge: .bottom) { actionBar }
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
        .fullScreenCover(isPresented: $showFullPhoto) {
            MatchPhotoViewer(profile: profile, startIndex: photoIndex)
        }
    }

    // MARK: Photos

    private var photoGallery: some View {
        VStack(spacing: 10) {
            TabView(selection: $photoIndex) {
                ForEach(0..<photoCount, id: \.self) { index in
                    Button {
                        showFullPhoto = true
                    } label: {
                        ProfilePhotoView(profile: profile, photoIndex: index, cornerRadius: 24)
                            .frame(maxWidth: .infinity)
                            .frame(height: 420)
                    }
                    .buttonStyle(.plain)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photoCount > 1 ? .automatic : .never))
            .frame(height: 420)
            .clipShape(.rect(cornerRadius: 24, style: .continuous))

            if photoCount > 1 {
                Text(T("Photo \(photoIndex + 1) of \(photoCount)", "Foto \(photoIndex + 1) de \(photoCount)"))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)
                    .frame(maxWidth: .infinity)
            }
        }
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
            if !profile.cityLabel.isEmpty || profile.approximateDistanceKm > 0 {
                HStack(spacing: 14) {
                    if !profile.cityLabel.isEmpty {
                        Label(profile.cityLabel, systemImage: "mappin.and.ellipse")
                    }
                    Label(profile.distanceLabel, systemImage: "location")
                }
                .font(Velora.label(13, .regular))
                .foregroundStyle(Velora.textSecondary)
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
                        Chip(text: interest.localizedName, icon: interest.symbolName, highlighted: false)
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
                if !profile.languages.isEmpty {
                    DetailRow(
                        label: T("Languages", "Idiomas"),
                        value: profile.languages.sorted().joined(separator: ", ")
                    )
                }
                DetailRow(label: T("Identity", "Identidad"), value: profile.gender.localizedName)
            }
        }
    }

    private func compatibilityNote(_ result: CompatibilityResult) -> some View {
        VeloraCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionEyebrow(text: T("Compatibility", "Compatibilidad"))
                HStack(spacing: 14) {
                    CompatibilityRing(score: result.overall, size: 56)
                    Text(result.explanation)
                        .font(Velora.label(14, .regular))
                        .foregroundStyle(Velora.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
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
            Button { showReport = true } label: {
                Label(T("Report", "Reportar"), systemImage: "flag")
            }
        }
        .font(Velora.label(14, .medium))
        .foregroundStyle(Velora.textMuted)
        .frame(maxWidth: .infinity)
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            if !match.isEnded, let onMessage {
                Button(T("Send a message", "Enviar un mensaje"), action: onMessage)
                    .buttonStyle(GoldButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }
}

/// Full-screen photo pager for a match profile.
struct MatchPhotoViewer: View {
    let profile: Profile
    var startIndex: Int = 0

    @Environment(\.dismiss) private var dismiss
    @State private var index: Int = 0

    private var count: Int {
        max(profile.remotePhotoURLs.count, profile.photoNames.count, 1)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(0..<count, id: \.self) { i in
                    ProfilePhotoView(profile: profile, photoIndex: i, cornerRadius: 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: count > 1 ? .always : .never))

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(12)
                            .background(Circle().fill(Color.white.opacity(0.18)))
                    }
                }
                .padding(20)
                Spacer()
                if count > 1 {
                    Text("\(index + 1) / \(count)")
                        .font(Velora.label(13, .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.bottom, 28)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { index = min(startIndex, max(0, count - 1)) }
    }
}
