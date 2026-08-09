//
//  Match.swift
//  VELORA
//
//  Match, message and match-lifecycle models.
//
//  All timestamps come from `ServerClock`, never from the raw device clock, so
//  changing the phone date cannot extend or shorten a match window.
//

import Foundation

struct Message: Identifiable, Codable, Equatable, Sendable {
    enum Sender: String, Codable, Sendable { case me, them, system }

    var id: UUID = UUID()
    var sender: Sender
    var text: String
    var sentAt: Date
    var readAt: Date?
}

/// Lifecycle of the "abandoned match" rule.
enum MatchLifecycle: String, Codable, Sendable {
    /// Normal state: nobody is overdue.
    case active
    /// Two days without a reply — the silent side must confirm interest.
    case awaitingConfirmation
    /// Confirmed "yes": seven extra days to reply.
    case graceExtended
    /// Final warning delivered before removal.
    case finalNotice
    /// Removed (declined, expired, or unmatched).
    case ended
}

enum MatchEndReason: String, Codable, Sendable {
    case declinedContinuation, expiredNoReply, expiredNoConfirmation, unmatched, blocked

    var localizedExplanation: String {
        switch self {
        case .declinedContinuation:
            T("This match ended because one of you chose not to continue.",
              "Este match terminó porque una de las personas decidió no continuar.")
        case .expiredNoReply:
            T("This match expired: the extra week passed without a reply.",
              "Este match expiró: pasó la semana adicional sin respuesta.")
        case .expiredNoConfirmation:
            T("This match expired: the interest confirmation was never answered.",
              "Este match expiró: nunca se respondió la confirmación de interés.")
        case .unmatched:
            T("You ended this match.", "Terminaste este match.")
        case .blocked:
            T("This match ended after a block or report.", "Este match terminó tras un bloqueo o reporte.")
        }
    }
}

struct Match: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var profile: Profile
    var createdAt: Date
    var messages: [Message] = []
    var lifecycle: MatchLifecycle = .active
    var endReason: MatchEndReason?
    /// Deadline the backend owns for the current lifecycle stage.
    var stageDeadline: Date?
    var compatibility: CompatibilityResult?
    /// True once we've notified the silent person after 5 unanswered opening messages.
    var openingReminderSent: Bool = false
    /// Backend conversation id (nil in pure local demo mode).
    var conversationId: UUID?
    /// Unread count from inbox API (0 when unknown).
    var unreadCount: Int = 0
    /// Preview line when full message history is not loaded yet.
    var lastMessagePreview: String?


    // MARK: Opening-message rule (max 5 unanswered messages per side)

    static let openingMessageLimit = 5

    var hasReplyFromThem: Bool { messages.contains { $0.sender == .them } }
    var hasMessageFromMe: Bool { messages.contains { $0.sender == .me } }

    /// Number of consecutive messages I have sent that they have not answered.
    var unansweredFromMe: Int {
        var count = 0
        for message in messages.reversed() {
            switch message.sender {
            case .me: count += 1
            case .them: return count
            case .system: continue
            }
        }
        return count
    }

    /// Number of consecutive messages they sent that I have not answered.
    var unansweredFromThem: Int {
        var count = 0
        for message in messages.reversed() {
            switch message.sender {
            case .them: count += 1
            case .me: return count
            case .system: continue
            }
        }
        return count
    }

    /// The conversation is unlocked once they have replied at least once.
    var isConversationOpen: Bool { hasReplyFromThem }

    var remainingOpeningMessages: Int {
        isConversationOpen ? Int.max : max(0, Self.openingMessageLimit - unansweredFromMe)
    }

    var isEnded: Bool { lifecycle == .ended }

    var lastActivity: Date { messages.last?.sentAt ?? createdAt }

    var inboxSortDate: Date { messages.last?.sentAt ?? createdAt }

    /// True when the inbox should list this match (has messages or a server preview).
    var appearsInInbox: Bool {
        !isEnded && (!messages.isEmpty || !(lastMessagePreview ?? "").isEmpty || (unreadCount > 0))
    }

    /// True when I am the one who owes a reply.
    var iOweReply: Bool {
        guard let last = messages.last(where: { $0.sender != .system }) else { return false }
        return last.sender == .them
    }
}

/// Explainable compatibility output shown in the feed and profile.
struct CompatibilityResult: Codable, Equatable, Sendable {
    var overall: Int
    var interests: Int
    var values: Int
    var goals: Int
    var lifestyle: Int
    var zodiac: Int?
    var sharedInterests: [Interest]
    /// Short, human sentence — never exposes private questionnaire answers.
    var explanationEN: String
    var explanationES: String

    var explanation: String { T(explanationEN, explanationES) }
}

