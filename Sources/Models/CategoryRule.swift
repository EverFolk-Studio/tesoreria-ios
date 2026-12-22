import Foundation
import SwiftData

/// Regla local de categorización automática: palabras clave/comercio + rango de importe opcional.
@Model
final class CategoryRule {
    @Attribute(.unique) var id: UUID
    var keyword: String
    var categoryRaw: String
    var priority: Int
    var isUserCreated: Bool
    var aliasMerchantName: String? = nil
    var minAmount: Decimal?
    var maxAmount: Decimal?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        keyword: String,
        category: TransactionCategory,
        priority: Int = 100,
        isUserCreated: Bool = false,
        aliasMerchantName: String? = nil,
        minAmount: Decimal? = nil,
        maxAmount: Decimal? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.keyword = keyword
        self.categoryRaw = category.rawValue
        self.priority = priority
        self.isUserCreated = isUserCreated
        self.aliasMerchantName = aliasMerchantName
        self.minAmount = minAmount
        self.maxAmount = maxAmount
        self.createdAt = createdAt
    }

    var category: TransactionCategory {
        get { TransactionCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var normalizedKeyword: String {
        keyword.foldedForMatching
    }
}

extension String {
    /// Normaliza para comparar comercios: minúsculas, sin diacríticos, sin signos y con espacios colapsados.
    var foldedForMatching: String {
        let folded = folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "es_ES"))
        let allowed = folded.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) || CharacterSet.whitespaces.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        return String(allowed).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
