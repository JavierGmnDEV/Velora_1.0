import Foundation

/// Cliente HTTP contra el API de Velora (auth, feed, swipes, chat).
enum VeloraApiClient {
  enum ApiError: LocalizedError {
    case badStatus(Int, String?)
    case decoding
    case transport(Error)
    case notAuthenticated

    var errorDescription: String? {
      switch self {
      case let .badStatus(code, body):
        if let body, let data = body.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
          let detail = (obj["detail"] as? String)
            ?? (obj["message"] as? String)
            ?? (obj["title"] as? String)
          if let detail, !detail.isEmpty { return detail }
        }
        return "HTTP \(code)" + (body.map { ": \($0)" } ?? "")
      case .decoding:
        return T("Invalid server response", "Respuesta inválida del servidor")
      case let .transport(err):
        return err.localizedDescription
      case .notAuthenticated:
        return T("Not signed in", "Sesión no iniciada")
      }
    }
  }

  // MARK: - DTOs

  struct AuthResponseDTO: Decodable {
    let accessToken: String
    let refreshToken: String
    let isNewUser: Bool
    let user: UserDTO
    enum CodingKeys: String, CodingKey {
      case accessToken = "access_token"
      case refreshToken = "refresh_token"
      case isNewUser = "is_new_user"
      case user
    }
  }

  struct UserDTO: Decodable {
    let id: String
    let email: String?
    let locale: String?
  }

  struct MeDTO: Decodable {
    let id: String
    let email: String?
    let locale: String?
    let usesMetric: Bool?
    enum CodingKeys: String, CodingKey {
      case id, email, locale
      case usesMetric = "uses_metric"
    }
  }

  struct MyProfileDTO: Decodable {
    let userId: String
    let displayName: String?
    let birthDate: String?
    let age: Int?
    let gender: String?
    let bio: String?
    let cityDisplay: String?
    let occupation: String?
    let showOccupation: Bool?
    let heightCm: Int?
    let lookingFor: String?
    let religion: String?
    let interests: [String]?
    let verificationStatus: String?
    let onboardingCompletedAt: String?
    let showZodiacSign: Bool?
    enum CodingKeys: String, CodingKey {
      case userId = "user_id"
      case displayName = "display_name"
      case birthDate = "birth_date"
      case age, gender, bio, interests, religion, occupation
      case cityDisplay = "city_display"
      case showOccupation = "show_occupation"
      case heightCm = "height_cm"
      case lookingFor = "looking_for"
      case verificationStatus = "verification_status"
      case onboardingCompletedAt = "onboarding_completed_at"
      case showZodiacSign = "show_zodiac_sign"
    }
  }

  struct PreferencesDTO: Decodable {
    let interestedIn: [String]?
    let minAge: Int?
    let maxAge: Int?
    let maxDistanceKm: Int?
    let lookingFor: String?
    let verifiedOnly: Bool?
    let appleOnly: Bool?
    let dealbreakers: [String: Bool]?
    let zodiacMode: String?
    let preferredZodiacSigns: [String]?
    let preferredZodiacElements: [String]?
    let sortMode: String?
    enum CodingKeys: String, CodingKey {
      case interestedIn = "interested_in"
      case minAge = "min_age"
      case maxAge = "max_age"
      case maxDistanceKm = "max_distance_km"
      case lookingFor = "looking_for"
      case verifiedOnly = "verified_only"
      case appleOnly = "apple_only"
      case dealbreakers
      case zodiacMode = "zodiac_mode"
      case preferredZodiacSigns = "preferred_zodiac_signs"
      case preferredZodiacElements = "preferred_zodiac_elements"
      case sortMode = "sort_mode"
    }
  }

  struct PrivacyDTO: Decodable {
    var profilePaused: Bool
    var hideExactLocation: Bool
    var hideAge: Bool
    var showOnlineStatus: Bool
    var incognito: Bool
    var allowReadReceipts: Bool
    enum CodingKeys: String, CodingKey {
      case profilePaused = "profile_paused"
      case hideExactLocation = "hide_exact_location"
      case hideAge = "hide_age"
      case showOnlineStatus = "show_online_status"
      case incognito
      case allowReadReceipts = "allow_read_receipts"
    }

    init(from settings: PrivacySettings) {
      profilePaused = settings.profilePaused
      hideExactLocation = settings.hideExactLocation
      hideAge = settings.hideAge
      showOnlineStatus = settings.showOnlineStatus
      incognito = settings.incognito
      allowReadReceipts = settings.allowReadReceipts
    }

    func toSettings() -> PrivacySettings {
      var s = PrivacySettings()
      s.profilePaused = profilePaused
      s.hideExactLocation = hideExactLocation
      s.hideAge = hideAge
      s.showOnlineStatus = showOnlineStatus
      s.incognito = incognito
      s.allowReadReceipts = allowReadReceipts
      return s
    }

    init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      profilePaused = try c.decodeIfPresent(Bool.self, forKey: .profilePaused) ?? false
      hideExactLocation = try c.decodeIfPresent(Bool.self, forKey: .hideExactLocation) ?? true
      hideAge = try c.decodeIfPresent(Bool.self, forKey: .hideAge) ?? false
      showOnlineStatus = try c.decodeIfPresent(Bool.self, forKey: .showOnlineStatus) ?? false
      incognito = try c.decodeIfPresent(Bool.self, forKey: .incognito) ?? false
      allowReadReceipts = try c.decodeIfPresent(Bool.self, forKey: .allowReadReceipts) ?? true
    }
  }

  struct EntitlementDTO: Decodable {
    let accessType: String
    let hasAccess: Bool
    let trialDaysRemaining: Int?
    enum CodingKeys: String, CodingKey {
      case accessType = "access_type"
      case hasAccess = "has_access"
      case trialDaysRemaining = "trial_days_remaining"
    }
  }

  struct PublicProfileDTO: Decodable {
    let userId: String
    let displayName: String
    let age: Int
    let gender: String
    let bio: String?
    let cityDisplay: String?
    let occupation: String?
    let distanceBucketKm: Double?
    let heightCm: Int?
    let lookingFor: String?
    let interests: [String]?
    let isVerified: Bool?
    let photoUrls: [String]?
    let zodiacSign: String?
    let zodiacAffinity: Int?
    enum CodingKeys: String, CodingKey {
      case userId = "user_id"
      case displayName = "display_name"
      case age, gender, bio, occupation, interests
      case cityDisplay = "city_display"
      case distanceBucketKm = "distance_bucket_km"
      case heightCm = "height_cm"
      case lookingFor = "looking_for"
      case isVerified = "is_verified"
      case photoUrls = "photo_urls"
      case zodiacSign = "zodiac_sign"
      case zodiacAffinity = "zodiac_affinity"
    }

    func toProfile() -> Profile {
      var profile = Profile()
      profile.id = UUID(uuidString: userId) ?? UUID()
      profile.displayName = displayName
      let years = max(VeloraConfig.minimumAge, age)
      profile.birthDate = Calendar.gregorianUTC.date(byAdding: .year, value: -years, to: Date()) ?? Date()
      profile.gender = Gender.fromApi(gender)
      profile.goals = RelationshipGoal.fromApi(lookingFor)
      profile.bio = bio ?? ""
      profile.cityLabel = cityDisplay ?? ""
      profile.occupation = occupation ?? ""
      profile.showOccupation = !(occupation ?? "").isEmpty
      profile.approximateDistanceKm = Int(distanceBucketKm ?? 0)
      profile.interests = Interest.fromApi(interests ?? [])
      profile.remotePhotoURLs = photoUrls ?? []
      profile.verification = (isVerified == true) ? .photoVerified : .unverified
      if let heightCm {
        profile.heightCm = heightCm
      }
      if let zodiacSign, let sign = ZodiacSign(rawValue: zodiacSign) {
        profile.remoteZodiacSign = sign
        profile.zodiac.showSignOnProfile = true
      } else {
        profile.zodiac.showSignOnProfile = false
      }
      profile.serverZodiacAffinity = zodiacAffinity
      return profile
    }
  }

  struct FeedDTO: Decodable {
    let items: [PublicProfileDTO]
    let nextCursor: String?
    enum CodingKeys: String, CodingKey {
      case items
      case nextCursor = "next_cursor"
    }
  }

  struct SwipeResultDTO: Decodable {
    let matchCreated: Bool
    let matchId: String?
    let conversationId: String?
    enum CodingKeys: String, CodingKey {
      case matchCreated = "match_created"
      case matchId = "match_id"
      case conversationId = "conversation_id"
    }
  }

  struct MatchItemDTO: Decodable {
    let matchId: String
    let matchedAt: String?
    let conversationId: String
    let otherUser: PublicProfileDTO
    enum CodingKeys: String, CodingKey {
      case matchId = "match_id"
      case matchedAt = "matched_at"
      case conversationId = "conversation_id"
      case otherUser = "other_user"
    }
  }

  struct MatchPageDTO: Decodable {
    let items: [MatchItemDTO]
    let nextCursor: String?
    enum CodingKeys: String, CodingKey {
      case items
      case nextCursor = "next_cursor"
    }
  }

  struct InboxItemDTO: Decodable {
    let conversationId: String
    let matchId: String
    let otherUser: PublicProfileDTO
    let lastMessagePreview: String?
    let unreadCount: Int?
    let quickMessagesSent: Int?
    let hasReceivedReply: Bool?
    let canSend: Bool?
    enum CodingKeys: String, CodingKey {
      case conversationId = "conversation_id"
      case matchId = "match_id"
      case otherUser = "other_user"
      case lastMessagePreview = "last_message_preview"
      case unreadCount = "unread_count"
      case quickMessagesSent = "quick_messages_sent"
      case hasReceivedReply = "has_received_reply"
      case canSend = "can_send"
    }
  }

  struct InboxPageDTO: Decodable {
    let items: [InboxItemDTO]
    let nextCursor: String?
    enum CodingKeys: String, CodingKey {
      case items
      case nextCursor = "next_cursor"
    }
  }

  struct MessageDTO: Decodable {
    let id: String
    let conversationId: String
    let senderUserId: String
    let clientMessageId: String?
    let body: String
    let messageKind: String?
    let attachmentId: String?
    let viewOnce: Bool?
    let viewedAt: String?
    let isQuickMessage: Bool?
    let sequenceNumber: Int?
    let createdAt: String?
    enum CodingKeys: String, CodingKey {
      case id
      case conversationId = "conversation_id"
      case senderUserId = "sender_user_id"
      case clientMessageId = "client_message_id"
      case body
      case messageKind = "message_kind"
      case attachmentId = "attachment_id"
      case viewOnce = "view_once"
      case viewedAt = "viewed_at"
      case isQuickMessage = "is_quick_message"
      case sequenceNumber = "sequence_number"
      case createdAt = "created_at"
    }
  }

  struct ChatAttachmentUploadDTO: Decodable {
    let attachmentId: String
    let contentType: String?
    enum CodingKeys: String, CodingKey {
      case attachmentId = "attachment_id"
      case contentType = "content_type"
    }
  }

  struct MessagesPageDTO: Decodable {
    let items: [MessageDTO]
  }

  // MARK: - Auth

  static func requireToken() throws -> String {
    guard let token = AuthTokenStore.accessToken, !token.isEmpty else {
      throw ApiError.notAuthenticated
    }
    return token
  }

  static func rewriteStorageURL(_ raw: String) -> String { raw }

  // MARK: - Auth

  #if DEBUG
  static func devLogin(deviceId: String, email: String?) async throws -> AuthResponseDTO {
    var body: [String: Any] = ["device_id": deviceId]
    if let email, !email.isEmpty { body["email"] = email }
    return try decode(await postJSON(path: "/v1/auth/dev", json: body, bearer: nil, allowsRetry: false))
  }
  #endif

  /// Renueva access + refresh (rotación). Se llama solo o tras un 401.
  @discardableResult
  static func refreshSession() async throws -> AuthResponseDTO {
    try await TokenRefreshCoordinator.shared.refresh()
  }

  static func fetchMe(accessToken: String) async throws -> MeDTO {
    try decode(await getJSON(path: "/v1/me", bearer: accessToken, allowsRetry: false))
  }

  static func fetchMyProfile() async throws -> MyProfileDTO {
    try decode(await getJSON(path: "/v1/me/profile", bearer: try requireToken()))
  }

  static func fetchPreferences() async throws -> PreferencesDTO {
    try decode(await getJSON(path: "/v1/me/preferences", bearer: try requireToken()))
  }

  static func fetchPrivacy() async throws -> PrivacyDTO {
    try decode(await getJSON(path: "/v1/me/privacy", bearer: try requireToken()))
  }

  static func putPrivacy(_ settings: PrivacySettings) async throws -> PrivacyDTO {
    let dto = PrivacyDTO(from: settings)
    let body: [String: Any] = [
      "profile_paused": dto.profilePaused,
      "hide_exact_location": dto.hideExactLocation,
      "hide_age": dto.hideAge,
      "show_online_status": dto.showOnlineStatus,
      "incognito": dto.incognito,
      "allow_read_receipts": dto.allowReadReceipts
    ]
    return try decode(await putJSON(path: "/v1/me/privacy", json: body, bearer: try requireToken()))
  }

  static func logout(accessToken: String) async throws {
    _ = try await postJSON(path: "/v1/auth/logout", json: [:], bearer: accessToken, allowsRetry: false)
  }

  static func startTrial() async throws -> EntitlementDTO {
    try decode(await postJSON(path: "/v1/billing/trial/start", json: [:], bearer: try requireToken()))
  }

  static func fetchEntitlement() async throws -> EntitlementDTO {
    try decode(await getJSON(path: "/v1/billing/entitlement", bearer: try requireToken()))
  }

  static func verifyAppStoreTransaction(signedTransaction: String) async throws -> EntitlementDTO {
    try decode(
      await postJSON(
        path: "/v1/billing/app-store/verify",
        json: ["signed_transaction": signedTransaction],
        bearer: try requireToken()
      )
    )
  }

  static func signInWithApple(identityToken: String, deviceId: String) async throws -> AuthResponseDTO {
    try decode(
      await postJSON(
        path: "/v1/auth/apple",
        json: [
          "identity_token": identityToken,
          "device_id": deviceId
        ],
        bearer: nil,
        allowsRetry: false
      )
    )
  }

  static func deleteAccount() async throws {
    _ = try await deleteJSON(path: "/v1/me", bearer: try requireToken())
  }

  static func reportUser(userId: UUID, reasonCode: String, freeText: String?) async throws {
    var body: [String: Any] = [
      "reason_code": reasonCode,
      "context_type": "profile"
    ]
    if let freeText, !freeText.isEmpty {
      body["free_text"] = String(freeText.prefix(1000))
    }
    _ = try await postJSON(
      path: "/v1/users/\(userId.uuidString.lowercased())/report",
      json: body,
      bearer: try requireToken()
    )
  }

  static func registerPushToken(_ token: String, environment: String) async throws {
    _ = try await putJSON(
      path: "/v1/devices/push-token",
      json: [
        "token": token,
        "environment": environment
      ],
      bearer: try requireToken()
    )
  }

  static func unregisterPushToken(_ token: String) async throws {
    _ = try await deleteJSON(
      path: "/v1/devices/push-token",
      bearer: try requireToken(),
      json: ["token": token]
    )
  }

  struct UploadUrlItemDTO: Decodable {
    let photoId: String
    let uploadUrl: String
    enum CodingKeys: String, CodingKey {
      case photoId = "photo_id"
      case uploadUrl = "upload_url"
    }
  }

  struct UploadUrlsDTO: Decodable {
    let items: [UploadUrlItemDTO]
  }

  // MARK: - Profile / prefs / photos

  static func putProfile(
    displayName: String,
    birthDate: String,
    gender: String,
    bio: String,
    cityDisplay: String,
    occupation: String,
    showOccupation: Bool,
    heightCm: Int,
    lookingFor: String,
    religion: String,
    interests: [String],
    showZodiacSign: Bool = true
  ) async throws {
    let body: [String: Any] = [
      "display_name": displayName,
      "birth_date": birthDate,
      "gender": gender,
      "bio": bio,
      "city_display": cityDisplay,
      "occupation": occupation,
      "show_occupation": showOccupation,
      "height_cm": heightCm,
      "looking_for": lookingFor,
      "religion": religion,
      "interests": interests,
      "show_zodiac_sign": showZodiacSign
    ]
    _ = try await putJSON(path: "/v1/me/profile", json: body, bearer: try requireToken())
  }

  static func completeProfile() async throws {
    _ = try await postJSON(path: "/v1/me/profile/complete", json: [:], bearer: try requireToken())
  }

  static func putLocation(lat: Double, lon: Double, accuracyM: Double?) async throws {
    var body: [String: Any] = ["lat": lat, "lon": lon]
    if let accuracyM { body["accuracy_m"] = accuracyM }
    _ = try await putJSON(path: "/v1/me/location", json: body, bearer: try requireToken())
  }

  static func putPreferences(
    interestedIn: [String],
    minAge: Int,
    maxAge: Int,
    maxDistanceKm: Int,
    lookingFor: String,
    verifiedOnly: Bool,
    appleOnly: Bool,
    dealbreakers: [String: Bool],
    zodiacMode: String,
    preferredZodiacSigns: [String],
    preferredZodiacElements: [String],
    sortMode: String
  ) async throws {
    let body: [String: Any] = [
      "interested_in": interestedIn,
      "min_age": minAge,
      "max_age": maxAge,
      "max_distance_km": maxDistanceKm,
      "strict_distance": true,
      "looking_for": lookingFor,
      "verified_only": verifiedOnly,
      "apple_only": appleOnly,
      "dealbreakers": dealbreakers,
      "zodiac_mode": zodiacMode,
      "preferred_zodiac_signs": preferredZodiacSigns,
      "preferred_zodiac_elements": preferredZodiacElements,
      "sort_mode": sortMode
    ]
    _ = try await putJSON(path: "/v1/me/preferences", json: body, bearer: try requireToken())
  }

  static func uploadPhotos(jpegDataList: [Data]) async throws {
    guard !jpegDataList.isEmpty else { return }
    let token = try requireToken()
    let items = jpegDataList.map { _ in ["content_type": "image/jpeg"] }
    let urls: UploadUrlsDTO = try decode(
      await postJSON(path: "/v1/me/photos/upload-urls", json: ["items": items], bearer: token)
    )
    for (index, item) in urls.items.enumerated() {
      guard index < jpegDataList.count else { break }
      let jpeg = jpegDataList[index]
      let apiURL = try url(for: "/v1/me/photos/\(item.photoId)/content").absoluteString
      do {
        try await putBinary(urlString: apiURL, data: jpeg, contentType: "image/jpeg", bearer: token)
      } catch ApiError.badStatus(let code, _) where code == 404 || code == 405 {
        // Older server builds without /content — last-resort MinIO (often unreachable remotely).
        try await putBinary(
          urlString: rewriteStorageURL(item.uploadUrl),
          data: jpeg,
          contentType: "image/jpeg",
          bearer: nil
        )
      }
      _ = try await postJSON(
        path: "/v1/me/photos/confirm",
        json: ["photo_id": item.photoId],
        bearer: token
      )
    }
  }

  // MARK: - Discovery / match / chat

  static func fetchFeed(limit: Int = 20) async throws -> [Profile] {
    let page: FeedDTO = try decode(
      await getJSON(path: "/v1/discovery/feed?limit=\(limit)", bearer: try requireToken())
    )
    return page.items.map { $0.toProfile() }
  }

  static func swipe(targetUserId: UUID, action: String) async throws -> SwipeResultDTO {
    var request = URLRequest(url: try url(for: "/v1/swipes"))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(try requireToken())", forHTTPHeaderField: "Authorization")
    request.setValue(UUID().uuidString, forHTTPHeaderField: "Idempotency-Key")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "target_user_id": targetUserId.uuidString.lowercased(),
      "action": action
    ])
    return try decode(await perform(request))
  }

  static func fetchMatches() async throws -> [MatchItemDTO] {
    let page: MatchPageDTO = try decode(
      await getJSON(path: "/v1/matches?limit=50", bearer: try requireToken())
    )
    return page.items
  }

  static func fetchInbox() async throws -> [InboxItemDTO] {
    let page: InboxPageDTO = try decode(
      await getJSON(path: "/v1/conversations?limit=50", bearer: try requireToken())
    )
    return page.items
  }

  static func fetchMessages(conversationId: UUID) async throws -> [MessageDTO] {
    let page: MessagesPageDTO = try decode(
      await getJSON(
        path: "/v1/conversations/\(conversationId.uuidString.lowercased())/messages?limit=100",
        bearer: try requireToken()
      )
    )
    return page.items
  }

  static func sendMessage(
    conversationId: UUID,
    body: String,
    clientMessageId: UUID,
    messageKind: String = "text",
    attachmentId: UUID? = nil,
    viewOnce: Bool = false
  ) async throws -> MessageDTO {
    var json: [String: Any] = [
      "body": body,
      "client_message_id": clientMessageId.uuidString.lowercased(),
      "message_kind": messageKind
    ]
    if let attachmentId {
      json["attachment_id"] = attachmentId.uuidString.lowercased()
    }
    if viewOnce {
      json["view_once"] = true
    }
    return try decode(
      await postJSON(
        path: "/v1/conversations/\(conversationId.uuidString.lowercased())/messages",
        json: json,
        bearer: try requireToken()
      )
    )
  }

  static func uploadChatAttachment(conversationId: UUID, jpegData: Data) async throws -> UUID {
    let token = try requireToken()
    let upload: ChatAttachmentUploadDTO = try decode(
      await postJSON(
        path: "/v1/conversations/\(conversationId.uuidString.lowercased())/attachments/upload-url",
        json: ["content_type": "image/jpeg"],
        bearer: token
      )
    )
    let attachmentId = upload.attachmentId
    let apiURL = try url(for: "/v1/conversations/\(conversationId.uuidString.lowercased())/attachments/\(attachmentId)/content").absoluteString
    try await putBinary(urlString: apiURL, data: jpegData, contentType: "image/jpeg", bearer: token)
    guard let uuid = UUID(uuidString: attachmentId) else {
      throw ApiError.decoding
    }
    ChatAttachmentStore.save(jpegData, attachmentId: uuid)
    return uuid
  }

  static func fetchChatAttachment(attachmentId: UUID) async throws -> Data {
    let token = try requireToken()
    let request = URLRequest(url: try url(for: "/v1/conversations/attachments/\(attachmentId.uuidString.lowercased())"))
    var req = request
    req.httpMethod = "GET"
    req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    let (data, response) = try await URLSession.shared.data(for: req)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw ApiError.badStatus((response as? HTTPURLResponse)?.statusCode ?? -1, "")
    }
    ChatAttachmentStore.save(data, attachmentId: attachmentId)
    return data
  }

  static func markMessageMediaViewed(conversationId: UUID, messageId: UUID) async throws -> MessageDTO {
    try decode(
      await postJSON(
        path: "/v1/conversations/\(conversationId.uuidString.lowercased())/messages/\(messageId.uuidString.lowercased())/view-media",
        json: [:],
        bearer: try requireToken()
      )
    )
  }

  /// `PUT /v1/conversations/{id}/read` — marca hasta `messageId` como leído en el server.
  static func markConversationRead(conversationId: UUID, messageId: UUID) async throws {
    _ = try await putJSON(
      path: "/v1/conversations/\(conversationId.uuidString.lowercased())/read",
      json: ["message_id": messageId.uuidString.lowercased()],
      bearer: try requireToken()
    )
  }

  static func blockUser(userId: UUID) async throws {
    _ = try await postJSON(
      path: "/v1/users/\(userId.uuidString.lowercased())/block",
      json: [:],
      bearer: try requireToken()
    )
  }

  static func unmatch(matchId: UUID) async throws {
    _ = try await postJSON(
      path: "/v1/matches/\(matchId.uuidString.lowercased())/unmatch",
      json: [:],
      bearer: try requireToken()
    )
  }

  // MARK: - HTTP

  private static func url(for path: String) throws -> URL {
    guard let url = URL(string: path, relativeTo: VeloraConfig.apiBaseURL)?.absoluteURL else {
      throw ApiError.badStatus(-1, "bad url")
    }
    return url
  }

  private static func getJSON(path: String, bearer: String?, allowsRetry: Bool = true) async throws -> Data {
    var request = URLRequest(url: try url(for: path))
    request.httpMethod = "GET"
    if let bearer {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    return try await perform(request, allowsRetry: allowsRetry)
  }

  private static func postJSON(
    path: String,
    json: [String: Any],
    bearer: String?,
    allowsRetry: Bool = true
  ) async throws -> Data {
    var request = URLRequest(url: try url(for: path))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let bearer {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    request.httpBody = try JSONSerialization.data(withJSONObject: json)
    return try await perform(request, allowsRetry: allowsRetry)
  }

  private static func putJSON(path: String, json: [String: Any], bearer: String?) async throws -> Data {
    var request = URLRequest(url: try url(for: path))
    request.httpMethod = "PUT"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let bearer {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    request.httpBody = try JSONSerialization.data(withJSONObject: json)
    return try await perform(request)
  }

  private static func deleteJSON(
    path: String,
    bearer: String?,
    json: [String: Any]? = nil
  ) async throws -> Data {
    var request = URLRequest(url: try url(for: path))
    request.httpMethod = "DELETE"
    if let bearer {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    if let json {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: json)
    }
    return try await perform(request)
  }

  private static func putBinary(
    urlString: String,
    data: Data,
    contentType: String,
    bearer: String? = nil
  ) async throws {
    guard let url = URL(string: urlString) else { throw ApiError.badStatus(-1, "bad upload url") }
    var request = URLRequest(url: url)
    request.httpMethod = "PUT"
    request.setValue(contentType, forHTTPHeaderField: "Content-Type")
    if let bearer {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    request.httpBody = data
    _ = try await perform(request)
  }

  private static func perform(_ request: URLRequest, allowsRetry: Bool = true) async throws -> Data {
    let (data, response): (Data, URLResponse)
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch {
      throw ApiError.transport(error)
    }
    guard let http = response as? HTTPURLResponse else {
      throw ApiError.badStatus(-1, nil)
    }
    if (200..<300).contains(http.statusCode) {
      return data
    }

    let path = request.url?.path ?? ""
    let isAuthEndpoint = path.contains("/v1/auth/refresh")
      || path.contains("/v1/auth/dev")
      || path.contains("/v1/auth/apple")
    let hadBearer = request.value(forHTTPHeaderField: "Authorization") != nil

    if http.statusCode == 401, allowsRetry, hadBearer, !isAuthEndpoint {
      do {
        try await TokenRefreshCoordinator.shared.refresh()
      } catch {
        throw ApiError.badStatus(401, String(data: data, encoding: .utf8))
      }
      var retry = request
      if let token = AuthTokenStore.accessToken {
        retry.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
      }
      return try await perform(retry, allowsRetry: false)
    }

    throw ApiError.badStatus(http.statusCode, String(data: data, encoding: .utf8))
  }

  private static func decode<T: Decodable>(_ data: Data) throws -> T {
    do {
      return try JSONDecoder().decode(T.self, from: data)
    } catch {
      throw ApiError.decoding
    }
  }
}

/// Single-flight refresh so parallel 401s don't burn a rotated refresh token.
actor TokenRefreshCoordinator {
  static let shared = TokenRefreshCoordinator()

  private var inFlight: Task<VeloraApiClient.AuthResponseDTO, Error>?

  @discardableResult
  func refresh() async throws -> VeloraApiClient.AuthResponseDTO {
    if let inFlight {
      return try await inFlight.value
    }
    let task = Task<VeloraApiClient.AuthResponseDTO, Error> {
      guard let refresh = AuthTokenStore.refreshToken, !refresh.isEmpty else {
        throw VeloraApiClient.ApiError.notAuthenticated
      }
      var request = URLRequest(url: try VeloraApiClient.urlForRefresh())
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: ["refresh_token": refresh])
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse else {
        throw VeloraApiClient.ApiError.badStatus(-1, nil)
      }
      guard (200..<300).contains(http.statusCode) else {
        // Refresh muerto → limpia sesión local.
        AuthTokenStore.clear()
        throw VeloraApiClient.ApiError.badStatus(http.statusCode, String(data: data, encoding: .utf8))
      }
      let auth = try JSONDecoder().decode(VeloraApiClient.AuthResponseDTO.self, from: data)
      AuthTokenStore.save(
        accessToken: auth.accessToken,
        refreshToken: auth.refreshToken,
        userId: auth.user.id
      )
      await MainActor.run {
        VeloraRealtimeService.shared.reconnect()
      }
      return auth
    }
    inFlight = task
    defer { inFlight = nil }
    return try await task.value
  }
}

extension VeloraApiClient {
  /// Exposed for the refresh coordinator (same base URL rules).
  fileprivate static func urlForRefresh() throws -> URL {
    try url(for: "/v1/auth/refresh")
  }
}

// MARK: - Model mapping helpers

extension Gender {
  static func fromApi(_ raw: String?) -> Gender {
    switch raw {
    case "woman": return .woman
    case "man": return .man
    case "non_binary": return .nonBinary
    default: return .other
    }
  }

  var apiValue: String {
    switch self {
    case .woman: return "woman"
    case .man: return "man"
    case .nonBinary: return "non_binary"
    case .other: return "other"
    }
  }
}

extension RelationshipGoal {
  static func fromApi(_ raw: String?) -> Set<RelationshipGoal> {
    switch raw {
    case "relationship": return [.longTerm]
    case "casual": return [.casual]
    case "friendship": return [.newFriends]
    default: return [.stillFiguringOut]
    }
  }

  var apiValue: String {
    switch self {
    case .longTerm, .longTermOpenToShort: return "relationship"
    case .casual: return "casual"
    case .newFriends: return "friendship"
    case .stillFiguringOut: return "not_sure"
    }
  }
}

extension Set where Element == RelationshipGoal {
  var apiLookingFor: String {
    if contains(.longTerm) || contains(.longTermOpenToShort) { return "relationship" }
    if contains(.casual) { return "casual" }
    if contains(.newFriends) { return "friendship" }
    return "not_sure"
  }
}

extension Interest {
  static func fromApi(_ raw: [String]) -> Set<Interest> {
    Set(raw.compactMap { value in
      Interest(rawValue: value)
        ?? Interest.allCases.first { $0.rawValue.caseInsensitiveCompare(value) == .orderedSame }
        ?? Interest.allCases.first { $0.localizedName.caseInsensitiveCompare(value) == .orderedSame }
    })
  }
}
