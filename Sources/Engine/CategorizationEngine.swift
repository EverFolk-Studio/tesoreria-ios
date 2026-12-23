import Foundation
import SwiftData

struct CategorizationMatch: Sendable, Equatable {
    let category: TransactionCategory
    let ruleID: UUID
    let matchedKeyword: String
}

/// Motor local de categorización: reglas por palabras clave/comercio + rango de importe,
/// con aprendizaje persistente al recategorizar ("aplicar siempre a este comercio").
@MainActor
enum CategorizationEngine {

    /// Normaliza texto para comparar comercios y conceptos.
    static func normalize(_ text: String) -> String {
        text.foldedForMatching
    }

    /// Busca la primera regla coincidente (mayor prioridad y palabra clave más larga primero).
    static func match(
        merchant: String?,
        concept: String,
        amount: Decimal,
        rules: [CategoryRule]
    ) -> CategorizationMatch? {
        let merchantKey = normalize(merchant ?? "")
        let conceptKey = normalize(concept)
        let haystack = [merchantKey, conceptKey]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !haystack.isEmpty else { return nil }
        let magnitude = amount.absoluteValue

        let orderedRules = rules.sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            let lhsLength = lhs.normalizedKeyword.count
            let rhsLength = rhs.normalizedKeyword.count
            if lhsLength != rhsLength { return lhsLength > rhsLength }
            return lhs.createdAt < rhs.createdAt
        }

