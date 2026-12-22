import Foundation

/// Resumen agregado que la app comparte con el widget mediante el App Group.
/// No contiene claves, tokens ni movimientos individuales.
struct SharedWidgetSummary: Codable, Sendable, Equatable {
    var totalLiquidity: Decimal
    var monthIncome: Decimal
    var monthExpenses: Decimal
    var nextSubscriptionName: String?
    var nextSubscriptionAmount: Decimal?
    var nextSubscriptionDate: Date?
    var currencyCode: String
    var isDiscreet: Bool
    var bankCount: Int
    var updatedAt: Date

    var monthNet: Decimal {
        monthIncome - monthExpenses
    }

    static let empty = SharedWidgetSummary(
        totalLiquidity: 0,
        monthIncome: 0,
        monthExpenses: 0,
        nextSubscriptionName: nil,
        nextSubscriptionAmount: nil,
        nextSubscriptionDate: nil,
        currencyCode: "EUR",
        isDiscreet: false,
        bankCount: 0,
        updatedAt: .now
    )

    static let placeholder = SharedWidgetSummary(
        totalLiquidity: 12_450.80,
        monthIncome: 2_350,
        monthExpenses: 1_486.35,
        nextSubscriptionName: "Netflix",
        nextSubscriptionAmount: 12.99,
        nextSubscriptionDate: .now.addingTimeInterval(60 * 60 * 24 * 5),
        currencyCode: "EUR",
        isDiscreet: false,
        bankCount: 3,
        updatedAt: .now
    )
}
