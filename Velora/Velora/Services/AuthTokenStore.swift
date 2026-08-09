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
}
