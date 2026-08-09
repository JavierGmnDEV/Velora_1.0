//
//  WelcomeView.swift
//  VELORA
//
//  First screen: brand moment, language choice and the legal gate.
//

import SwiftUI

struct WelcomeView: View {
    @Environment(AppState.self) private var state
    @Bindable private var language = LanguageStore.shared

    @State private var showAuth: Bool = false
    @State private var authMode: AuthView.Mode = .signUp
    @State private var showLegal: Bool = false
    @State private var legalDocument: LegalDocument = .terms
    @State private var acceptedLegal: Bool = false
    @State private var revealed: Bool = false

    var body: some View {
        ZStack {
            VeloraBackdrop(animated: true)

            VStack(spacing: 0) {
                Spacer(minLength: 40)

                VeloraMark()
                    .frame(width: 168, height: 92)
                    .opacity(revealed ? 1 : 0)
                    .scaleEffect(revealed ? 1 : 0.85)

                Text("VELORA")
                    .font(Velora.display(46, .regular))
                    .tracking(10)
                    .foregroundStyle(Velora.goldSheen)
                    .padding(.top, 22)
                    .opacity(revealed ? 1 : 0)
                    .offset(y: revealed ? 0 : 12)

                Text("Amor Infinito")
                    .font(Velora.label(14, .medium))
                    .tracking(3)
                    .foregroundStyle(Velora.ember.opacity(0.95))
                    .padding(.top, 6)
                    .opacity(revealed ? 1 : 0)

                Text(T("Fewer profiles. Better reasons.",
                       "Menos perfiles. Mejores razones."))
                    .font(Velora.display(17, .light))
                    .italic()
                    .foregroundStyle(Velora.textSecondary)
                    .padding(.top, 10)
                    .opacity(revealed ? 1 : 0)

                Spacer()

                languagePicker
                    .opacity(revealed ? 1 : 0)

                legalConsent
                    .padding(.top, 18)
                    .opacity(revealed ? 1 : 0)

                VStack(spacing: 12) {
                    #if DEBUG
                    Button(T("Create account", "Crear cuenta")) {
                        authMode = .signUp
                        showAuth = true
                    }
                    .buttonStyle(GoldButtonStyle())
                    .disabled(!acceptedLegal)
                    .opacity(acceptedLegal ? 1 : 0.45)

                    Button(T("I already have an account", "Ya tengo una cuenta")) {
                        authMode = .signIn
                        showAuth = true
                    }
                    .buttonStyle(GoldButtonStyle(filled: false))
                    .disabled(!acceptedLegal)
                    .opacity(acceptedLegal ? 1 : 0.45)
                    #else
                    Button(T("Continue with Apple", "Continuar con Apple")) {
                        authMode = .signIn
                        showAuth = true
                    }
                    .buttonStyle(GoldButtonStyle())
                    .disabled(!acceptedLegal)
                    .opacity(acceptedLegal ? 1 : 0.45)
                    #endif
                }
                .padding(.top, 20)
                .opacity(revealed ? 1 : 0)

                Text(T("18+ only · One-time payment, never a subscription",
                       "Solo mayores de 18 · Pago único, nunca suscripción"))
                    .font(Velora.label(12, .regular))
                    .foregroundStyle(Velora.textMuted)
                    .padding(.top, 18)
                    .padding(.bottom, 12)
            }
            .padding(.horizontal, 28)
        }
        .onAppear {
            acceptedLegal = state.hasAcceptedLegal
            withAnimation(.easeOut(duration: 0.9)) { revealed = true }
        }
        .sheet(isPresented: $showAuth) {
            AuthView(mode: authMode)
        }
        .sheet(isPresented: $showLegal) {
            LegalView(document: legalDocument)
        }
    }

    private var languagePicker: some View {
        VStack(spacing: 10) {
            SectionEyebrow(text: T("Language", "Idioma"))
            HStack(spacing: 10) {
                ForEach(AppLanguage.allCases, id: \.self) { option in
                    SelectablePill(
                        title: "\(option.flagSymbol)  \(option.nativeName)",
                        isSelected: language.current == option
                    ) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            language.current = option
                        }
                    }
                }
            }
        }
    }

    private var legalConsent: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    acceptedLegal.toggle()
                    state.hasAcceptedLegal = acceptedLegal
                }
            } label: {
                Image(systemName: acceptedLegal ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(acceptedLegal ? Velora.gold : Velora.textMuted)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Accept terms", "Aceptar términos"))

            VStack(alignment: .leading, spacing: 6) {
                Text(T("I am 18 or older and I accept the",
                       "Tengo 18 años o más y acepto los"))
                    .font(Velora.label(13, .regular))
                    .foregroundStyle(Velora.textSecondary)
                HStack(spacing: 12) {
                    Button(T("Terms of Service", "Términos del servicio")) {
                        legalDocument = .terms
                        showLegal = true
                    }
                    Button(T("Privacy Policy", "Política de privacidad")) {
                        legalDocument = .privacy
                        showLegal = true
                    }
                }
                .font(Velora.label(13, .semibold))
                .foregroundStyle(Velora.gold)
            }
        }
    }
}

/// The VELORA mark: heart woven with infinity — brand lockup from the logo.
struct VeloraMark: View {
    @State private var shimmer: Bool = false

    var body: some View {
        Image("VeloraMark")
            .resizable()
            .scaledToFit()
            .shadow(color: Velora.ember.opacity(shimmer ? 0.45 : 0.2), radius: shimmer ? 18 : 10, y: 4)
            .onAppear {
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                    shimmer = true
                }
            }
    }
}
