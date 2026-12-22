import Foundation
import Security

enum KeychainError: LocalizedError, Equatable {
    case unexpectedStatus(OSStatus)
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "Error \(status)"
            return "Keychain: \(message)"
        case .encodingFailed:
            return "No se pudieron codificar los datos para el Keychain."
        }
    }
}

/// Claves lógicas almacenadas en el Keychain. Los tokens de sesión se guardan por conexión.
enum KeychainKey {
    static let applicationId = "enableBanking.applicationId"
    static let privateKeyPEM = "enableBanking.privateKeyPEM"

    static func sessionToken(connectionID: UUID) -> String {
        "enableBanking.session.\(connectionID.uuidString)"
    }
}

/// Envoltorio mínimo sobre Keychain Services. Solo guarda credenciales de Enable Banking
/// y tokens de sesión; nunca datos de movimientos.
final class KeychainService: Sendable {
    let service: String

    init(service: String = "es.everfolkstudio.Tesoreria.credentials") {
        self.service = service
    }

    // MARK: - Genéricos

    func setData(_ data: Data, account: String) throws {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else { throw KeychainError.unexpectedStatus(updateStatus) }

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw KeychainError.unexpectedStatus(addStatus) }
    }

    func data(for account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    func delete(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // MARK: - Cadenas

    func setString(_ value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else { throw KeychainError.encodingFailed }
        try setData(data, account: account)
    }

    func string(for account: String) -> String? {
        guard let data = data(for: account) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Enable Banking

    var applicationId: String? {
        string(for: KeychainKey.applicationId)
    }

    var privateKeyPEM: String? {
        string(for: KeychainKey.privateKeyPEM)
    }

    var isEnableBankingConfigured: Bool {
        guard let appId = applicationId, !appId.isEmpty,
              let pem = privateKeyPEM, !pem.isEmpty else { return false }
        return true
    }

    func saveEnableBankingConfiguration(applicationId: String, privateKeyPEM: String) throws {
        try setString(applicationId.trimmingCharacters(in: .whitespacesAndNewlines), account: KeychainKey.applicationId)
        try setString(privateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines), account: KeychainKey.privateKeyPEM)
    }

    func removeEnableBankingConfiguration() throws {
        try delete(account: KeychainKey.applicationId)
        try delete(account: KeychainKey.privateKeyPEM)
    }

    // MARK: - Tokens de sesión

    func saveSessionId(_ sessionId: String, for connectionID: UUID) throws {
        try setString(sessionId, account: KeychainKey.sessionToken(connectionID: connectionID))
    }

    func sessionId(for connectionID: UUID) -> String? {
        string(for: KeychainKey.sessionToken(connectionID: connectionID))
    }

    func deleteSessionId(for connectionID: UUID) throws {
        try delete(account: KeychainKey.sessionToken(connectionID: connectionID))
    }
}
