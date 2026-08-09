//
//  PurchaseService.swift
//  VELORA
//
//  Access model: server-side trial (30 days) + one-time lifetime IAP.
//  Source of truth: GET /v1/billing/entitlement (+ verify after StoreKit purchase).
//
//  App Store Connect product:
//      Type: Non-Consumable
//      Product ID: com.velora.dating.lifetime
//

import Foundation
import StoreKit

nonisolated struct AccessConfiguration: Codable, Sendable {
    var trialDays: Int = 30
    var lifetimeProductID: String = "com.velora.dating.lifetime"
    var fallbackPriceLabel: String = "$9.99"

    static let `default` = AccessConfiguration(
        trialDays: VeloraConfig.trialDurationDays,
        lifetimeProductID: VeloraConfig.lifetimeProductID,
        fallbackPriceLabel: VeloraConfig.lifetimePriceFallback
    )
}

nonisolated enum AccessState: Equatable, Sendable {
    case trial(daysRemaining: Int)
    case trialExpired
    case lifetime
    case none

    var hasFullAccess: Bool {
        switch self {
        case .trial, .lifetime: true
        case .trialExpired, .none: false
        }
    }
}

@Observable
final class PurchaseService {
    let configuration: AccessConfiguration

    private(set) var product: Product?
    private(set) var isPurchasing: Bool = false
    private(set) var isRefreshingEntitlement: Bool = false
    private(set) var lastError: String?
    /// Last known server entitlement (nil until first successful fetch).
    private(set) var serverHasAccess: Bool?
    private(set) var serverAccessType: String?
    private(set) var serverTrialDaysRemaining: Int?

    private var updatesTask: Task<Void, Never>?

    init(configuration: AccessConfiguration = .default) {
        self.configuration = configuration
        listenForTransactions()
    }

    deinit { updatesTask?.cancel() }

    var accessState: AccessState {
        if let type = serverAccessType?.lowercased() {
            switch type {
            case "lifetime":
                return .lifetime
            case "trial":
                let days = serverTrialDaysRemaining ?? configuration.trialDays
                return days > 0 ? .trial(daysRemaining: days) : .trialExpired
            default:
                break
            }
        }
        if serverHasAccess == true {
            let days = serverTrialDaysRemaining ?? configuration.trialDays
            return .trial(daysRemaining: max(days, 1))
        }
        if serverHasAccess == false {
            return .trialExpired
        }
        // Antes del primer sync: no bloquear onboarding; el gate espera refresh.
        return .trial(daysRemaining: configuration.trialDays)
    }

    var priceLabel: String { product?.displayPrice ?? configuration.fallbackPriceLabel }

    // MARK: Server entitlement

    /// Sync access with the API. Starts trial once if the user has no entitlement yet.
    func syncEntitlementWithBackend(startTrialIfNeeded: Bool = true) async {
        guard AuthTokenStore.accessToken != nil else {
            serverHasAccess = nil
            serverAccessType = nil
            serverTrialDaysRemaining = nil
            return
        }
        isRefreshingEntitlement = true
        defer { isRefreshingEntitlement = false }
        do {
            var ent = try await VeloraApiClient.fetchEntitlement()
            if startTrialIfNeeded, !ent.hasAccess {
                do {
                    ent = try await VeloraApiClient.startTrial()
                } catch {
                    // Trial already used or other — re-fetch current state.
                    ent = try await VeloraApiClient.fetchEntitlement()
                }
            }
            apply(ent)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func clearServerEntitlementCache() {
        serverHasAccess = nil
        serverAccessType = nil
        serverTrialDaysRemaining = nil
    }

    /// Fire-and-forget wrapper for call sites that cannot await.
    func startTrialIfNeeded() {
        Task { await syncEntitlementWithBackend(startTrialIfNeeded: true) }
    }

    private func apply(_ ent: VeloraApiClient.EntitlementDTO) {
        serverHasAccess = ent.hasAccess
        serverAccessType = ent.accessType
        serverTrialDaysRemaining = ent.trialDaysRemaining
    }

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
                let jws = verification.jwsRepresentation
                guard case .verified(let transaction) = verification else {
                    lastError = T("This purchase could not be verified.", "No se pudo verificar esta compra.")
                    return false
                }
                do {
                    let ent = try await VeloraApiClient.verifyAppStoreTransaction(signedTransaction: jws)
                    apply(ent)
                    await transaction.finish()
                    lastError = nil
                    return ent.hasAccess
                } catch {
                    lastError = error.localizedDescription
                    await transaction.finish()
                    return false
                }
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
        var verified = false
        for await entitlement in Transaction.currentEntitlements {
            let jws = entitlement.jwsRepresentation
            guard case .verified(let transaction) = entitlement else { continue }
            guard transaction.productID == configuration.lifetimeProductID else { continue }
            do {
                let ent = try await VeloraApiClient.verifyAppStoreTransaction(signedTransaction: jws)
                apply(ent)
                verified = ent.hasAccess
            } catch {
                lastError = error.localizedDescription
            }
        }
        await syncEntitlementWithBackend(startTrialIfNeeded: false)
        if !(serverHasAccess ?? false), !verified {
            lastError = T("No previous purchase was found for this Apple Account.",
                          "No se encontró ninguna compra previa con esta cuenta de Apple.")
        }
    }

    func refreshEntitlements() async {
        await syncEntitlementWithBackend(startTrialIfNeeded: false)
        for await entitlement in Transaction.currentEntitlements {
            let jws = entitlement.jwsRepresentation
            guard case .verified(let transaction) = entitlement else { continue }
            if transaction.productID == configuration.lifetimeProductID {
                _ = try? await VeloraApiClient.verifyAppStoreTransaction(signedTransaction: jws)
            }
        }
        await syncEntitlementWithBackend(startTrialIfNeeded: false)
    }

    private func listenForTransactions() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                let jws = update.jwsRepresentation
                guard case .verified(let transaction) = update else { continue }
                guard let self else { return }
                if transaction.productID == self.configuration.lifetimeProductID {
                    if let ent = try? await VeloraApiClient.verifyAppStoreTransaction(signedTransaction: jws) {
                        self.apply(ent)
                    }
                }
                await transaction.finish()
            }
        }
    }
}
