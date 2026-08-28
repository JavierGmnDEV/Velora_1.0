import Foundation

/// Configuración global de VELORA 1.0 (API remota + precios).
enum VeloraConfig {
  // MARK: - API (único sitio para cambiar el backend)

  /// Base del API. Cambia **solo esto** cuando pases a dominio HTTPS en Review.
  /// Ejemplos:
  /// - Local Mac/Simulator: `http://127.0.0.1:8080`
  /// - iPhone en LAN: `http://192.168.x.x:8080` (IP del Mac)
  /// - Producción: `https://api.tudominio.com`
  static let apiEndpoint = "http://127.0.0.1:8080"

  static var apiBaseURL: URL {
    guard let url = URL(string: apiEndpoint) else {
      preconditionFailure("VeloraConfig.apiEndpoint inválido: \(apiEndpoint)")
    }
    return url
  }

  /// WebSocket realtime (`/v1/ws?token=…`). Deriva de `apiEndpoint` (ws/wss).
  static var webSocketBaseURL: URL? {
    guard var components = URLComponents(url: apiBaseURL, resolvingAgainstBaseURL: false) else {
      return nil
    }
    components.scheme = apiBaseURL.scheme == "https" ? "wss" : "ws"
    components.path = "/v1/ws"
    components.query = nil
    return components.url
  }

  /// Bundle / App ID de producción (Apple Sign-In, APNs, IAP).
  static let bundleID = "com.velora.dating"

  /// Cuenta QA fija (seed `scripts/seed-test-users.py`) — solo flujos DEBUG.
  static let testerDeviceId = "velora-tester-javier"
  static let testerEmail = "javier@velora.test"

  /// Non-consumable en App Store Connect (debe coincidir con el backend).
  static let lifetimeProductID = "com.velora.dating.lifetime"
  static let trialDurationDays = 30
  static let lifetimePriceFallback = "$9.99"
  static let privacyPolicyURL = URL(string: "https://velora.app/privacy")!
  static let termsOfServiceURL = URL(string: "https://velora.app/terms")!
  static let supportEmail = "support@velora.app"
  static let minimumAge = 18

  /// Entorno APNs que registra el cliente.
  static var pushEnvironment: String {
    #if DEBUG
    return "sandbox"
    #else
    return "production"
    #endif
  }
}
