import Foundation
import SwiftData

/// Suscripción detectada y persistida localmente.
@Model
final class SubscriptionItem {
    @Attribute(.unique) var id: UUID
    @Attribute(.unique) var key: String
    var merchantName: String
    var categoryRaw: String
    var amount: Decimal
    var cadenceRaw: String
    var nextChargeDate: Date
    var lastChargeDate: Date
    var monthlyEquivalent: Decimal
    var annualCost: Decimal
    var accountName: String?
    var isDismissed: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        key: String,
        merchantName: String,
        category: TransactionCategory,
        amount: Decimal,
        cadence: SubscriptionCadence,
        nextChargeDate: Date,
        lastChargeDate: Date,
        monthlyEquivalent: Decimal,
        annualCost: Decimal,
        accountName: String? = nil,
        isDismissed: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.key = key
        self.merchantName = merchantName
        self.categoryRaw = category.rawValue
        self.amount = amount
        self.cadenceRaw = cadence.rawValue
        self.nextChargeDate = nextChargeDate
        self.lastChargeDate = lastChargeDate
        self.monthlyEquivalent = monthlyEquivalent
        self.annualCost = annualCost
        self.accountName = accountName
        self.isDismissed = isDismissed
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var category: TransactionCategory {
        get { TransactionCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var cadence: SubscriptionCadence {
        get { SubscriptionCadence(rawValue: cadenceRaw) ?? .monthly }
        set { cadenceRaw = newValue.rawValue }
    }
}
