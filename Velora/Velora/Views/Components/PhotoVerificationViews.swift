//
//  PhotoVerificationViews.swift
//  VELORA
//
//  Photo grid for onboarding / edit profile + live selfie verification sheet.
//

import PhotosUI
import SwiftUI
import UIKit

// MARK: - Photo grid (main + secondaries)

/// Dating-app layout: large cover + five ordered slots that unlock in sequence.
struct ProfilePhotoGrid: View {
    @Binding var photoNames: [String]
    var maxPhotos: Int = 6
    var onChanged: () -> Void = {}

    private let corner: CGFloat = 16
    private let gap: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GeometryReader { geo in
                let sideW = min(108, max(88, geo.size.width * 0.28))
                let cellH = (geo.size.height - gap * 2) / 3

                HStack(alignment: .top, spacing: gap) {
                    ProfilePhotoSlot(
                        index: 0,
                        photoNames: $photoNames,
                        role: .main,
                        cornerRadius: corner,
                        onChanged: onChanged
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(spacing: gap) {
                        ForEach(1..<4, id: \.self) { index in
                            ProfilePhotoSlot(
                                index: index,
                                photoNames: $photoNames,
                                role: .secondary(number: index + 1),
                                cornerRadius: corner,
                                onChanged: onChanged
                            )
                            .frame(height: cellH)
                        }
                    }
                    .frame(width: sideW)
                }
            }
            .frame(height: 300)
            .frame(maxWidth: .infinity)

            HStack(spacing: gap) {
                ForEach(4..<maxPhotos, id: \.self) { index in
                    ProfilePhotoSlot(
                        index: index,
                        photoNames: $photoNames,
                        role: .secondary(number: index + 1),
                        cornerRadius: corner,
                        onChanged: onChanged
                    )
                }
            }
            .frame(height: 104)

            HStack(spacing: 6) {
                Text("\(photoNames.count)/\(maxPhotos)")
                    .font(Velora.label(12, .semibold))
                    .foregroundStyle(Velora.gold.opacity(0.9))
                Text("·")
                    .foregroundStyle(Velora.textMuted.opacity(0.5))
                Text(T("First photo is your cover. Add them in order.",
                       "La primera es tu portada. Añádelas en orden."))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Editable photo slot

enum ProfilePhotoSlotRole: Equatable {
    case main
    case secondary(number: Int)
}

struct ProfilePhotoSlot: View {
    let index: Int
    @Binding var photoNames: [String]
    var role: ProfilePhotoSlotRole = .secondary(number: 1)
    var cornerRadius: CGFloat = 16
    var onChanged: () -> Void = {}

    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoading = false

    private var hasPhoto: Bool { photoNames.indices.contains(index) }
    private var isUnlocked: Bool { index <= photoNames.count }
    private var slotNumber: Int {
        if case .secondary(let number) = role { return number }
        return 1
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            slotBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: hasPhoto ? 1.25 : 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .opacity(isUnlocked ? 1 : 0.38)

            if hasPhoto {
                Menu {
                    if index > 0 {
                        Button {
                            makeCover()
                        } label: {
                            Label(T("Make cover", "Usar como portada"), systemImage: "star.fill")
                        }
                    }
                    Button(role: .destructive) {
                        removePhoto()
                    } label: {
                        Label(T("Remove", "Quitar"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
                }
                .padding(7)
                .accessibilityLabel(T("Photo options", "Opciones de foto"))
            }

            if isLoading {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(0.4))
                    .overlay { ProgressView().tint(Velora.gold) }
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await importPhoto(item) }
        }
    }

    @ViewBuilder
    private var slotBody: some View {
        if isUnlocked {
            PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                photoSurface
            }
            .buttonStyle(.plain)
        } else {
            photoSurface
        }
    }

    private var photoSurface: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Velora.surfaceRaised.opacity(0.85))

            if hasPhoto, let image = ProfilePhotoStore.load(photoNames[index]) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .clipped()
            } else {
                emptyContent
            }
        }
        .overlay(alignment: .bottomLeading) {
            if case .main = role, hasPhoto {
                Text(T("Cover", "Portada"))
                    .font(Velora.label(10, .semibold))
                    .foregroundStyle(Velora.inkDeep)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Velora.goldSheen))
                    .padding(9)
            }
        }
    }

    private var borderColor: Color {
        if hasPhoto { return Velora.gold.opacity(0.32) }
        if isUnlocked { return Velora.hairline.opacity(0.7) }
        return Velora.hairline.opacity(0.35)
    }

    @ViewBuilder
    private var emptyContent: some View {
        VStack(spacing: role == .main ? 10 : 6) {
            if isUnlocked {
                Image(systemName: role == .main ? "camera.fill" : "plus")
                    .font(.system(size: role == .main ? 22 : 15, weight: .medium))
                if case .main = role {
                    Text(T("Add cover", "Añadir portada"))
                        .font(Velora.label(12, .medium))
                        .multilineTextAlignment(.center)
                } else {
                    Text("\(slotNumber)")
                        .font(Velora.label(11, .semibold))
                }
            } else {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .medium))
                Text("\(slotNumber)")
                    .font(Velora.label(10, .medium))
            }
        }
        .foregroundStyle(Velora.textMuted)
        .padding(6)
    }

    @MainActor
    private func importPhoto(_ item: PhotosPickerItem) async {
        isLoading = true
        defer {
            isLoading = false
            pickerItem = nil
        }
        guard index <= photoNames.count else { return }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let id = ProfilePhotoStore.save(image) else { return }

        var names = photoNames
        if names.indices.contains(index) {
            ProfilePhotoStore.delete(names[index])
            names[index] = id
        } else {
            names.append(id)
        }
        photoNames = Array(names.prefix(6))
        onChanged()
        Haptics.tap(.light)
    }

    private func removePhoto() {
        guard photoNames.indices.contains(index) else { return }
        ProfilePhotoStore.delete(photoNames[index])
        photoNames.remove(at: index)
        onChanged()
        Haptics.tap(.light)
    }

    private func makeCover() {
        guard photoNames.indices.contains(index), index > 0 else { return }
        var names = photoNames
        let moved = names.remove(at: index)
        names.insert(moved, at: 0)
        photoNames = names
        onChanged()
        Haptics.tap(.success)
    }
}

