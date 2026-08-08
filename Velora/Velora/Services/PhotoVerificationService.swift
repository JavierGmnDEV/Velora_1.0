//
//  PhotoVerificationService.swift
//  VELORA
//
//  Anti-catfishing check: detect a single face in the profile photo and in a
//  live selfie, then compare Vision feature prints. Entertainment / client-side
//  gate — a production backend should re-verify with a dedicated model.
//

import UIKit
import Vision

struct PhotoVerificationResult: Sendable {
    enum Outcome: Sendable {
        case verified(similarity: Double)
        case noFaceInProfile
        case noFaceInSelfie
        case multipleFacesInProfile
        case multipleFacesInSelfie
        case mismatch(similarity: Double)
        case processingFailed
    }

    let outcome: Outcome

    var isVerified: Bool {
        if case .verified = outcome { return true }
        return false
    }

    var message: String {
        switch outcome {
        case .verified:
            return T("Match confirmed — your selfie matches your profile photo.",
                     "Coincidencia confirmada: tu selfie coincide con tu foto de perfil.")
        case .noFaceInProfile:
            return T("We couldn't find a clear face in your profile photo. Use a well-lit photo of you.",
                     "No encontramos un rostro claro en tu foto de perfil. Usa una foto tuya bien iluminada.")
        case .noFaceInSelfie:
            return T("No face detected in the selfie. Face the camera and try again.",
                     "No se detectó un rostro en el selfie. Mira a la cámara e inténtalo de nuevo.")
        case .multipleFacesInProfile:
            return T("Your main photo should show only you — one face.",
                     "Tu foto principal debe mostrarte solo a ti: un solo rostro.")
        case .multipleFacesInSelfie:
            return T("Only you should appear in the verification selfie.",
                     "Solo tú debes aparecer en el selfie de verificación.")
        case .mismatch:
            return T("The selfie doesn't look like your profile photo. Choose a clearer photo of yourself or retake the selfie.",
                     "El selfie no parece tu foto de perfil. Elige una foto más clara de ti o vuelve a tomarte el selfie.")
        case .processingFailed:
            return T("Verification couldn't run. Try again with better lighting.",
                     "No se pudo completar la verificación. Inténtalo con mejor luz.")
        }
    }
}

enum PhotoVerificationService {
    /// Lower feature-print distance ⇒ more similar. Tuned for face selfies.
    private static let maxMatchDistance: Float = 0.75

    static func verify(profileImage: UIImage, selfieImage: UIImage) async -> PhotoVerificationResult {
        await Task.detached(priority: .userInitiated) {
            guard let profileCG = profileImage.normalizedOrientation().cgImage,
                  let selfieCG = selfieImage.normalizedOrientation().cgImage else {
                return PhotoVerificationResult(outcome: .processingFailed)
            }

            do {
                let profileFaces = try faceCount(in: profileCG)
                if profileFaces == 0 { return PhotoVerificationResult(outcome: .noFaceInProfile) }
                if profileFaces > 1 { return PhotoVerificationResult(outcome: .multipleFacesInProfile) }

                let selfieFaces = try faceCount(in: selfieCG)
                if selfieFaces == 0 { return PhotoVerificationResult(outcome: .noFaceInSelfie) }
                if selfieFaces > 1 { return PhotoVerificationResult(outcome: .multipleFacesInSelfie) }

                let profilePrint = try featurePrint(for: profileCG)
                let selfiePrint = try featurePrint(for: selfieCG)

                var distance: Float = 1
                try selfiePrint.computeDistance(&distance, to: profilePrint)

                // Convert distance → 0…1 similarity for UI.
                let similarity = Double(max(0, min(1, 1 - distance)))
                if distance <= maxMatchDistance {
                    return PhotoVerificationResult(outcome: .verified(similarity: similarity))
                }
                return PhotoVerificationResult(outcome: .mismatch(similarity: similarity))
            } catch {
                return PhotoVerificationResult(outcome: .processingFailed)
            }
        }.value
    }

    private static func faceCount(in cgImage: CGImage) throws -> Int {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        try handler.perform([request])
        return request.results?.count ?? 0
    }

    private static func featurePrint(for cgImage: CGImage) throws -> VNFeaturePrintObservation {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        try handler.perform([request])
        guard let observation = request.results?.first as? VNFeaturePrintObservation else {
            throw VerificationError.missingPrint
        }
        return observation
    }

    private enum VerificationError: Error { case missingPrint }
}
