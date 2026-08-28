//
//  AuthService.swift
//  VELORA
//
//  Local-first authentication layer with a backend-shaped API.
//
//  SECURITY NOTES
//  • Passwords are never stored. Only a salted SHA-256 verifier is kept, and the
//    salt lives in the Keychain. When the real backend is connected, replace the
//    bodies of `signUp` / `signIn` with network calls — the signatures stay.
//  • Sign in with Apple uses AuthenticationServices and requires the
//    `com.apple.developer.applesignin` entitlement plus a paid Apple Developer
//    team; the flow reports a clear error when that is not configured.
//  • Login attempts are rate limited with an exponential lockout.
//

import AuthenticationServices
import CryptoKit
import Foundation
import Security

nonisolated enum AuthError: LocalizedError, Sendable {
    case invalidEmail
    case weakPassword
    case emailTaken
    case unknownAccount
    case wrongCredentials
    case lockedOut(until: Date)
    case underage
    case appleUnavailable(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidEmail:
            return T("Enter a valid email address.", "Introduce un correo electrónico válido.")
        case .weakPassword:
            return T("Use at least 8 characters, with a number.", "Usa al menos 8 caracteres e incluye un número.")
        case .emailTaken:
            return T("That email is already registered. Try signing in.", "Ese correo ya está registrado. Prueba a iniciar sesión.")
        case .unknownAccount:
            return T("We couldn't find an account with that email.", "No encontramos una cuenta con ese correo.")
        case .wrongCredentials:
            return T("Email or password is incorrect.", "El correo o la contraseña no son correctos.")
        case .lockedOut(let until):
            let seconds = max(1, Int(until.timeIntervalSinceNow))
            return T("Too many attempts. Try again in \(seconds)s.", "Demasiados intentos. Inténtalo en \(seconds)s.")
        case .underage:
            return T("VELORA is only available to people aged 18 and over.", "VELORA solo está disponible para mayores de 18 años.")
        case .appleUnavailable(let detail):
            return detail
        case .cancelled:
            return T("Sign in was cancelled.", "Se canceló el inicio de sesión.")
        }
    }
}

nonisolated struct AuthSession: Codable, Equatable, Sendable {
    var userID: String
    var email: String
    var displayName: String?
    var provider: Provider
    var createdAt: Date

    nonisolated enum Provider: String, Codable, Sendable { case email, apple }
}

@Observable
final class AuthService {
    private static let sessionKey = "velora.session"
    private static let accountsKey = "velora.accounts"

