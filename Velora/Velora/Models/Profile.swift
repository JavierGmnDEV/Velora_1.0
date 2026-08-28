//
//  Profile.swift
//  VELORA
//
//  Profile, identity and preference models.
//

import Foundation

// MARK: - Identity

enum Gender: String, Codable, CaseIterable, Identifiable, Sendable {
    case woman, man, nonBinary, other

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .woman: T("Woman", "Mujer")
        case .man: T("Man", "Hombre")
        case .nonBinary: T("Non-binary", "No binario")
        case .other: T("Another identity", "Otra identidad")
        }
    }
}

enum RelationshipGoal: String, Codable, CaseIterable, Identifiable, Sendable {
    case longTerm, longTermOpenToShort, newFriends, stillFiguringOut, casual

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .longTerm: T("Long-term relationship", "Relación seria")
        case .longTermOpenToShort: T("Long-term, open to short", "Seria, abierto a algo corto")
        case .casual: T("Something casual", "Algo casual")
        case .newFriends: T("New friends", "Nuevas amistades")
        case .stillFiguringOut: T("Still figuring it out", "Aún lo estoy decidiendo")
        }
    }

    /// Two goals are considered mutually acceptable when they sit close on the
    /// commitment spectrum. Used as a *mandatory* filter.
    func isCompatible(with other: RelationshipGoal) -> Bool {
        if self == other { return true }
        if self == .stillFiguringOut || other == .stillFiguringOut { return true }
        let serious: Set<RelationshipGoal> = [.longTerm, .longTermOpenToShort]
        let light: Set<RelationshipGoal> = [.casual, .longTermOpenToShort, .newFriends]
        return (serious.contains(self) && serious.contains(other))
            || (light.contains(self) && light.contains(other))
    }

    static let maxLookingForSelections = 3

    /// Human-readable list for profile cards ("Relación seria · Algo casual").
    static func summary(of goals: Set<RelationshipGoal>) -> String {
        goals
            .sorted { $0.rawValue < $1.rawValue }
            .map(\.localizedName)
            .joined(separator: " · ")
    }
}

extension Set where Element == RelationshipGoal {
    /// Select/deselect a goal while enforcing 1…3 selections.
    mutating func toggleLookingFor(_ goal: RelationshipGoal) {
        if contains(goal) {
            if count > 1 { remove(goal) }
        } else if count < RelationshipGoal.maxLookingForSelections {
            insert(goal)
        }
    }

    /// True when any pair across the two sets is compatible.
    func isCompatible(with other: Set<RelationshipGoal>) -> Bool {
        for mine in self {
            for theirs in other where mine.isCompatible(with: theirs) {
                return true
            }
        }
        return false
    }
}

enum Interest: String, Codable, CaseIterable, Identifiable, Sendable {
    case travel, cooking, cinema, liveMusic, hiking, gym, art, reading
    case coffee, dancing, photography, gaming, football, yoga, wine, volunteering
    case languages, pets, theatre, running

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .travel: T("Travel", "Viajar")
        case .cooking: T("Cooking", "Cocinar")
        case .cinema: T("Cinema", "Cine")
        case .liveMusic: T("Live music", "Música en vivo")
        case .hiking: T("Hiking", "Senderismo")
        case .gym: T("Gym", "Gimnasio")
        case .art: T("Art", "Arte")
        case .reading: T("Reading", "Lectura")
        case .coffee: T("Coffee", "Café")
        case .dancing: T("Dancing", "Baile")
        case .photography: T("Photography", "Fotografía")
        case .gaming: T("Gaming", "Videojuegos")
        case .football: T("Football", "Fútbol")
        case .yoga: T("Yoga", "Yoga")
        case .wine: T("Wine", "Vino")
        case .volunteering: T("Volunteering", "Voluntariado")
        case .languages: T("Languages", "Idiomas")
        case .pets: T("Pets", "Mascotas")
        case .theatre: T("Theatre", "Teatro")
        case .running: T("Running", "Correr")
        }
    }

    var symbolName: String {
        switch self {
        case .travel: "airplane"
        case .cooking: "fork.knife"
        case .cinema: "film"
        case .liveMusic: "music.mic"
        case .hiking: "mountain.2"
        case .gym: "dumbbell"
        case .art: "paintpalette"
        case .reading: "book"
        case .coffee: "cup.and.saucer"
        case .dancing: "figure.dance"
        case .photography: "camera"
        case .gaming: "gamecontroller"
        case .football: "soccerball"
        case .yoga: "figure.yoga"
        case .wine: "wineglass"
        case .volunteering: "hands.sparkles"
        case .languages: "character.bubble"
        case .pets: "pawprint"
        case .theatre: "theatermasks"
        case .running: "figure.run"
        }
    }
}

