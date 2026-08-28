import Foundation

/// Feature flags for Velora 1.0. Flip these when a capability is ready for production.
enum VeloraFeatureFlags {
  /// Live selfie vs profile-photo check (Vision on-device).
  /// On for QA; server-side verification badge still pending.
  /// See `PENDIENTE_VERIFICACION_SELFIE.md`.
  static let selfieVerificationEnabled = true
}
