//
//  SafetyService.swift
//  VELORA
//
//  Blocking, reporting, lightweight content moderation and a security audit log.
//  The client-side checks are a first line of defence only: the authoritative
//  moderation decisions belong to the backend.
//

import Foundation

nonisolated enum ReportReason: String, CaseIterable, Identifiable, Codable, Sendable {
    case fakeProfile, harassment, inappropriatePhotos, spamOrScam, underage, offPlatformSelling, other

    var id: String { rawValue }

    /// Backend CHECK reason_code values (DATA_MODEL / V006).
    var apiReasonCode: String {
        switch self {
        case .fakeProfile: return "fake_profile"
        case .harassment: return "harassment"
        case .inappropriatePhotos: return "inappropriate_content"
        case .spamOrScam, .offPlatformSelling: return "spam"
        case .underage: return "underage"
        case .other: return "other"
        }
    }

    var localizedName: String {
        switch self {
        case .fakeProfile: T("Fake profile", "Perfil falso")
        case .harassment: T("Harassment or abuse", "Acoso o abuso")
        case .inappropriatePhotos: T("Inappropriate photos", "Fotos inapropiadas")
        case .spamOrScam: T("Spam or scam", "Spam o estafa")
        case .underage: T("Appears to be under 18", "Parece menor de 18")
        case .offPlatformSelling: T("Selling or advertising", "Venta o publicidad")
        case .other: T("Something else", "Otro motivo")
        }
    }
}

nonisolated struct SafetyReport: Identifiable, Codable, Sendable {
    var id: UUID = UUID()
    var reportedProfileID: UUID
    var reason: ReportReason
    var note: String
    var createdAt: Date
}

/// Append-only audit trail of security-relevant actions.
@Observable
final class SafetyLog {
    static let shared = SafetyLog()

    nonisolated enum Event: String, Codable, Sendable {
        case signIn, signOut, accountDeleted, profilePaused
        case userBlocked, userReported, messageRejected, repeatedLoginFailure, matchExpired
        case photoVerified
    }

    struct Entry: Identifiable, Codable, Sendable {
        var id: UUID = UUID()
        var event: Event
        var detail: String
        var at: Date
    }

    private(set) var entries: [Entry] = []

    func record(_ event: Event, detail: String = "") {
        entries.append(Entry(event: event, detail: detail, at: ServerClock.shared.now))
        if entries.count > 500 { entries.removeFirst(entries.count - 500) }
        // Never log message bodies, emails or any personal content here.
        print("[VELORA.safety] \(event.rawValue) \(detail)")
    }
}

/// Result of screening an outgoing message.
nonisolated enum MessageScreening: Equatable, Sendable {
    case allowed
    case blocked(reason: String)
}

nonisolated enum ContentModerator {
    private static let abusiveTerms: [String] = [
        "idiot", "stupid", "whore", "bitch", "puta", "imbecil", "imbécil", "estupida", "estúpida", "maricon", "maricón"
    ]
    private static let solicitationPatterns: [String] = [
        "http://", "https://", "www.", "whatsapp", "telegram", "cashapp", "bitcoin", "onlyfans", "venmo", "paypal"
    ]

    /// Screens an outgoing message for abuse, spam and attempts to route the
    /// conversation off-platform before a reply has been received.
    static func screen(_ text: String, conversationOpen: Bool) -> MessageScreening {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .blocked(reason: T("Write something first.", "Escribe algo primero."))
        }
        guard trimmed.count <= 800 else {
            return .blocked(reason: T("Messages are limited to 800 characters.", "Los mensajes están limitados a 800 caracteres."))
        }
        let lower = trimmed.lowercased()

        if abusiveTerms.contains(where: { lower.contains($0) }) {
            SafetyLog.shared.record(.messageRejected, detail: "abusive_language")
            return .blocked(reason: T("This message looks abusive. VELORA doesn't deliver it.",
                                      "Este mensaje parece abusivo. VELORA no lo envía."))
        }
        if !conversationOpen, solicitationPatterns.contains(where: { lower.contains($0) }) {
            SafetyLog.shared.record(.messageRejected, detail: "off_platform_link")
            return .blocked(reason: T("Links and external contacts are only allowed after they reply.",
                                      "Los enlaces y contactos externos solo se permiten después de su respuesta."))
        }
        // Simple flood guard: the same character repeated as filler.
        if trimmed.count > 12, Set(lower.filter { !$0.isWhitespace }).count <= 2 {
            SafetyLog.shared.record(.messageRejected, detail: "spam_pattern")
            return .blocked(reason: T("This looks like spam.", "Esto parece spam."))
        }
        return .allowed
    }

    /// Very small heuristic used to surface a "review this profile" hint.
    static func looksSuspicious(_ profile: Profile) -> Bool {
        profile.bio.count < 12 && profile.photoNames.count <= 1 && !profile.verification.isVerified
    }
}