enum VerificationState: String, Codable, Sendable {
    case unverified, pending, photoVerified, idVerified

    var localizedName: String {
        switch self {
        case .unverified: T("Not verified", "Sin verificar")
        case .pending: T("Review in progress", "Revisión en curso")
        case .photoVerified: T("Photo verified", "Foto verificada")
        case .idVerified: T("ID verified", "Identidad verificada")
        }
    }

    var isVerified: Bool { self == .photoVerified || self == .idVerified }
}

// MARK: - Zodiac preferences

enum ZodiacPreferenceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Zodiac plays no part at all.
    case off
    /// Zodiac only re-orders results (soft signal, small weight).
    case soft
    /// Only the selected signs / elements are shown (hard filter).
    case strict

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .off: T("No zodiac preference", "Sin preferencia zodiacal")
        case .soft: T("Use it to sort profiles", "Usarlo para ordenar perfiles")
        case .strict: T("Only show selected signs", "Mostrar solo signos seleccionados")
        }
    }

    var localizedDetail: String {
        switch self {
        case .off: T("Astrology is completely disabled for your discovery.", "La astrología está totalmente desactivada en tu descubrimiento.")
        case .soft: T("Profiles stay visible; affinity only changes their order.", "Los perfiles siguen visibles; la afinidad solo cambia su orden.")
        case .strict: T("Profiles outside your selection will be hidden.", "Los perfiles fuera de tu selección quedarán ocultos.")
        }
    }
}

struct ZodiacSettings: Codable, Equatable, Sendable {
    var showSignOnProfile: Bool = true
    var mode: ZodiacPreferenceMode = .soft
    var preferredSigns: Set<ZodiacSign> = []
    var preferredElements: Set<ZodiacElement> = []

    /// Whether the profile owner allows affinity to be computed and displayed.
    var allowsAffinityDisplay: Bool { showSignOnProfile && mode != .off }

    func accepts(_ sign: ZodiacSign) -> Bool {
        guard mode == .strict else { return true }
        if preferredSigns.isEmpty && preferredElements.isEmpty { return true }
        return preferredSigns.contains(sign) || preferredElements.contains(sign.element)
    }
}

// MARK: - Religion (API snake_case)

enum ProfileReligion: String, Codable, CaseIterable, Identifiable, Sendable {
    case christian, catholic, jewish, muslim, hindu, buddhist
    case spiritual, agnostic, atheist, other
    case preferNotToSay = "prefer_not_to_say"

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .christian: T("Christian", "Cristiana/o")
        case .catholic: T("Catholic", "Católica/o")
        case .jewish: T("Jewish", "Judía/o")
        case .muslim: T("Muslim", "Musulmana/o")
        case .hindu: T("Hindu", "Hindú")
        case .buddhist: T("Buddhist", "Budista")
        case .spiritual: T("Spiritual", "Espiritual")
        case .agnostic: T("Agnostic", "Agnóstica/o")
        case .atheist: T("Atheist", "Ateísta")
        case .other: T("Other", "Otra")
        case .preferNotToSay: T("Prefer not to say", "Prefiero no decirlo")
        }
    }

    static func fromApi(_ raw: String?) -> ProfileReligion {
        guard let raw, let value = ProfileReligion(rawValue: raw) else { return .preferNotToSay }
        return value
    }
}

/// Server dealbreaker attribute keys (`profile_attributes`).
enum DealbreakerKey: String, CaseIterable, Identifiable, Sendable {
    case smoker, hasKids = "has_kids", wantsPets = "wants_pets", vegan, athletic

    var id: String { rawValue }

    var localizedExcludeTitle: String {
        switch self {
        case .smoker: T("No smokers", "Sin fumadores")
        case .hasKids: T("No kids", "Sin hijos")
        case .wantsPets: T("Doesn't want pets", "Que no quiera mascotas")
        case .vegan: T("Not vegan", "Que no sea vegana/o")
        case .athletic: T("Not athletic-focused", "Que no sea solo atlético")
        }
    }

    /// Value stored in dealbreakers JSON: exclude people who declare this as `true`.
    var excludedAttributeValue: Bool { false }
}

// MARK: - Discovery preferences

struct DiscoveryPreferences: Codable, Equatable, Sendable {
    // Mandatory filters — never bypassed by any scoring signal.
    var interestedIn: Set<Gender> = [.woman, .man, .nonBinary]
    var minAge: Int = 24
    var maxAge: Int = 42
    /// Always stored in kilometres; UI converts via `DistanceUnits`.
    var maxDistanceKm: Int = 50
    /// Up to three relationship intents the user is open to.
    var goals: Set<RelationshipGoal> = [.longTerm]
    var verifiedOnly: Bool = false
    var appleOnly: Bool = false
    /// Keys are AttributeCode values; value is the required attribute on candidates.
    var dealbreakers: [String: Bool] = [:]

