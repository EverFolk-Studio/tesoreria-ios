import Foundation

/// Categorías locales de Hucha. Se persisten como `rawValue` en SwiftData para
/// mantener el esquema estable y tolerante a cambios.
enum TransactionCategory: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case groceries
    case dining
    case transport
    case housing
    case utilities
    case subscriptions
    case health
    case shopping
    case leisure
    case education
    case travel
    case insurance
    case savings
    case income
    case transfers
    case fees
    case taxes
    case cash
    case debt
    case ai = "ai"
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .groceries: return "Supermercado"
        case .dining: return "Restaurantes"
        case .transport: return "Transporte"
        case .housing: return "Vivienda"
        case .utilities: return "Suministros"
        case .subscriptions: return "Suscripciones"
        case .health: return "Salud"
        case .shopping: return "Compras"
        case .leisure: return "Ocio"
        case .education: return "Educación"
        case .travel: return "Viajes"
        case .insurance: return "Seguros"
        case .savings: return "Ahorro"
        case .income: return "Ingresos"
        case .transfers: return "Transferencias"
        case .fees: return "Comisiones"
        case .taxes: return "Impuestos"
        case .cash: return "Efectivo"
        case .debt: return "Deudas"
        case .ai: return "Inteligencia Artificial"
        case .other: return "Otros"
        }
    }

    /// SF Symbols con peso uniforme. Nunca emojis como iconos.
    var systemImage: String {
        switch self {
        case .groceries: return "cart.fill"
        case .dining: return "fork.knife"
        case .transport: return "car.fill"
        case .housing: return "house.fill"
        case .utilities: return "bolt.fill"
        case .subscriptions: return "arrow.triangle.2.circlepath"
        case .health: return "heart.fill"
        case .shopping: return "bag.fill"
        case .leisure: return "ticket.fill"
        case .education: return "book.fill"
        case .travel: return "airplane"
        case .insurance: return "shield.fill"
        case .savings: return "banknote.fill"
        case .income: return "arrow.down.circle.fill"
        case .transfers: return "arrow.left.arrow.right"
        case .fees: return "percent"
        case .taxes: return "doc.text.fill"
        case .cash: return "banknote"
        case .debt: return "creditcard.fill"
        case .ai: return "sparkles"
        case .other: return "ellipsis.circle.fill"
        }
    }

    /// Categorías de gasto (no ingresos ni transferencias).
    var isExpenseCategory: Bool {
        switch self {
        case .dining, .health, .shopping, .leisure, .education, .travel, .insurance, .savings, .income, .fees, .taxes, .cash, .debt, .ai:
            return true
        default:
            return false
        }
    }

    /// Categorías que nunca deberían considerarse una suscripción de ocio.
    var isRecurringBillCategory: Bool {
        switch self {
        case .housing, .utilities, .insurance, .taxes, .fees, .income, .transfers, .savings, .debt:
            return true
        default:
            return false
        }
    }
}

/// Cadencia estimada de una suscripción.
enum SubscriptionCadence: String, CaseIterable, Codable, Sendable, Identifiable {
    case monthly
    case annual

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .monthly: return "Mensual"
        case .annual: return "Anual"
        }
    }

    var months: Int {
        switch self {
        case .monthly: return 1
        case .annual: return 12
        }
    }
}

extension Decimal {
    /// Redondeo monetario a céntimos (o decimales indicados).
    func roundedMoney(_ scale: Int = 2, mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        var result = Decimal()
        var value = self
        NSDecimalRound(&result, &value, scale, mode)
        return result
    }

    var doubleValue: Double {
        NSDecimalNumber(decimal: self).doubleValue
    }

    var absoluteValue: Decimal {
        self < 0 ? -self : self
    }
}