        for rule in orderedRules {
            let keyword = rule.normalizedKeyword
            guard !keyword.isEmpty else { continue }
            guard haystack.contains(keyword) else { continue }
            if let minAmount = rule.minAmount, magnitude < minAmount { continue }
            if let maxAmount = rule.maxAmount, magnitude > maxAmount { continue }
            return CategorizationMatch(category: rule.category, ruleID: rule.id, matchedKeyword: keyword)
        }
        return nil
    }

    /// Categoría final aplicando reglas o, si no hay coincidencia, una heurística básica.
    static func categorize(
        merchant: String?,
        concept: String,
        amount: Decimal,
        rules: [CategoryRule]
    ) -> TransactionCategory {
        if let match = match(merchant: merchant, concept: concept, amount: amount, rules: rules) {
            return match.category
        }
        return fallbackCategory(merchant: merchant, concept: concept, amount: amount)
    }

    /// Heurística sin reglas para movimientos que no coinciden con ninguna.
    static func fallbackCategory(merchant: String?, concept: String, amount: Decimal) -> TransactionCategory {
        let text = normalize([merchant ?? "", concept].joined(separator: " "))
        if text.contains("nomina") || text.contains("salario") || text.contains("paga extra") {
            return .income
        }
        if text.contains("transferencia") || text.contains("traspaso") || text.contains("bizum") {
            return .transfers
        }
        if text.contains("recibo hipoteca") || text.contains("hipoteca") {
            return .housing
        }
        if text.contains("prestamo") || text.contains("amortizacion") {
            return .debt
        }
        if amount > 0 {
            return .income
        }
        return .other
    }

    /// Aplica reglas a un movimiento si no tiene categoría manual. Devuelve `true` si cambió.
    @discardableResult
    static func apply(to transaction: Transaction, rules: [CategoryRule]) -> Bool {
        guard !transaction.isManualCategory else { return false }
        // Usamos match para obtener tanto la categoría como la regla identificadora
        let match = match(
            merchant: transaction.displayTitle,
            concept: transaction.remittance,
            amount: transaction.amount,
            rules: rules
        )
        guard let match = match else { return false }
        guard transaction.categoryRaw != match.category.rawValue else { return false }
        transaction.categoryRaw = match.category.rawValue
        // Si la regla ganadora tiene alias de marca, asignarlo al comercio visible
        // manteniendo el texto original del banco en remittance/concept para futuras coincidencias.
        if let matchingRule = rules.first(where: { $0.id == match.ruleID }),
           matchingRule.aliasMerchantName != nil {
            transaction.merchantName = matchingRule.aliasMerchantName
        }
        return true
    }

    /// Clave estable del comercio para crear reglas persistentes.
    static func merchantKey(for transaction: Transaction) -> String {
        let explicit = transaction.merchantName?.foldedForMatching ?? ""
        if !explicit.isEmpty { return explicit }
        let title = transaction.displayTitle.foldedForMatching
        if !title.isEmpty { return title }
        return transaction.remittance.foldedForMatching
    }

    /// Recategorización manual. Si `applyToMerchant` es `true`, crea/actualiza una regla
    /// persistente y recategoriza todos los movimientos del mismo comercio.
    static func recategorize(
        transaction: Transaction,
        category: TransactionCategory,
        applyToMerchant: Bool,
        allTransactions: [Transaction],
        rules: [CategoryRule],
        context: ModelContext
    ) throws {
        transaction.category = category
        transaction.isManualCategory = true

        if applyToMerchant {
            let key = merchantKey(for: transaction)
            if !key.isEmpty {
                if let existing = rules.first(where: { $0.normalizedKeyword == key }) {
                    existing.category = category
                    existing.isUserCreated = true
                    existing.priority = max(existing.priority, 1_000)
                    existing.aliasMerchantName = key == merchantKey(for: transaction) ? nil : nil
                } else {
                    let rule = CategoryRule(
                        keyword: key,
                        category: category,
                        priority: 1_000,
                        isUserCreated: true
                    )
                    context.insert(rule)
                }

                for other in allTransactions where other.id != transaction.id {
                    guard merchantKey(for: other) == key else { continue }
                    other.category = category
                    other.isManualCategory = true
                }
            }
        }
        try context.save()
    }

    /// Asigna una marca/alias de comercio a una transacción y crea/actualiza una regla
    /// persistente que se reaplicará a todos los movimientos futuros y pasados que coincidan
    /// con ese TPV/comercio. Si la regla ya existe, la actualiza; si no, la crea.
    @MainActor
    static func assignMerchantAlias(
        to transaction: Transaction,
        alias: String,
        category: TransactionCategory,
        allTransactions: [Transaction],
        rules: inout [CategoryRule],
        context: ModelContext
    ) throws {
        let key = (transaction.merchantName ?? transaction.displayTitle).foldedForMatching
        // Buscar regla existente por clave de comercio
        if let existing = rules.first(where: { $0.normalizedKeyword == key }) {
            existing.category = category
            existing.aliasMerchantName = alias
            existing.isUserCreated = true
            existing.priority = max(existing.priority, 1_000)
        } else {
            let rule = CategoryRule(
                keyword: key,
                category: category,
                priority: 1_000,
                isUserCreated: true,
                aliasMerchantName: alias
            )
            context.insert(rule)
            rules.append(rule)
        }
        // Aplicar a la transacción actual
        transaction.category = category
        transaction.isManualCategory = true
        transaction.merchantName = alias
        // Recategorizar movimientos históricos con el mismo comercio
        for other in allTransactions where merchantKey(for: other) == key && other.id != transaction.id {
            other.category = category
            other.isManualCategory = true
            other.merchantName = alias
        }
        try context.save()
    }

    /// Reglas por defecto para bancos y comercios habituales en España.
    static func defaultRuleSeeds() -> [(keyword: String, category: TransactionCategory, priority: Int)] {
        [
            ("nomina", .income, 200),
            ("paga extra", .income, 200),
            ("mercadona", .groceries, 150),
            ("carrefour", .groceries, 150),
            ("lidl", .groceries, 150),
            ("dia ", .groceries, 140),
            ("consum", .groceries, 140),
            ("alcampo", .groceries, 140),
            ("eroski", .groceries, 140),
            ("glovo", .dining, 150),
            ("just eat", .dining, 150),
            ("uber eats", .dining, 150),
            ("restaurante", .dining, 120),
            ("cafeteria", .dining, 120),
            ("bar ", .dining, 100),
            ("renfe", .transport, 150),
            ("repsol", .transport, 150),
            ("cepsa", .transport, 150),
            ("shell", .transport, 150),
            ("metro", .transport, 130),
            ("cabify", .transport, 130),
            ("uber", .transport, 130),
            ("iberdrola", .utilities, 150),
            ("endesa", .utilities, 150),
            ("naturgy", .utilities, 150),
            ("holaluz", .utilities, 150),
            ("canal de isabel ii", .utilities, 150),
            ("movistar", .utilities, 130),
            ("vodafone", .utilities, 130),
            ("orange", .utilities, 130),
            ("digi", .utilities, 130),
            ("netflix", .subscriptions, 180),
            ("spotify", .subscriptions, 180),
            ("disney", .subscriptions, 180),
            ("hbo", .subscriptions, 180),
            ("prime video", .subscriptions, 180),
            ("amazon prime", .subscriptions, 180),
            ("apple", .subscriptions, 160),
            ("icloud", .subscriptions, 180),
            ("google one", .subscriptions, 180),
            ("gemini", .ai, 180),
            ("openai", .ai, 170),
            ("chatgpt", .ai, 170),
            ("claude", .ai, 170),
            ("anthropic", .ai, 170),
            ("perplexity", .ai, 160),
            ("midjourney", .ai, 160),
            ("cursor", .ai, 160),
            ("basic fit", .subscriptions, 170),
            ("gimnasio", .subscriptions, 150),
            ("farmacia", .health, 150),
            ("sanitas", .insurance, 150),
            ("adeslas", .insurance, 150),
            ("mapfre", .insurance, 150),
            ("zara", .shopping, 140),
            ("el corte ingles", .shopping, 140),
            ("amazon", .shopping, 100),
            ("ikea", .shopping, 140),
            ("cine", .leisure, 120),
            ("ticketmaster", .leisure, 130),
            ("booking", .travel, 140),
            ("iberia", .travel, 140),
            ("renfe ave", .travel, 150),
            ("hipoteca", .housing, 160),
            ("comunidad de propietarios", .housing, 150),
            ("alquiler", .housing, 150),
            ("prestamo", .debt, 150),
            ("comision", .fees, 120),
            ("hacienda", .taxes, 150),
            ("agencia tributaria", .taxes, 150),
            ("cajero", .cash, 130),
            ("bizum", .transfers, 100)
        ]
    }

    /// Inserta las reglas por defecto si todavía no existe ninguna regla en el almacén.
    static func ensureDefaultRules(in context: ModelContext) throws {
        let descriptor = FetchDescriptor<CategoryRule>()
        let existing = try context.fetch(descriptor)
        guard existing.isEmpty else { return }
        for seed in defaultRuleSeeds() {
            context.insert(CategoryRule(keyword: seed.keyword, category: seed.category, priority: seed.priority, isUserCreated: false))
        }
        try context.save()
    }
}
