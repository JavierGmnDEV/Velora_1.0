//
//  EditProfileView.swift
//  VELORA
//
//  Edit the signed-in user's profile.
//

import SwiftUI

struct EditProfileView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var draft = Profile()

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(text: T("Photos", "Fotos"))
                            Text(T("Cover first, then fill the next open slot. Use ⋯ to make another photo the cover.",
                                   "Primero la portada; luego el siguiente hueco libre. Con ⋯ puedes poner otra foto como portada."))
                                .font(Velora.label(12, .regular))
                                .foregroundStyle(Velora.textMuted)
                            ProfilePhotoGrid(photoNames: $draft.photoNames)
                        }

                        VeloraField(title: T("Display name", "Nombre visible"),
                                    text: $draft.displayName, symbol: "person")

                        VStack(alignment: .leading, spacing: 8) {
                            SectionEyebrow(text: T("About you", "Sobre ti"))
                            TextEditor(text: Binding(
                                get: { draft.bio },
                                set: { draft.bio = String($0.prefix(300)) }
                            ))
                            .scrollContentBackground(.hidden)
                            .frame(height: 120)
                            .padding(12)
                            .font(Velora.label(15, .regular))
                            .foregroundStyle(Velora.textPrimary)
                            .background {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white.opacity(0.05))
                            }
                        }

                        VeloraField(title: T("Occupation", "Ocupación"),
                                    text: $draft.occupation, symbol: "briefcase")

                        Toggle(isOn: $draft.showOccupation) {
                            Text(T("Show my occupation", "Mostrar mi ocupación"))
                                .font(Velora.label(14, .regular))
                                .foregroundStyle(Velora.textSecondary)
                        }
                        .tint(Velora.gold)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                SectionEyebrow(text: T("Height", "Altura"))
                                Spacer()
                                Text("\(draft.heightCm) cm")
                                    .font(Velora.display(16))
                                    .foregroundStyle(Velora.gold)
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(draft.heightCm) },
                                    set: { draft.heightCm = Int($0.rounded()) }
                                ),
                                in: 120...250,
                                step: 1
                            )
                            .tint(Velora.gold)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            SectionEyebrow(text: T("Religion", "Religión"))
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                                ForEach(ProfileReligion.allCases) { religion in
                                    SelectablePill(
                                        title: religion.localizedName,
                                        isSelected: draft.religion == religion
                                    ) {
                                        draft.religion = religion
                                    }
                                }
                            }
                        }

                        VeloraField(title: T("City", "Ciudad"),
                                    text: $draft.cityLabel, symbol: "mappin.and.ellipse")

                        PillGroup(title: T("I am", "Soy")) {
                            ForEach(Gender.allCases) { gender in
                                SelectablePill(title: gender.localizedName,
                                               isSelected: draft.gender == gender) {
                                    draft.gender = gender
                                }
                            }
                        }

                        PillGroup(title: T("Looking for", "Busco")) {
                            Text(T("Choose up to 3", "Elige hasta 3"))
                                .font(Velora.label(12, .regular))
                                .foregroundStyle(Velora.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(RelationshipGoal.allCases) { goal in
                                SelectablePill(title: goal.localizedName,
                                               isSelected: draft.goals.contains(goal)) {
                                    draft.goals.toggleLookingFor(goal)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            SectionEyebrow(text: T("Interests", "Intereses"))
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                                ForEach(Interest.allCases) { interest in
                                    Button {
                                        if draft.interests.contains(interest) {
                                            draft.interests.remove(interest)
                                        } else if draft.interests.count < 8 {
                                            draft.interests.insert(interest)
                                        }
                                    } label: {
                                        Chip(text: interest.localizedName,
                                             icon: interest.symbolName,
                                             highlighted: draft.interests.contains(interest))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(20)
                    .padding(.bottom, 40)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(T("Edit profile", "Editar perfil"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Cancel", "Cancelar")) { dismiss() }
                        .foregroundStyle(Velora.textSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if state.isSyncing {
                        ProgressView().tint(Velora.gold)
                    } else {
                        Button(T("Save", "Guardar")) {
                            Task {
                                state.preferences.goals = draft.goals
                                await state.syncProfileToBackend(draft)
                                if let err = state.syncError {
                                    // Keep sheet open so the user sees failure via sync if needed;
                                    // still dismiss after attempt — error lives on AppState.
                                    _ = err
                                }
                                state.rebuildDeck()
                                dismiss()
                            }
                        }
                        .foregroundStyle(Velora.gold)
                        .fontWeight(.semibold)
                    }
                }
            }
            .toolbarBackground(Velora.ink, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .onAppear { draft = state.profile }
    }
}

