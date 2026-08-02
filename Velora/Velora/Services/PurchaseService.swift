//
//  PurchaseService.swift
//  VELORA
//
//  Access model: 30-day free trial, then a ONE-TIME non-consumable purchase
//  ($9.99 by default) that unlocks VELORA for life. This is not a subscription.
//
//  The price and the trial length are configuration, not hard-coded logic:
//  • Price comes from StoreKit (`product.displayPrice`) so it can be changed in
//    App Store Connect without an app update.
//  • Trial length comes from `AccessConfiguration`, which a backend remote
//    config can override at launch.
//
//  StoreKit product to create in App Store Connect:
//      Type: Non-Consumable
//      Product ID: com.velora.app.lifetime
//

import Foundation
import StoreKit

nonisolated struct AccessConfiguration: Codable, Sendable {
    var trialDays: Int = 30
    var lifetimeProductID: String = "com.velora.app.lifetime"
    /// Shown while StoreKit products are unavailable (e.g. before ASC setup).
    var fallbackPriceLabel: String = "$9.99"

    static let `default` = AccessConfiguration()
}

nonisolated enum AccessState: Equatable, Sendable {
    case trial(daysRemaining: Int)
    case trialExpired
    case lifetime

    var hasFullAccess: Bool {
        switch self {
        case .trial, .lifetime: true
        case .trialExpired: false
        }
    }
}

@Observable
final class PurchaseService {
    private static let trialStartKey = "velora.trialStartedAt"
    private static let entitlementKey = "velora.lifetimeUnlocked"

    let configuration: AccessConfiguration

    private(set) var product: Product?
    private(set) var isPurchasing: Bool = false
    private(set) var lastError: String?
    private(set) var lifetimeUnlocked: Bool

    private var updatesTask: Task<Void, Never>?

    init(configuration: AccessConfiguration = .default) {
        self.configuration = configuration
        self.lifetimeUnlocked = UserDefaults.standard.bool(forKey: Self.entitlementKey)
        listenForTransactions()
    }

    deinit { updatesTask?.cancel() }

    // MARK: Trial

    /// Starts the trial clock once, at first launch after sign-up.
    func startTrialIfNeeded() {
        guard UserDefaults.standard.object(forKey: Self.trialStartKey) == nil else { return }
        UserDefaults.standard.set(ServerClock.shared.now.timeIntervalSince1970, forKey: Self.trialStartKey)
    }

    var trialStart: Date? {
        let raw = UserDefaults.standard.double(forKey: Self.trialStartKey)
        return raw > 0 ? Date(timeIntervalSince1970: raw) : nil
    }

    var accessState: AccessState {
        if lifetimeUnlocked { return .lifetime }
        guard let start = trialStart else { return .trial(daysRemaining: configuration.trialDays) }
        let elapsed = ServerClock.shared.now.timeIntervalSince(start)
        let remaining = configuration.trialDays - Int(elapsed / 86_400)
        return remaining > 0 ? .trial(daysRemaining: remaining) : .trialExpired
    }

    var priceLabel: String { product?.displayPrice ?? configuration.fallbackPriceLabel }

    // MARK: StoreKit

    func loadProducts() async {
        do {
            let products = try await Product.products(for: [configuration.lifetimeProductID])
            product = products.first
            if product == nil {
                lastError = T("The purchase isn't configured yet in App Store Connect.",
                              "La compra aún no está configurada en App Store Connect.")
            }
        } catch {
            lastError = T("Couldn't reach the App Store. Check your connection.",
                          "No se pudo contactar con la App Store. Revisa tu conexión.")
        }
    }

    @discardableResult
    func purchaseLifetime() async -> Bool {
        guard let product else {
            lastError = T("The purchase isn't available right now.", "La compra no está disponible ahora mismo.")
            return false
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    lastError = T("This purchase could not be verified.", "No se pudo verificar esta compra.")
                    return false
                }
                await transaction.finish()
                unlock()
                return true
            case .userCancelled:
                return false
            case .pending:
                lastError = T("Your purchase is pending approval.", "Tu compra está pendiente de aprobación.")
                return false
            @unknown default:
                return false
            }
        } catch {
            lastError = T("The purchase couldn't be completed.", "No se pudo completar la compra.")
            return false
        }
    }

    func restorePurchases() async {
        isPurchasing = true
        defer { isPurchasing = false }
        try? await AppStore.sync()
        await refreshEntitlements()
        if !lifetimeUnlocked {
            lastError = T("No previous purchase was found for this Apple Account.",
                          "No se encontró ninguna compra previa con esta cuenta de Apple.")
        }
    }

    func refreshEntitlements() async {
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement else { continue }
            if transaction.productID == configuration.lifetimeProductID { unlock() }
        }
    }

    private func listenForTransactions() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                guard let self else { return }
                if transaction.productID == self.configuration.lifetimeProductID {
                    self.unlock()
                }
                await transaction.finish()
            }
        }
    }

    private func unlock() {
        lifetimeUnlocked = true
        lastError = nil
        UserDefaults.standard.set(true, forKey: Self.entitlementKey)
    }
}

