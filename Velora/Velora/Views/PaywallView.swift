//
//  PaywallView.swift
//  VELORA
//
//  15-day trial, then a one-time purchase. Explicitly not a subscription.
//

import SwiftUI

struct PaywallView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    /// When true the paywall is a hard gate (trial finished) and cannot be
    /// dismissed without buying or restoring.
    var isBlocking: Bool = false

    @State private var purchased: Bool = false

    private var purchases: PurchaseService { state.purchases }

    var body: some View {
        ZStack {
            VeloraBackdrop(animated: true)

            ScrollView {
                VStack(spacing: 24) {
                    VeloraMark()
                        .frame(width: 130, height: 72)
                        .padding(.top, 40)

                    VStack(spacing: 8) {
                        Text(headline)
                            .font(Velora.display(32))
                            .foregroundStyle(Velora.textPrimary)
                            .multilineTextAlignment(.center)
                        Text(subheadline)
                            .font(Velora.label(14, .regular))
                            .foregroundStyle(Velora.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)

                    priceCard

                    VStack(alignment: .leading, spacing: 14) {
                        benefit("infinity", T("Lifetime access, one single payment",
                                              "Acceso de por vida con un solo pago"))
                        benefit("checkmark.shield", T("Verified profiles and strict filters",
                                                      "Perfiles verificados y filtros estrictos"))
                        benefit("bubble.left.and.text.bubble.right",
                                T("Five opening messages — no spam, ever",
                                  "Cinco mensajes iniciales: nunca spam"))
                        benefit("sparkles", T("Explainable compatibility, zodiac optional",
                                              "Compatibilidad explicable, zodiaco opcional"))
                        benefit("hand.raised", T("No ads, no reselling of your data",
                                                 "Sin anuncios, sin venta de tus datos"))
                    }
                    .padding(.horizontal, 30)

                    if let error = purchases.lastError {
                        MessageBanner(text: error, tone: .error)
                            .padding(.horizontal, 24)
                    }

                    VStack(spacing: 12) {
                        Button {
                            Task {
                                purchased = await purchases.purchaseLifetime()
                                if purchased { dismiss() }
                            }
                        } label: {
                            if purchases.isPurchasing {
                                ProgressView().tint(Velora.inkDeep)
                            } else {
                                Text(T("Unlock forever · \(purchases.priceLabel)",
                                       "Desbloquear para siempre · \(purchases.priceLabel)"))
                            }
                        }
                        .buttonStyle(GoldButtonStyle())
                        .disabled(purchases.isPurchasing)

                        Button(T("Restore purchase", "Restaurar compra")) {
                            Task {
                                await purchases.restorePurchases()
                                if purchases.accessState.hasFullAccess { dismiss() }
                            }
                        }
                        .buttonStyle(QuietButtonStyle())

                        if !isBlocking {
                            Button(T("Continue with my free trial", "Seguir con mi prueba gratuita")) {
                                dismiss()
                            }
                            .buttonStyle(QuietButtonStyle())
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 6)

                    Text(T("One-time purchase. This is not a subscription, nothing renews and nothing is charged again. Your profile is never deleted if you don't purchase.",
                           "Compra única. No es una suscripción, no se renueva ni se vuelve a cobrar. Tu perfil nunca se elimina si no compras."))
                        .font(Velora.label(11, .regular))
                        .foregroundStyle(Velora.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                        .padding(.bottom, 40)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(isBlocking)
        .task { await purchases.loadProducts() }
    }

    private var headline: String {
        switch purchases.accessState {
        case .lifetime: T("You own VELORA", "VELORA es tuya")
        case .trialExpired, .none: T("Your free trial has ended", "Tu prueba gratuita terminó")
        case .trial: T("Keep VELORA forever", "Conserva VELORA para siempre")
        }
    }

    private var subheadline: String {
        switch purchases.accessState {
        case .lifetime:
            T("Lifetime access is active. Thank you.", "El acceso de por vida está activo. Gracias.")
        case .trialExpired, .none:
            T("Unlock lifetime access with a single payment. Your profile, matches and conversations are waiting exactly where you left them.",
              "Desbloquea el acceso de por vida con un solo pago. Tu perfil, tus matches y tus conversaciones te esperan tal como los dejaste.")
        case .trial(let days):
            T("\(days) days left in your free trial. Buy once, use it for life.",
              "Te quedan \(days) días de prueba gratuita. Paga una vez, úsala de por vida.")
        }
    }

    private var priceCard: some View {
        VeloraCard(padding: 22) {
            VStack(spacing: 8) {
                Text(purchases.priceLabel)
                    .font(Velora.display(46, .medium))
                    .foregroundStyle(Velora.goldSheen)
                Text(T("once — forever", "una vez, para siempre"))
                    .font(Velora.label(14, .medium))
                    .foregroundStyle(Velora.textSecondary)
                Text(T("after your \(purchases.configuration.trialDays)-day free trial",
                       "después de tu prueba gratuita de \(purchases.configuration.trialDays) días"))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 24)
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(Velora.gold)
                .frame(width: 24)
            Text(text)
                .font(Velora.label(14, .regular))
                .foregroundStyle(Velora.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

