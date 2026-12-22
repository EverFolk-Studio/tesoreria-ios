import Foundation
import SwiftData

/// Clasificación funcional de una cuenta a partir del tipo PSD2 (`cash_account_type`)
/// y, como respaldo, del nombre/producto que devuelve el banco.
enum AccountKind: String, CaseIterable, Codable, Sendable {
    case checking
    case savings
    case loan
    case creditCard
    case cash
    case other

    var displayName: String {
        switch self {
        case .checking: return "Cuenta corriente"
        case .savings: return "Ahorro"
        case .loan: return "Préstamo"
        case .creditCard: return "Tarjeta de crédito"
        case .cash: return "Efectivo"
        case .other: return "Cuenta"
        }
    }

    var systemImage: String {
        switch self {
        case .checking: return "building.columns.fill"
        case .savings: return "banknote.fill"
        case .loan: return "house.fill"
        case .creditCard: return "creditcard.fill"
        case .cash: return "banknote"
        case .other: return "wallet.bifold.fill"
        }
    }

    /// Liquidez disponible: todo lo que no es deuda.
    var isLiquid: Bool {
        !isLiability
    }

    var isLiability: Bool {
        self == .loan || self == .creditCard
    }

    var sortOrder: Int {
        switch self {
        case .checking: return 0
        case .savings: return 1
        case .cash: return 2
        case .creditCard: return 3
        case .loan: return 4
        case .other: return 5
        }
    }

    static func from(cashAccountType: String?, product: String? = nil, name: String? = nil) -> AccountKind {
        let raw = (cashAccountType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch raw {
        case "CACC", "CURR":
            return .checking
        case "SVGS", "SACC":
            return .savings
        case "LOAN", "MGLD", "MORT":
            return .loan
        case "CARD", "CCRD":
            return .creditCard
        case "CASH":
            return .cash
        default:
            break
        }

        let haystack = "\(product ?? "") \(name ?? "")".lowercased()
        if haystack.contains("tarjeta") || haystack.contains("visa") || haystack.contains("mastercard") || haystack.contains("credit") {
            return .creditCard
        }
        if haystack.contains("hipoteca") || haystack.contains("prestamo") || haystack.contains("préstamo") || haystack.contains("loan") || haystack.contains("credito personal") || haystack.contains("crédito personal") {
            return .loan
        }
        if haystack.contains("ahorro") || haystack.contains("savings") || haystack.contains("naranja") || haystack.contains("deposito") || haystack.contains("depósito") {
            return .savings
        }
        if raw.isEmpty || raw == "OTHR" || raw == "CASH" {
            return raw == "CASH" ? .cash : .checking
        }
        return .other
    }
}

/// Cuenta bancaria sincronizada desde Enable Banking o creada por el Modo Demo.
@Model
final class BankAccount {
    @Attribute(.unique) var id: UUID
    var externalUID: String?
    var iban: String?
    var name: String
    var product: String?
    var currencyCode: String
    var cashAccountTypeRaw: String?
    var balance: Decimal
    var availableBalance: Decimal?
    var balanceUpdatedAt: Date?
    var isDemo: Bool
    var createdAt: Date

    var connection: BankConnection?

    @Relationship(deleteRule: .cascade, inverse: \Transaction.account)
    var transactions: [Transaction] = []

    init(
        id: UUID = UUID(),
        externalUID: String? = nil,
        iban: String? = nil,
        name: String,
        product: String? = nil,
        currencyCode: String = "EUR",
        cashAccountTypeRaw: String? = nil,
        balance: Decimal = .zero,
        availableBalance: Decimal? = nil,
        balanceUpdatedAt: Date? = nil,
        isDemo: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.externalUID = externalUID
        self.iban = iban
        self.name = name
        self.product = product
        self.currencyCode = currencyCode
        self.cashAccountTypeRaw = cashAccountTypeRaw
        self.balance = balance
        self.availableBalance = availableBalance
        self.balanceUpdatedAt = balanceUpdatedAt
        self.isDemo = isDemo
        self.createdAt = createdAt
    }

    var kind: AccountKind {
        AccountKind.from(cashAccountType: cashAccountTypeRaw, product: product, name: name)
    }

    var isLiability: Bool { kind.isLiability }

    /// Aportación a la liquidez total disponible (0 para deudas).
    var liquidityContribution: Decimal {
        kind.isLiquid ? balance : 0
    }

    /// Importe de deuda en positivo (0 para cuentas líquidas).
    var liabilityAmount: Decimal {
        kind.isLiability ? balance.absoluteValue : 0
    }

    var customAlias: String? = nil

    var displayName: String {
        if let alias = customAlias, !alias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return alias.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let product, !product.isEmpty { return product }
        return kind.displayName
    }

    var maskedIBAN: String? {
        guard let iban else { return nil }
        let compact = iban.replacingOccurrences(of: " ", with: "")
        guard compact.count >= 4 else { return iban }
        return "•••• \(compact.suffix(4))"
    }
}
