//
//  PhotoVerificationViews.swift
//  VELORA
//
//  PhotosPicker slots + live selfie verification sheet (anti-catfishing).
//

import PhotosUI
import SwiftUI
import UIKit

// MARK: - Editable photo slot

struct ProfilePhotoSlot: View {
    let index: Int
    @Binding var photoNames: [String]
    var onChanged: () -> Void = {}

    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoading = false

    private var hasPhoto: Bool { photoNames.indices.contains(index) }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                ZStack {
                    if hasPhoto, let image = ProfilePhotoStore.load(photoNames[index]) {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.04))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(Velora.hairline.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            }
                            .overlay {
                                VStack(spacing: 6) {
                                    if isLoading {
                                        ProgressView().tint(Velora.gold)
                                    } else {
                                        Image(systemName: index == 0 ? "person.crop.rectangle" : "plus")
                                            .font(.system(size: 18, weight: .light))
                                        if index == 0 {
                                            Text(T("Main", "Principal"))
                                                .font(Velora.label(11, .medium))
                                        }
                                    }
                                }
                                .foregroundStyle(Velora.textMuted)
                            }
                    }
                }
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(index > photoNames.count)
            .opacity(index > photoNames.count ? 0.4 : 1)

            if hasPhoto {
                Button {
                    removePhoto()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.black.opacity(0.55))
                        .font(.system(size: 22))
                }
                .padding(6)
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await importPhoto(item) }
        }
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
    }

    private func removePhoto() {
        guard photoNames.indices.contains(index) else { return }
        ProfilePhotoStore.delete(photoNames[index])
        photoNames.remove(at: index)
        onChanged()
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
