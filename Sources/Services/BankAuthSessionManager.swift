import Foundation
import AuthenticationServices
import Observation
import UIKit

enum BankAuthError: LocalizedError, Equatable {
    case cancelled
    case invalidCallback
    case missingCode
    case providerError(String)
    case sessionStartFailed
    case invalidState

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Autorización cancelada."
        case .invalidCallback:
            return "El callback recibido no es válido."
        case .missingCode:
            return "El banco no devolvió un código de autorización."
        case .providerError(let message):
            return "El banco rechazó la autorización: \(message)"
        case .sessionStartFailed:
            return "No se pudo abrir la sesión de autorización del banco."
        case .invalidState:
            return "El parámetro de seguridad (state) no coincide. Inténtalo de nuevo."
        }
    }
}

struct AuthCallback: Sendable, Equatable {
    let code: String
    let state: String?
}

/// Gestiona el flujo OAuth/SCA con `ASWebAuthenticationSession` y el callback `tesoreria://callback`.
@MainActor
@Observable
final class BankAuthSessionManager: NSObject, ASWebAuthenticationPresentationContextProviding {
    private(set) var isAuthenticating = false
    private(set) var lastCallbackURL: URL?
    private(set) var errorMessage: String?

    @ObservationIgnored private var activeSession: ASWebAuthenticationSession?
    @ObservationIgnored private var pendingContinuation: CheckedContinuation<URL, Error>?

    func clearLastCallback() {
        lastCallbackURL = nil
        errorMessage = nil
    }

    private func resumePending(with result: Result<URL, Error>) {
        guard let continuation = pendingContinuation else { return }
        pendingContinuation = nil
        let session = activeSession
        activeSession = nil
        session?.cancel()
        switch result {
        case .success(let url):
            lastCallbackURL = url
            errorMessage = nil
            continuation.resume(returning: url)
        case .failure(let error):
            continuation.resume(throwing: error)
        }
    }

    /// Lanza la web de autorización del banco y espera al callback `tesoreria://callback`
    /// tanto desde `ASWebAuthenticationSession` como desde `onOpenURL` (app-switching en bancos ES).
    func authorize(url: URL, callbackURLScheme: String = "tesoreria") async throws -> URL {
        isAuthenticating = true
        errorMessage = nil
        lastCallbackURL = nil
        defer {
            isAuthenticating = false
            activeSession = nil
            pendingContinuation = nil
        }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            pendingContinuation = continuation
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackURLScheme
            ) { [weak self] callbackURL, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let callbackURL {
                        self.resumePending(with: .success(callbackURL))
                        return
                    }
                    if let authError = error as? ASWebAuthenticationSessionError, authError.code == .canceledLogin {
                        self.resumePending(with: .failure(BankAuthError.cancelled))
                        return
                    }
                    let message = error?.localizedDescription ?? "Autorización no completada"
                    self.errorMessage = message
                    self.resumePending(with: .failure(BankAuthError.providerError(message)))
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session
            if !session.start() {
                resumePending(with: .failure(BankAuthError.sessionStartFailed))
            }
        }
    }

    func cancelPendingAuthorization() {
        resumePending(with: .failure(BankAuthError.cancelled))
    }

    /// Abre la autorización directamente en Safari externo (útil para bancos como Trade Republic
    /// cuyo Universal Link falla dentro de `ASWebAuthenticationSession`) y espera al callback `onOpenURL`.
    func authorizeInExternalSafari(url: URL) async throws -> URL {
        isAuthenticating = true
        errorMessage = nil
        lastCallbackURL = nil
        defer {
            isAuthenticating = false
            pendingContinuation = nil
        }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            pendingContinuation = continuation
            Task { @MainActor [weak self] in
                let opened = await UIApplication.shared.open(url)
                if !opened {
                    self?.resumePending(with: .failure(BankAuthError.sessionStartFailed))
                }
            }
        }
    }

    /// Manejo de `onOpenURL`: valida `tesoreria://callback`, reanuda la sesión pendiente si existe y extrae el `code`.
    @discardableResult
    func handleIncomingURL(_ url: URL) -> AuthCallback? {
        guard Self.isValidCallbackURL(url) else { return nil }
        lastCallbackURL = url
        do {
            let callback = try Self.parseCallback(from: url)
            errorMessage = nil
            resumePending(with: .success(url))
            return callback
        } catch {
            errorMessage = error.localizedDescription
            resumePending(with: .failure(error))
            return nil
        }
    }

    static func isValidCallbackURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "tesoreria" && url.host?.lowercased() == "callback"
    }

    /// Parsea `tesoreria://callback?code=...&state=...` y detecta errores del proveedor.
    static func parseCallback(from url: URL) throws -> AuthCallback {
        guard isValidCallbackURL(url) else { throw BankAuthError.invalidCallback }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        if let error = items.first(where: { $0.name == "error" })?.value, !error.isEmpty {
            let description = items.first(where: { $0.name == "error_description" })?.value
            throw BankAuthError.providerError(description?.isEmpty == false ? description! : error)
        }
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            throw BankAuthError.missingCode
        }
        let state = items.first(where: { $0.name == "state" })?.value
        return AuthCallback(code: code, state: state?.isEmpty == false ? state : nil)
    }

    func validateState(_ callback: AuthCallback, expectedState: String) throws {
        if let received = callback.state, received != expectedState {
            throw BankAuthError.invalidState
        }
    }

    // MARK: - ASWebAuthenticationPresentationContextProviding

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) {
                return keyWindow
            }
        }
        if let window = scenes.flatMap(\.windows).first {
            return window
        }
        return ASPresentationAnchor()
    }
}

/// Enrutador de callbacks entrantes (`onOpenURL`) compartido con la app.
@MainActor
@Observable
final class AuthCallbackRouter {
    private(set) var lastURL: URL?
    private(set) var lastCallback: AuthCallback?
    private(set) var lastError: String?

    /// Procesa `tesoreria://callback`. Devuelve `true` si la URL pertenece a Tesorería.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard BankAuthSessionManager.isValidCallbackURL(url) else { return false }
        lastURL = url
        do {
            lastCallback = try BankAuthSessionManager.parseCallback(from: url)
            lastError = nil
        } catch {
            lastCallback = nil
            lastError = error.localizedDescription
        }
        return true
    }

    func consume() -> AuthCallback? {
        defer {
            lastCallback = nil
            lastURL = nil
            lastError = nil
        }
        return lastCallback
    }
}
