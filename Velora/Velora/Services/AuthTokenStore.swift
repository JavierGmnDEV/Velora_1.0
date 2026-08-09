import Foundation

/// Persistencia de tokens JWT del backend.
enum AuthTokenStore {
  private static let defaults = UserDefaults.standard

  private enum Keys {
    static let accessToken = "velora.accessToken"
    static let refreshToken = "velora.refreshToken"
    static let backendUserId = "velora.backendUserId"
    static let deviceId = "velora.deviceId"
  }

  static func save(accessToken: String, refreshToken: String, userId: String) {
    defaults.set(accessToken, forKey: Keys.accessToken)
    defaults.set(refreshToken, forKey: Keys.refreshToken)
    defaults.set(userId, forKey: Keys.backendUserId)
  }

  static func clear() {
    defaults.removeObject(forKey: Keys.accessToken)
    defaults.removeObject(forKey: Keys.refreshToken)
    defaults.removeObject(forKey: Keys.backendUserId)
  }

  static var accessToken: String? { defaults.string(forKey: Keys.accessToken) }
  static var refreshToken: String? { defaults.string(forKey: Keys.refreshToken) }
  static var backendUserId: String? { defaults.string(forKey: Keys.backendUserId) }

  static var stableDeviceId: String {
    if let existing = defaults.string(forKey: Keys.deviceId), !existing.isEmpty {
      return existing
    }
    let id = UUID().uuidString
    defaults.set(id, forKey: Keys.deviceId)
    return id
  }

  /// `exp` del JWT de acceso, si se puede leer (sin verificar firma).
  static var accessTokenExpiry: Date? {
    guard let token = accessToken else { return nil }
    let parts = token.split(separator: ".")
    guard parts.count >= 2,
          let payloadData = base64URLDecode(String(parts[1])),
          let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
          let exp = json["exp"] as? TimeInterval
    else { return nil }
    return Date(timeIntervalSince1970: exp)
  }

  /// Renovar un poco antes de que caduque (margen 90s).
  static var shouldRefreshAccessToken: Bool {
    guard refreshToken != nil else { return false }
    guard let exp = accessTokenExpiry else {
      return accessToken == nil
    }
    return exp.timeIntervalSinceNow < 90
  }

  private static func base64URLDecode(_ value: String) -> Data? {
    var base64 = value
      .replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    let pad = 4 - base64.count % 4
    if pad < 4 { base64 += String(repeating: "=", count: pad) }
    return Data(base64Encoded: base64)
  }
}