    // Optional filters — used only for ranking.
    var preferredLanguages: Set<String> = []
    var zodiac = ZodiacSettings()
    var sortMode: SortMode = .overall

    enum SortMode: String, Codable, CaseIterable, Identifiable, Sendable {
        case overall, zodiac, distance

        var id: String { rawValue }

        var localizedName: String {
            switch self {
            case .overall: T("Overall match", "Compatibilidad general")
            case .zodiac: T("Zodiac affinity", "Afinidad zodiacal")
            case .distance: T("Closest first", "Más cercanos")
            }
        }
    }

    mutating func setDealbreaker(_ key: DealbreakerKey, enabled: Bool) {
        if enabled {
            dealbreakers[key.rawValue] = key.excludedAttributeValue
        } else {
            dealbreakers.removeValue(forKey: key.rawValue)
        }
    }

    func isDealbreakerEnabled(_ key: DealbreakerKey) -> Bool {
        dealbreakers[key.rawValue] != nil
    }
}

// MARK: - Privacy

struct PrivacySettings: Codable, Equatable, Sendable {
    var profilePaused: Bool = false
    var hideExactLocation: Bool = true
    var hideAge: Bool = false
    var showOnlineStatus: Bool = false
    var incognito: Bool = false
    var allowReadReceipts: Bool = true
}

// MARK: - Profile

struct Profile: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var displayName: String = ""
    var birthDate: Date = Calendar.gregorianUTC.date(byAdding: .year, value: -28, to: Date()) ?? Date()
    var gender: Gender = .woman
    /// Up to three relationship intents shown on the profile.
    var goals: Set<RelationshipGoal> = [.longTerm]
    var bio: String = ""
    var occupation: String = ""
    var showOccupation: Bool = true
    /// Height in centimetres (API `height_cm`, 120…250).
    var heightCm: Int = 170
    var religion: ProfileReligion = .preferNotToSay
    var interests: Set<Interest> = []
    var languages: Set<String> = ["Español"]
    /// Coarse city label. Exact coordinates are never shown in the UI.
    var cityLabel: String = ""
    /// Distance in km from the signed-in user, rounded before display.
    var approximateDistanceKm: Int = 0
    var photoNames: [String] = []
    /// Remote photo URLs from the backend (preferred over local `photoNames` when present).
    var remotePhotoURLs: [String] = []
    /// Sign reported by the API for other users (birth date is not public).
    var remoteZodiacSign: ZodiacSign? = nil
    /// Affinity score from the discovery feed when available (0–100).
    var serverZodiacAffinity: Int? = nil
    var verification: VerificationState = .unverified
    var zodiac = ZodiacSettings()
    var questionnaire = QuestionnaireAnswers()
    var privacy = PrivacySettings()
    /// Last GPS fix used for `PUT /v1/me/location` (not shown to other users).
    var lastLatitude: Double?
    var lastLongitude: Double?
    var lastLocationAccuracyM: Double?

    var age: Int {
        let years = Calendar.gregorianUTC.dateComponents([.year], from: birthDate, to: Date()).year
        return max(0, years ?? 0)
    }

    var sign: ZodiacSign { ZodiacSign.from(birthDate: birthDate) }

    /// Prefer the server-reported sign for other people; fall back to birth-date derivation.
    var effectiveSign: ZodiacSign { remoteZodiacSign ?? sign }

    /// Sign shown to other users — nil when the owner hides it.
    var publicSign: ZodiacSign? { zodiac.showSignOnProfile ? effectiveSign : nil }

    var isAdult: Bool { age >= 18 }

    /// Coarse distance string; never reveals an exact position.
    var distanceLabel: String {
        if approximateDistanceKm <= 1 {
            return DistanceUnits.usesMetric
                ? T("Less than 1 km away", "A menos de 1 km")
                : T("Less than 1 mi away", "A menos de 1 mi")
        }
        let roundedKm = approximateDistanceKm < 10
            ? approximateDistanceKm
            : Int((Double(approximateDistanceKm) / 5).rounded() * 5)
        let formatted = DistanceUnits.format(km: roundedKm)
        return T("\(formatted) away", "A \(formatted)")
    }

    /// Everything the onboarding flow requires before the feed unlocks.
    var isComplete: Bool {
        let hasPhotos = !photoNames.isEmpty || !remotePhotoURLs.isEmpty
        let verificationOK = !VeloraFeatureFlags.selfieVerificationEnabled
            || verification.isVerified
            || !remotePhotoURLs.isEmpty
        return !displayName.trimmingCharacters(in: .whitespaces).isEmpty
            && interests.count >= 3
            && !bio.trimmingCharacters(in: .whitespaces).isEmpty
            && isAdult
            && hasPhotos
            && verificationOK
    }
}
