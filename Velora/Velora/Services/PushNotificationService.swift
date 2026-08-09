import Foundation
import UIKit
import UserNotifications

/// Registers the APNs device token with the Velora API after login.
enum PushNotificationService {
  private static let defaults = UserDefaults.standard
  private static let tokenKey = "velora.apnsDeviceToken"

  static var storedToken: String? {
    defaults.string(forKey: tokenKey)
  }

  static func saveToken(_ hex: String) {
    defaults.set(hex, forKey: tokenKey)
  }

  static func clearStoredToken() {
    defaults.removeObject(forKey: tokenKey)
  }

  static func requestAuthorizationAndRegister() {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
      guard granted else { return }
      DispatchQueue.main.async {
        UIApplication.shared.registerForRemoteNotifications()
      }
    }
  }

  static func registerWithBackendIfPossible() {
    guard let token = storedToken, !token.isEmpty,
          AuthTokenStore.accessToken != nil
    else { return }
    Task {
      try? await VeloraApiClient.registerPushToken(token, environment: VeloraConfig.pushEnvironment)
    }
  }

  static func unregisterFromBackend() {
    guard let token = storedToken, !token.isEmpty else { return }
    Task {
      try? await VeloraApiClient.unregisterPushToken(token)
      clearStoredToken()
    }
  }

  static func hexToken(from deviceToken: Data) -> String {
    deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
  }
}

final class VeloraAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return true
  }

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let hex = PushNotificationService.hexToken(from: deviceToken)
    PushNotificationService.saveToken(hex)
    PushNotificationService.registerWithBackendIfPossible()
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    print("[VELORA.push] registration failed: \(error.localizedDescription)")
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound, .badge])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let userInfo = response.notification.request.content.userInfo
    if let link = userInfo["deep_link"] as? String,
       let url = URL(string: link) {
      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
      }
    }
    completionHandler()
  }
}