// MARK: - Verification sheet

struct PhotoVerificationSheet: View {
    let profileImage: UIImage
    var onVerified: () -> Void
    var onCancel: () -> Void

    @State private var selfie: UIImage?
    @State private var showCamera = false
    @State private var showLibraryFallback = false
    @State private var libraryItem: PhotosPickerItem?
    @State private var isChecking = false
    @State private var resultMessage: String?
    @State private var resultTone: MessageBanner.Tone = .info
    @State private var poseIndex = 0

    private let poses = [
        T("Look straight at the camera", "Mira de frente a la cámara"),
        T("Hold still with a natural expression", "Quédate quieto con expresión natural"),
        T("Make sure your whole face is visible", "Asegúrate de que se vea toda la cara")
    ]

    private var cameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()
                ScrollView {
                    VStack(spacing: 20) {
                        Text(T("Prove it's you", "Demuestra que eres tú"))
                            .font(Velora.display(28))
                            .foregroundStyle(Velora.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(T("We'll compare a live selfie to your main profile photo so others know you're not catfishing.",
                               "Compararemos un selfie en vivo con tu foto principal para que nadie pueda hacerse pasar por ti."))
                            .font(Velora.label(14, .regular))
                            .foregroundStyle(Velora.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 14) {
                            photoPreview(profileImage, label: T("Profile", "Perfil"))
                            Image(systemName: "arrow.left.arrow.right")
                                .foregroundStyle(Velora.gold)
                            if let selfie {
                                photoPreview(selfie, label: T("Selfie", "Selfie"))
                            } else {
                                placeholderSelfie
                            }
                        }

                        VeloraCard {
                            VStack(alignment: .leading, spacing: 8) {
                                SectionEyebrow(text: T("Pose check", "Comprobación de pose"))
                                Text(poses[poseIndex % poses.count])
                                    .font(Velora.label(15, .medium))
                                    .foregroundStyle(Velora.textPrimary)
                            }
                        }

                        if let resultMessage {
                            MessageBanner(text: resultMessage, tone: resultTone)
                        }

                        if isChecking {
                            ProgressView(T("Comparing faces…", "Comparando rostros…"))
                                .tint(Velora.gold)
                                .foregroundStyle(Velora.textSecondary)
                        }

                        VStack(spacing: 12) {
                            if cameraAvailable {
                                Button(T("Take verification selfie", "Tomar selfie de verificación")) {
                                    poseIndex = Int.random(in: 0..<poses.count)
                                    showCamera = true
                                }
                                .buttonStyle(GoldButtonStyle())
                            } else {
                                MessageBanner(
                                    text: T("Camera unavailable on this simulator — pick a recent selfie of yourself from Photos to test the check.",
                                            "Cámara no disponible en este simulador: elige un selfie reciente tuyo en Fotos para probar la verificación."),
                                    tone: .info
                                )
                                PhotosPicker(
                                    selection: $libraryItem,
                                    matching: .images
                                ) {
                                    Text(T("Choose selfie from Photos", "Elegir selfie de Fotos"))
                                        .frame(maxWidth: .infinity, minHeight: 54)
                                }
                                .buttonStyle(GoldButtonStyle())
                            }

                            if selfie != nil && !isChecking {
                                Button(T("Run verification", "Verificar ahora")) {
                                    Task { await runVerification() }
                                }
                                .buttonStyle(GoldButtonStyle(filled: false))
                            }

                            Button(T("Cancel", "Cancelar"), action: onCancel)
                                .buttonStyle(QuietButtonStyle())
                        }
                    }
                    .padding(24)
                    .padding(.bottom, 30)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(T("Close", "Cerrar"), action: onCancel)
                        .foregroundStyle(Velora.textSecondary)
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraImagePicker(image: $selfie)
                    .ignoresSafeArea()
            }
            .onChange(of: libraryItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        selfie = image
                        await runVerification()
                    }
                    libraryItem = nil
                }
            }
            .onChange(of: selfie) { _, newValue in
                if newValue != nil, cameraAvailable {
                    Task { await runVerification() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func photoPreview(_ image: UIImage, label: String) -> some View {
        VStack(spacing: 8) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 120, height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Velora.hairline.opacity(0.5), lineWidth: 1)
                }
            Text(label)
                .font(Velora.label(12, .medium))
                .foregroundStyle(Velora.textMuted)
        }
    }

    private var placeholderSelfie: some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .frame(width: 120, height: 150)
                .overlay {
                    Image(systemName: "camera.fill")
                        .foregroundStyle(Velora.textMuted)
                }
            Text(T("Selfie", "Selfie"))
                .font(Velora.label(12, .medium))
                .foregroundStyle(Velora.textMuted)
        }
    }

    @MainActor
    private func runVerification() async {
        guard let selfie else { return }
        isChecking = true
        resultMessage = nil
        let result = await PhotoVerificationService.verify(profileImage: profileImage, selfieImage: selfie)
        isChecking = false
        resultMessage = result.message
        resultTone = result.isVerified ? .success : .error
        if result.isVerified {
            try? await Task.sleep(for: .milliseconds(700))
            onVerified()
        }
    }
}

// MARK: - UIKit camera

struct CameraImagePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .front
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraImagePicker
        init(_ parent: CameraImagePicker) { self.parent = parent }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            parent.image = info[.originalImage] as? UIImage
            parent.dismiss()
        }
    }
}