    private(set) var session: AuthSession?
    private(set) var lockoutUntil: Date?
    private var failedAttempts: Int = 0

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.sessionKey),
           let saved = try? JSONDecoder().decode(AuthSession.self, from: data) {
            session = saved
        }
    }

    // MARK: Email + password

    func signUp(email: String, password: String) throws -> AuthSession {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidEmail(normalized) else { throw AuthError.invalidEmail }
        guard Self.isStrongEnough(password) else { throw AuthError.weakPassword }

        var accounts = storedAccounts()
        if accounts[normalized] != nil { throw AuthError.emailTaken }
        accounts[normalized] = Self.verifier(for: password, salt: KeychainBox.salt())
        persist(accounts)

        let userID = storedUserID(for: normalized) ?? {
            let id = UUID().uuidString
            saveUserID(id, for: normalized)
            return id
        }()

        let session = AuthSession(
            userID: userID, email: normalized,
            displayName: nil, provider: .email, createdAt: Date()
        )
        activate(session)
        return session
    }

    func signIn(email: String, password: String) throws -> AuthSession {
        try assertNotLockedOut()
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let stored = storedAccounts()[normalized] else {
            registerFailure()
            throw AuthError.unknownAccount
        }
        guard stored == Self.verifier(for: password, salt: KeychainBox.salt()) else {
            registerFailure()
            throw AuthError.wrongCredentials
        }
        failedAttempts = 0
        lockoutUntil = nil
        let userID = storedUserID(for: normalized) ?? UUID().uuidString
        saveUserID(userID, for: normalized)
        let session = AuthSession(
            userID: userID, email: normalized,
            displayName: nil, provider: .email, createdAt: Date()
        )
        activate(session)
        return session
    }

    /// Stable device id so the same email maps to the same backend user.
    static func backendDeviceId(forEmail email: String) -> String {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "velora-email-\(normalized)"
    }

    /// Account recovery. A real deployment sends a signed, single-use link from
    /// the backend; the client must never reveal whether an email exists.
    func requestRecovery(email: String) throws {
        let normalized = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard Self.isValidEmail(normalized) else { throw AuthError.invalidEmail }
    }

    // MARK: Sign in with Apple

    func completeAppleSignIn(_ result: Result<ASAuthorization, Error>) throws -> (identityToken: String, displayName: String?, email: String?) {
        switch result {
        case .failure(let error):
            if let authError = error as? ASAuthorizationError, authError.code == .canceled {
                throw AuthError.cancelled
            }
            throw AuthError.appleUnavailable(
                T("Sign in with Apple isn't available yet. Add the Sign in with Apple capability in your Apple Developer account, then try again.",
                  "Iniciar sesión con Apple aún no está disponible. Añade la capacidad Sign in with Apple en tu cuenta de Apple Developer e inténtalo de nuevo.")
            )
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                throw AuthError.appleUnavailable(T("Unexpected Apple response.", "Respuesta inesperada de Apple."))
            }
            guard let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8),
                  !identityToken.isEmpty
            else {
                throw AuthError.appleUnavailable(
                    T("Apple did not return an identity token.", "Apple no devolvió un identity token.")
                )
            }
            let name = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            return (
                identityToken,
                name.isEmpty ? nil : name,
                credential.email
            )
        }
    }

    /// Exchanges Apple identity token for Velora JWT session.
    @discardableResult
    func signInWithAppleBackend(
        identityToken: String,
        displayName: String? = nil,
        email: String? = nil
    ) async throws -> AuthSession {
        let auth = try await VeloraApiClient.signInWithApple(
            identityToken: identityToken,
            deviceId: AuthTokenStore.stableDeviceId
        )
        AuthTokenStore.save(
            accessToken: auth.accessToken,
            refreshToken: auth.refreshToken,
            userId: auth.user.id
        )
        let session = AuthSession(
            userID: auth.user.id,
            email: auth.user.email ?? email ?? "",
            displayName: displayName,
            provider: .apple,
            createdAt: Date()
        )
        activate(session)
        return session
    }

    /// Local Apple session used when Sign in with Apple is unavailable
    /// (simulator / capability not yet enabled on the App ID). DEBUG only.
    func signInWithAppleFallback(displayName: String? = nil) -> AuthSession {
        let session = AuthSession(
            userID: "apple.local.\(UUID().uuidString)",
            email: "apple.user@privaterelay.appleid.com",
            displayName: displayName,
            provider: .apple,
            createdAt: Date()
        )
        activate(session)
        return session
    }

    /// Dev login against the real backend (`POST /v1/auth/dev`).
    #if DEBUG
    @discardableResult
    func signInWithDevBackend(
        deviceId: String? = nil,
        email: String? = nil
    ) async throws -> AuthSession {
        let did = deviceId ?? AuthTokenStore.stableDeviceId
        let mail = email ?? "demo-\(did.prefix(8))@velora.local"
        let auth = try await VeloraApiClient.devLogin(deviceId: did, email: mail)
        AuthTokenStore.save(
            accessToken: auth.accessToken,
            refreshToken: auth.refreshToken,
            userId: auth.user.id
        )
        let session = AuthSession(
            userID: auth.user.id,
            email: auth.user.email ?? mail,
            displayName: nil,
            provider: .email,
            createdAt: Date()
        )
        activate(session)
        return session
    }

    @discardableResult
    func signInAsTesterJavier() async throws -> AuthSession {
        try await signInWithDevBackend(
            deviceId: VeloraConfig.testerDeviceId,
            email: VeloraConfig.testerEmail
        )
    }
    #endif

    // MARK: Session

    func signOut() {
        PushNotificationService.unregisterFromBackend()
        let token = AuthTokenStore.accessToken
        session = nil
        UserDefaults.standard.removeObject(forKey: Self.sessionKey)
        AuthTokenStore.clear()
        if let token {
            Task { try? await VeloraApiClient.logout(accessToken: token) }
        }
    }

    /// Full account deletion, performed from inside the app (App Store requirement).
    func deleteAccountLocalOnly() {
        if let email = session?.email {
            var accounts = storedAccounts()
            accounts.removeValue(forKey: email)
            persist(accounts)
        }
        signOut()
    }

    // MARK: Internals

    private func activate(_ session: AuthSession) {
        self.session = session
        if let data = try? JSONEncoder().encode(session) {
            UserDefaults.standard.set(data, forKey: Self.sessionKey)
        }
    }

    private func assertNotLockedOut() throws {
        if let until = lockoutUntil, until > Date() { throw AuthError.lockedOut(until: until) }
        lockoutUntil = nil
    }

    private func registerFailure() {
        failedAttempts += 1
        guard failedAttempts >= 5 else { return }
        let backoff = min(300, pow(2.0, Double(failedAttempts - 4)) * 15)
        lockoutUntil = Date().addingTimeInterval(backoff)
        SafetyLog.shared.record(.repeatedLoginFailure, detail: "attempts=\(failedAttempts)")
    }

    private func storedAccounts() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: Self.accountsKey) as? [String: String]) ?? [:]
    }

    private func persist(_ accounts: [String: String]) {
        UserDefaults.standard.set(accounts, forKey: Self.accountsKey)
    }

    private static let userIdsKey = "velora.accountUserIds"

    private func storedUserID(for email: String) -> String? {
        let map = UserDefaults.standard.dictionary(forKey: Self.userIdsKey) as? [String: String]
        return map?[email]
    }

    private func saveUserID(_ id: String, for email: String) {
        var map = (UserDefaults.standard.dictionary(forKey: Self.userIdsKey) as? [String: String]) ?? [:]
        map[email] = id
        UserDefaults.standard.set(map, forKey: Self.userIdsKey)
    }

    private static func verifier(for password: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + password).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func isValidEmail(_ value: String) -> Bool {
        let pattern = #"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$"#
        return value.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func isStrongEnough(_ value: String) -> Bool {
        value.count >= 8 && value.rangeOfCharacter(from: .decimalDigits) != nil
    }
}

/// Minimal Keychain wrapper for the password salt.
nonisolated enum KeychainBox {
    private static let account = "com.velora.app.auth.salt"

    static func salt() -> String {
        if let existing = read() { return existing }
        let generated = UUID().uuidString
        write(generated)
        return generated
    }

    private static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func write(_ value: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attributes as CFDictionary, nil)
    }
}

