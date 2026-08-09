import Foundation

/// Configuración global de VELORA 1.0 (API remota + precios).
enum VeloraConfig {
  // MARK: - API

  /// Misma IP pública que la app Velora original (`Velora/Services/VeloraConfig.swift`).
  /// Cuando cambie: `curl -4 ifconfig.me` en el server y actualiza solo este valor.
  static let serverIP = "73.245.91.155"

  /// Bundle / App ID de producción (Apple Sign-In, APNs, IAP).
  static let bundleID = "com.velora.dating"

  /// Cuenta QA fija (seed `scripts/seed-test-users.py`).
  static let testerDeviceId = "velora-tester-javier"
  static let testerEmail = "javier@velora.test"

  /// HTTP vía NPM (:80) en el Ubuntu. App Store requiere HTTPS con dominio.
  static var apiBaseURL: URL {
    precondition(!serverIP.isEmpty, "Pon la IP pública del server en VeloraConfig.serverIP")
    return URL(string: "http://\(serverIP)")!
  }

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
