//
//  VELORAApp.swift
//  VELORA
//
//  App entry point.
//
//  SETUP
//  • Bundle ID: com.velora.dating (PRODUCT_BUNDLE_IDENTIFIER)
//  • IAP non-consumable: com.velora.dating.lifetime
//  • Capabilities: Sign in with Apple, Push Notifications, In-App Purchase
//  • API base: `VeloraConfig.apiEndpoint` (único sitio)
//

import SwiftUI

extension Notification.Name {
    static let veloraDeepLink = Notification.Name("velora.deepLink")
}

@main
struct VELORAApp: App {
    @UIApplicationDelegateAdaptor(VeloraAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    NotificationCenter.default.post(name: .veloraDeepLink, object: url)
                }
        }
    }
}
