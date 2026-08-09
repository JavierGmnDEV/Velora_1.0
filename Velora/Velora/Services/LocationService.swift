import CoreLocation
import Foundation

/// One-shot “when in use” location for discovery. Exact coords go only to the API;
/// the UI shows a coarse city label from reverse geocoding.
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
  static let shared = LocationService()

  struct Fix: Sendable {
    var latitude: Double
    var longitude: Double
    var accuracyM: Double
    var cityLabel: String?
  }

  enum LocationError: LocalizedError {
    case denied
    case unavailable
    case timedOut

    var errorDescription: String? {
      switch self {
      case .denied:
        T("Location permission was denied. Enter your city manually.",
          "Se denegó el permiso de ubicación. Escribe tu ciudad manualmente.")
      case .unavailable:
        T("Could not determine your location.",
          "No se pudo determinar tu ubicación.")
      case .timedOut:
        T("Location request timed out.",
          "La solicitud de ubicación agotó el tiempo.")
      }
    }
  }

  private let manager = CLLocationManager()
  private var continuation: CheckedContinuation<Fix, Error>?
  private var geocoder = CLGeocoder()

  /// Last successful fix (used when finishing onboarding).
  private(set) var lastFix: Fix?

  private override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
  }

  var authorizationStatus: CLAuthorizationStatus {
    manager.authorizationStatus
  }

  var isAuthorized: Bool {
    switch authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse: true
    default: false
    }
  }

  func requestOneShot(timeoutSeconds: TimeInterval = 20) async throws -> Fix {
    if continuation != nil {
      throw LocationError.unavailable
    }

    switch authorizationStatus {
    case .notDetermined:
      manager.requestWhenInUseAuthorization()
      // Wait briefly for the permission dialog result via delegate.
      try await Task.sleep(nanoseconds: 400_000_000)
      if !isAuthorized && authorizationStatus != .notDetermined {
        throw LocationError.denied
      }
      if authorizationStatus == .notDetermined {
        // Still pending — wait for didChangeAuthorization via a short poll.
        for _ in 0..<40 {
          try await Task.sleep(nanoseconds: 250_000_000)
          if isAuthorized { break }
          if authorizationStatus == .denied || authorizationStatus == .restricted {
            throw LocationError.denied
          }
        }
        guard isAuthorized else { throw LocationError.denied }
      }
    case .denied, .restricted:
      throw LocationError.denied
    case .authorizedAlways, .authorizedWhenInUse:
      break
    @unknown default:
      throw LocationError.unavailable
    }

    return try await withCheckedThrowingContinuation { continuation in
      self.continuation = continuation
      manager.requestLocation()
      Task { @MainActor in
        try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
        if let pending = self.continuation {
          self.continuation = nil
          pending.resume(throwing: LocationError.timedOut)
        }
      }
    }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let location = locations.last else { return }
    Task { @MainActor in
      guard let continuation else { return }
      self.continuation = nil
      let city = await reverseGeocodeCity(for: location)
      let fix = Fix(
        latitude: location.coordinate.latitude,
        longitude: location.coordinate.longitude,
        accuracyM: max(location.horizontalAccuracy, 0),
        cityLabel: city
      )
      lastFix = fix
      continuation.resume(returning: fix)
    }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    Task { @MainActor in
      guard let continuation else { return }
      self.continuation = nil
      let auth = manager.authorizationStatus
      if auth == .denied || auth == .restricted {
        continuation.resume(throwing: LocationError.denied)
      } else {
        continuation.resume(throwing: LocationError.unavailable)
      }
    }
  }

  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    // Permission prompt result is polled in requestOneShot.
  }

  private func reverseGeocodeCity(for location: CLLocation) async -> String? {
    await withCheckedContinuation { continuation in
      geocoder.reverseGeocodeLocation(location) { placemarks, _ in
        let place = placemarks?.first
        let label = place?.locality ?? place?.subAdministrativeArea ?? place?.administrativeArea
        continuation.resume(returning: label)
      }
    }
  }
}
