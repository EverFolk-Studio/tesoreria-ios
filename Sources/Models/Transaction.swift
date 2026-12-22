import Foundation
import SwiftData

/// Movimiento bancario unificado. `amount` es positivo para ingresos y negativo para gastos.
@Model
final class Transaction {
    @Attribute(.unique) var id: UUID
    var externalId: String?
    var bookingDate: Date
    var valueDate: Date?
    var amount: Decimal
    var currencyCode: String
    var creditorName: String?
    var debtorName: String?
    var remittance: String
    var merchantName: String?
    var categoryRaw: String
    var isInternalTransfer: Bool
    var isManualCategory: Bool
    var statusRaw: String?
    var importedAt: Date

    var account: BankAccount?
    var loan: Loan?

    init(
        id: UUID = UUID(),
        externalId: String? = nil,
        bookingDate: Date,
        valueDate: Date? = nil,
        amount: Decimal,
        currencyCode: String = "EUR",
        creditorName: String? = nil,
        debtorName: String? = nil,
        remittance: String = "",
        merchantName: String? = nil,
        category: TransactionCategory = .other,
        isInternalTransfer: Bool = false,
        isManualCategory: Bool = false,
        statusRaw: String? = nil,
        importedAt: Date = .now
    ) {
        self.id = id
        self.externalId = externalId
        self.bookingDate = bookingDate
        self.valueDate = valueDate
        self.amount = amount
        self.currencyCode = currencyCode
        self.creditorName = creditorName
        self.debtorName = debtorName
        self.remittance = remittance
        self.merchantName = merchantName
        self.categoryRaw = category.rawValue
        self.isInternalTransfer = isInternalTransfer
        self.isManualCategory = isManualCategory
        self.statusRaw = statusRaw
        self.importedAt = importedAt
    }

    var category: TransactionCategory {
        get { TransactionCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var isIncome: Bool { amount > 0 && !isInternalTransfer }
    var isExpense: Bool { amount < 0 && !isInternalTransfer }

    /// Texto principal del movimiento para listas y búsquedas.
    var displayTitle: String {
        if let merchantName = merchantName?.trimmingCharacters(in: .whitespacesAndNewlines), !merchantName.isEmpty {
            return merchantName
        }
        if amount < 0, let creditor = creditorName?.trimmingCharacters(in: .whitespacesAndNewlines), !creditor.isEmpty {
            return creditor
        }
        if amount > 0, let debtor = debtorName?.trimmingCharacters(in: .whitespacesAndNewlines), !debtor.isEmpty {
            return debtor
        }
        let concept = remittance.trimmingCharacters(in: .whitespacesAndNewlines)
        if !concept.isEmpty { return concept }
        return amount >= 0 ? "Ingreso" : "Gasto"
    }

    /// Concepto completo (remittance information) o, si viene vacío, el título.
    var concept: String {
        let trimmed = remittance.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? displayTitle : trimmed
    }

    /// Texto normalizado para reglas y agrupaciones (minúsculas, sin acentos ni signos).
    var searchableText: String {
        [displayTitle, merchantName ?? "", creditorName ?? "", debtorName ?? "", remittance, category.displayName]
            .joined(separator: " ")
            .foldedForMatching
    }
}
