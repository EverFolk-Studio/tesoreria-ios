import Foundation
import SwiftData

/// Presupuesto mensual por categoría.
@Model
final class Budget {
    @Attribute(.unique) var id: UUID
    var categoryRaw: String
    var monthlyLimit: Decimal
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        category: TransactionCategory,
        monthlyLimit: Decimal,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.categoryRaw = category.rawValue
        self.monthlyLimit = monthlyLimit
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var category: TransactionCategory {
        get { TransactionCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
}
