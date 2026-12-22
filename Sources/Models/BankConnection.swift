import Foundation
import SwiftData

/// Estado del consentimiento PSD2 de una conexión bancaria.
enum ConsentStatus: Equatable, Sendable {
    case active(daysRemaining: Int)
    case expiringSoon(daysRemaining: Int)
    case expired(daysAgo: Int)

    var needsAttention: Bool {
        switch self {
        case .active: return false
        case .expiringSoon, .expired: return true
        }
    }

    var badgeText: String {
        switch self {
        case .active(let days): return "Activo · \(days) días"
        case .expiringSoon(let days): return days <= 0 ? "Caduca hoy" : "Caduca en \(days) días"
        case .expired(let days): return days <= 1 ? "Caducado" : "Caducado hace \(days) días"
        }
    }
}

/// Banco conectado mediante Enable Banking (AISP, solo lectura) o Modo Demo.
@Model
final class BankConnection {
    @Attribute(.unique) var id: UUID
    var aspspName: String
    var aspspCountry: String
    var logoURLString: String?
    var sessionId: String
    var psuIdHash: String?
    var authorizedAt: Date
    var consentValidUntil: Date
    var lastSyncedAt: Date?
    var isDemo: Bool
    var isRevoked: Bool

    @Relationship(deleteRule: .cascade, inverse: \BankAccount.connection)
    var accounts: [BankAccount] = []

    init(
        id: UUID = UUID(),
        aspspName: String,
        aspspCountry: String = "ES",
        logoURLString: String? = nil,
        sessionId: String,
        psuIdHash: String? = nil,
        authorizedAt: Date = .now,
        consentValidUntil: Date,
        lastSyncedAt: Date? = nil,
        isDemo: Bool = false,
        isRevoked: Bool = false
    ) {
        self.id = id
        self.aspspName = aspspName
        self.aspspCountry = aspspCountry
        self.logoURLString = logoURLString
        self.sessionId = sessionId
        self.psuIdHash = psuIdHash
        self.authorizedAt = authorizedAt
        self.consentValidUntil = consentValidUntil
        self.lastSyncedAt = lastSyncedAt
        self.isDemo = isDemo
        self.isRevoked = isRevoked
    }

    func consentStatus(asOf now: Date = .now, calendar: Calendar = .current) -> ConsentStatus {
        let today = calendar.startOfDay(for: now)
        let expiry = calendar.startOfDay(for: consentValidUntil)
        let days = calendar.dateComponents([.day], from: today, to: expiry).day ?? 0
        if isRevoked { return .expired(daysAgo: 0) }
        if days < 0 { return .expired(daysAgo: abs(days)) }
        if days <= 15 { return .expiringSoon(daysRemaining: days) }
        return .active(daysRemaining: days)
    }

    var consentStatus: ConsentStatus {
        consentStatus(asOf: .now)
    }

    var canSync: Bool {
        !isRevoked && consentValidUntil > .now
    }

    /// Liquidez agregada de las cuentas líquidas de este banco.
    var liquidBalance: Decimal {
        accounts.reduce(Decimal.zero) { partial, account in
            partial + account.liquidityContribution
        }
    }

    /// Deuda agregada de cuentas de préstamo/tarjeta expuestas por PSD2.
    var liabilityBalance: Decimal {
        accounts.reduce(Decimal.zero) { partial, account in
            partial + account.liabilityAmount
        }
    }

    var sortedAccounts: [BankAccount] {
        accounts.sorted { lhs, rhs in
            if lhs.kind == rhs.kind { return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending }
            return lhs.kind.sortOrder < rhs.kind.sortOrder
        }
    }
}
