//
//  AuthView.swift
//  VELORA
//
//  Sign up, sign in, account recovery and Sign in with Apple.
//

import AuthenticationServices
import SwiftUI

struct AuthView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case signUp, signIn, recover
        var id: String { rawValue }

        var title: String {
            switch self {
            case .signUp: T("Create your account", "Crea tu cuenta")
            case .signIn: T("Welcome back", "Bienvenido de nuevo")
            case .recover: T("Recover your account", "Recupera tu cuenta")
            }
        }

        var actionTitle: String {
            switch self {
            case .signUp: T("Create account", "Crear cuenta")
            case .signIn: T("Sign in", "Iniciar sesión")
            case .recover: T("Send recovery link", "Enviar enlace de recuperación")
            }
        }
    }

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State var mode: Mode
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var errorMessage: String?
    @State private var infoMessage: String?
    @State private var isSubmitting: Bool = false

    var body: some View {
        ZStack {
            VeloraBackdrop()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header

                    VStack(spacing: 12) {
                        VeloraField(
                            title: T("Email", "Correo electrónico"),
                            text: $email,
                            symbol: "envelope",
                            keyboard: .emailAddress,
                            contentType: .emailAddress
                        )
                        if mode != .recover {
                            VeloraField(
                                title: T("Password", "Contraseña"),
                                text: $password,
                                symbol: "lock",
                                isSecure: true,
                                contentType: mode == .signUp ? .newPassword : .password
                            )
                        }
                    }

                    if mode == .signUp {
                        Text(T("At least 8 characters and one number. VELORA never stores your password in plain text.",
                               "Al menos 8 caracteres y un número. VELORA nunca guarda tu contraseña en texto plano."))
                            .font(Velora.label(12, .regular))
                            .foregroundStyle(Velora.textMuted)
                    }

                    if let errorMessage {
                        MessageBanner(text: errorMessage, tone: .error)
                    }
                    if let infoMessage {
                        MessageBanner(text: infoMessage, tone: .info)
                    }

                    Button {
                        submit()
                    } label: {
                        if isSubmitting || state.isAuthenticating {
                            ProgressView().tint(Velora.inkDeep)
                                .frame(maxWidth: .infinity, minHeight: 54)
                        } else {
                            Text(mode.actionTitle)
                        }
                    }
                    .buttonStyle(GoldButtonStyle())
                    .disabled(isSubmitting || state.isAuthenticating)

                    if mode != .recover {
                        dividerRow

                        SignInWithAppleButton(.continue) { request in
                            request.requestedScopes = [.fullName, .email]
                        } onCompletion: { result in
                            handleApple(result)
                        }
                        .signInWithAppleButtonStyle(.white)
                        .frame(height: 54)
                        .clipShape(Capsule())

                        #if targetEnvironment(simulator)
                        Button(T("Continue with Apple (simulator)", "Continuar con Apple (simulador)")) {
                            finishAppleFallback()
                        }
                        .buttonStyle(GoldButtonStyle(filled: false))
                        #endif

                        #if DEBUG
                        Button {
                            Task {
                                await state.signInAsTesterJavier()
                                if state.authError == nil { dismiss() }
                                else { errorMessage = state.authError }
                            }
                        } label: {
                            if state.isAuthenticating {
                                ProgressView().tint(Velora.gold)
                            } else {
                                Text("Entrar como Javier (backend)")
                            }
                        }
                        .buttonStyle(GoldButtonStyle(filled: false))
                        .disabled(state.isAuthenticating)

                        Button {
                            Task {
                                await state.signInWithDevBackend()
                                if state.authError == nil { dismiss() }
                                else { errorMessage = state.authError }
                            }
                        } label: {
                            Text(T("Continue with backend", "Continuar con backend"))
                        }
                        .buttonStyle(QuietButtonStyle())
                        .disabled(state.isAuthenticating)
                        #endif
                    }

                    footerLinks
                }
                .padding(24)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .preferredColorScheme(.dark)
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Velora.textSecondary)
                    .padding(12)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
            .padding(18)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionEyebrow(text: "VELORA")
            Text(mode.title)
                .font(Velora.display(32))
                .foregroundStyle(Velora.textPrimary)
        }
        .padding(.top, 34)
    }

    private var dividerRow: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Velora.hairline.opacity(0.5)).frame(height: 1)
            Text(T("or", "o"))
                .font(Velora.label(12, .regular))
                .foregroundStyle(Velora.textMuted)
            Rectangle().fill(Velora.hairline.opacity(0.5)).frame(height: 1)
        }
    }

    private var footerLinks: some View {
        VStack(spacing: 12) {
            switch mode {
            case .signUp:
                Button(T("I already have an account", "Ya tengo una cuenta")) { switchTo(.signIn) }
            case .signIn:
                Button(T("I forgot my password", "Olvidé mi contraseña")) { switchTo(.recover) }
                Button(T("Create a new account", "Crear una cuenta nueva")) { switchTo(.signUp) }
            case .recover:
                Button(T("Back to sign in", "Volver a iniciar sesión")) { switchTo(.signIn) }
            }
        }
        .buttonStyle(QuietButtonStyle())
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private func switchTo(_ newMode: Mode) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            mode = newMode
            errorMessage = nil
            infoMessage = nil
        }
    }

    private func submit() {
        errorMessage = nil
        infoMessage = nil
        switch mode {
        case .signUp:
            Task {
                isSubmitting = true
                defer { isSubmitting = false }
                do {
                    try await state.registerWithEmail(email: email, password: password)
                    dismiss()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        case .signIn:
            Task {
                isSubmitting = true
                defer { isSubmitting = false }
                do {
                    try await state.signInWithEmail(email: email, password: password)
                    dismiss()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        case .recover:
            do {
                try state.auth.requestRecovery(email: email)
                infoMessage = T(
                    "If that email is registered, a recovery link is on its way.",
                    "Si ese correo está registrado, te enviaremos un enlace de recuperación."
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) {
        do {
            _ = try state.auth.completeAppleSignIn(result)
            state.purchases.startTrialIfNeeded()
            state.noteSessionChanged()
            SafetyLog.shared.record(.signIn, detail: "provider=apple")
            dismiss()
        } catch AuthError.cancelled {
            errorMessage = nil
        } catch {
            #if targetEnvironment(simulator)
            finishAppleFallback()
            #else
            errorMessage = error.localizedDescription
            #endif
        }
    }

    private func finishAppleFallback() {
        errorMessage = nil
        _ = state.auth.signInWithAppleFallback()
        state.purchases.startTrialIfNeeded()
        state.noteSessionChanged()
        SafetyLog.shared.record(.signIn, detail: "provider=apple-fallback")
        dismiss()
    }
}

// MARK: - Field

struct VeloraField: View {
    let title: String
    @Binding var text: String
    var symbol: String
    var isSecure: Bool = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType?

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(focused ? Velora.gold : Velora.textMuted)
                .frame(width: 20)

            Group {
                if isSecure {
                    SecureField("", text: $text, prompt: prompt)
                } else {
                    TextField("", text: $text, prompt: prompt)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .textContentType(contentType)
            .font(Velora.label(16, .regular))
            .foregroundStyle(Velora.textPrimary)
            .focused($focused)
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(focused ? Velora.gold.opacity(0.6) : Velora.hairline.opacity(0.5), lineWidth: 1)
                }
        }
        .animation(.easeOut(duration: 0.2), value: focused)
    }

    private var prompt: Text {
        Text(title).foregroundStyle(Velora.textMuted)
    }
}

// MARK: - Banner

struct MessageBanner: View {
    enum Tone { case error, info, success }

    let text: String
    var tone: Tone = .info

    private var color: Color {
        switch tone {
        case .error: Velora.ember
        case .info: Velora.gold
        case .success: Velora.jade
        }
    }

    private var symbol: String {
        switch tone {
        case .error: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
            Text(text)
                .font(Velora.label(13, .regular))
                .foregroundStyle(Velora.textPrimary.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color.opacity(0.12))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(color.opacity(0.3), lineWidth: 1)
                }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

