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
//  • Production API should be HTTPS; QA may use HTTP IP (ATS exceptions in Info.plist)
//

import SwiftUI

@main
struct VELORAApp: App {
    @UIApplicationDelegateAdaptor(VeloraAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    // Deep links from push payloads (velora://match/…, velora://conversation/…)
                    _ = url
                }
        }
    }
}
