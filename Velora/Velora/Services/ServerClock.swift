//
//  ServerClock.swift
//  VELORA
//
//  Single source of truth for time-sensitive rules (match expiry windows).
//
//  The device clock is never trusted directly: the app stores an offset between
//  the device clock and the last timestamp received from the backend, and every
//  deadline is evaluated against `ServerClock.now`. When a real backend is
//  connected, call `sync(serverDate:)` on every authenticated response.
//

import Foundation

@Observable
final class ServerClock {
    static let shared = ServerClock()

    private static let offsetKey = "velora.serverClockOffset"
    private static let monotonicKey = "velora.lastSeenServerTime"

    /// Difference (seconds) between server time and device time.
    private(set) var offset: TimeInterval
    /// Highest server time ever observed — prevents rewinding the clock.
    private(set) var highWaterMark: Date

    private init() {
        let defaults = UserDefaults.standard
        offset = defaults.double(forKey: Self.offsetKey)
        let stored = defaults.double(forKey: Self.monotonicKey)
        highWaterMark = stored > 0 ? Date(timeIntervalSince1970: stored) : Date()
    }

    /// Authoritative "now". Monotonic: it can never move backwards, so changing
    /// the phone date cannot make an expired window look active again.
    var now: Date {
        let candidate = Date().addingTimeInterval(offset)
        return max(candidate, highWaterMark)
    }

    /// Call with the `Date` header / payload timestamp from the backend.
    func sync(serverDate: Date) {
        offset = serverDate.timeIntervalSinceNow
        advanceHighWaterMark(to: serverDate)
    }

    /// Records forward progress of time so it cannot be rolled back locally.
    func tick() { advanceHighWaterMark(to: Date().addingTimeInterval(offset)) }

    private func advanceHighWaterMark(to date: Date) {
        guard date > highWaterMark else { return }
        highWaterMark = date
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: Self.monotonicKey)
        UserDefaults.standard.set(offset, forKey: Self.offsetKey)
    }
}

enum MatchWindow {
    /// After someone uses all 5 opening messages with no reply, wait this long
    /// before reminding the silent person and asking if they want to continue.
    static let silenceAfterOpeningLimit: TimeInterval = 1 * 24 * 3600
    /// General silence (fewer than 5 unanswered) before asking to continue.
    static let silenceBeforeConfirmation: TimeInterval = 2 * 24 * 3600
    /// Time allowed to answer that confirmation prompt.
    static let confirmationDeadline: TimeInterval = 24 * 3600
    /// Extra time granted when the user confirms interest.
    static let graceAfterConfirmation: TimeInterval = 7 * 24 * 3600
    /// Final notice delivered before removal.
    static let finalNoticeLead: TimeInterval = 12 * 3600
}

