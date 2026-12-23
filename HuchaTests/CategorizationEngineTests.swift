import Foundation
import SwiftData
import Testing
@testable import Hucha

@Suite("CategorizationEngine")
@MainActor
struct CategorizationEngineTests {

    @Test("Normaliza mayúsculas, acentos y signos")
    func normalize() {
        #expect(CategorizationEngine.normalize("  Café-Restaurante, S.L. ") == "cafe restaurante s l")
        #expect(CategorizationEngine.normalize("NÓMINA") == "nomina")
        #expect(CategorizationEngine.normalize("") == "")
    }

    @Test("Elige la regla de mayor prioridad y, a igualdad, la palabra clave más larga")
    func priorityAndSpecificity() {
        let generic = CategoryRule(keyword: "amazon", category: .shopping, priority: 100)
        let prime = CategoryRule(keyword: "amazon prime", category: .subscriptions, priority: 180)
        let lowPriority = CategoryRule(keyword: "prime", category: .subscriptions, priority: 50)

        let match = CategorizationEngine.match(
            merchant: "AMAZON PRIME*ES",
            concept: "Cuota anual",
            amount: TestCalendar.decimal("-49.90"),
            rules: [generic, prime, lowPriority]
        )
        #expect(match?.category == .subscriptions)
        #expect(match?.matchedKeyword == "amazon prime")
        #expect(match?.ruleID == prime.id)

        // Misma prioridad: gana la palabra clave más larga.
        let shortRule = CategoryRule(keyword: "cafe", category: .dining, priority: 150)
        let longRule = CategoryRule(keyword: "cafe central", category: .leisure, priority: 150)
        let tieBreak = CategorizationEngine.match(
            merchant: "Café Central",
            concept: "Café con leche",
            amount: TestCalendar.decimal("-4.20"),
            rules: [shortRule, longRule]
        )
        // "cafe central" contiene "cafe" y gana por ser la palabra clave más larga.
        #expect(tieBreak?.matchedKeyword == "cafe central")
        #expect(tieBreak?.category == .leisure)
    }

    @Test("Respeta el rango de importe opcional en valor absoluto")
    func amountRange() {
        let rangeRule = CategoryRule(
            keyword: "amazon",
            category: .subscriptions,
            priority: 300,
            minAmount: TestCalendar.decimal("5"),
            maxAmount: TestCalendar.decimal("20")
        )
        let generic = CategoryRule(keyword: "amazon", category: .shopping, priority: 100)

        let small = CategorizationEngine.categorize(
            merchant: "Amazon Prime",
            concept: "Prime mensual",
            amount: TestCalendar.decimal("-12.99"),
            rules: [generic, rangeRule]
        )
        #expect(small == .subscriptions)

        let big = CategorizationEngine.categorize(
            merchant: "Amazon",
            concept: "Pedido libros",
            amount: TestCalendar.decimal("-59.90"),
            rules: [generic, rangeRule]
        )
        #expect(big == .shopping)

        let belowMinimum = CategorizationEngine.categorize(
            merchant: "Amazon",
            concept: "Amazon small",
            amount: TestCalendar.decimal("-1.99"),
            rules: [generic, rangeRule]
        )
        #expect(belowMinimum == .shopping)
    }

    @Test("Heurística de respaldo cuando ninguna regla coincide")
    func fallback() {
        #expect(
            CategorizationEngine.categorize(
                merchant: nil,
                concept: "NÓMINA marzo",
                amount: TestCalendar.decimal("2350"),
                rules: []
            ) == .income
        )
        #expect(
            CategorizationEngine.categorize(
                merchant: "Luis",
                concept: "Bizum a Luis",
                amount: TestCalendar.decimal("-25"),
                rules: []
            ) == .transfers
        )
        #expect(
            CategorizationEngine.categorize(
                merchant: "CaixaBank",
                concept: "Recibo hipoteca vivienda",
                amount: TestCalendar.decimal("-812.45"),
                rules: []
            ) == .housing
        )
        #expect(
            CategorizationEngine.categorize(
                merchant: "Comercio desconocido",
                concept: "Compra",
                amount: TestCalendar.decimal("-10"),
                rules: []
            ) == .other
        )
    }

    @Test("apply no sobrescribe movimientos con categoría manual")
    func applyRespectsManualCategory() throws {
        let context = try TestStore.makeContext()
        let rules = [CategoryRule(keyword: "netflix", category: .subscriptions, priority: 180)]

        let automatic = TestStore.addTransaction(
            context: context,
            amount: TestCalendar.decimal("-12.99"),
            merchant: "Netflix",
            date: TestCalendar.date(2026, 3, 5)
        )
        #expect(CategorizationEngine.apply(to: automatic, rules: rules) == true)
        #expect(automatic.category == .subscriptions)
        #expect(automatic.isManualCategory == false)

        let manual = TestStore.addTransaction(
            context: context,
            amount: TestCalendar.decimal("-12.99"),
            merchant: "Netflix",
            date: TestCalendar.date(2026, 3, 6),
            category: .leisure,
            isManualCategory: true
        )
        #expect(CategorizationEngine.apply(to: manual, rules: rules) == false)
        #expect(manual.category == .leisure)
    }

    @Test("Recategorizar sin «aplicar siempre» solo cambia ese movimiento")
    func recategorizeSingle() throws {
        let context = try TestStore.makeContext()
        let rules = [CategoryRule(keyword: "lidl", category: .groceries, priority: 150)]
        context.insert(rules[0])

        let first = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-20"), merchant: "Lidl", date: TestCalendar.date(2026, 3, 1))
        let second = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-35"), merchant: "Lidl", date: TestCalendar.date(2026, 3, 8))

        try CategorizationEngine.recategorize(
            transaction: first,
            category: .shopping,
            applyToMerchant: false,
            allTransactions: [first, second],
            rules: rules,
            context: context
        )

        #expect(first.category == .shopping)
        #expect(first.isManualCategory)
        #expect(second.category == .other)
        #expect(second.isManualCategory == false)
        #expect(rules.count == 1)

        let storedRules = try context.fetch(FetchDescriptor<CategoryRule>())
        #expect(storedRules.count == 1)
        #expect(storedRules.first?.category == .groceries)
    }

    @Test("«Aplicar siempre a este comercio» crea o actualiza la regla y recategoriza el histórico")
    func recategorizeWithMerchantRule() throws {
        let context = try TestStore.makeContext()
        let existingRule = CategoryRule(keyword: "mercadona", category: .groceries, priority: 150)
        context.insert(existingRule)
        let rules = [existingRule]

        let first = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-58.40"), merchant: "Mercadona", date: TestCalendar.date(2026, 3, 4))
        let second = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-41.75"), merchant: "Mercadona", concept: "Compra semanal", date: TestCalendar.date(2026, 3, 11))
        let unrelated = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-39.60"), merchant: "Carrefour", date: TestCalendar.date(2026, 3, 8))
        let manualOther = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-12"), merchant: "Mercadona", date: TestCalendar.date(2026, 2, 20), category: .dining, isManualCategory: true)

        try CategorizationEngine.recategorize(
            transaction: first,
            category: .dining,
            applyToMerchant: true,
            allTransactions: [first, second, unrelated, manualOther],
            rules: rules,
            context: context
        )

        #expect(first.category == .dining)
        #expect(second.category == .dining)
        #expect(second.isManualCategory)
        #expect(unrelated.category == .other)
        // El comercio es el mismo, así que también se aplica al histórico manual.
        #expect(manualOther.category == .dining)

        #expect(existingRule.category == .dining)
        #expect(existingRule.isUserCreated)
        #expect(existingRule.priority == 1000)

        let storedRules = try context.fetch(FetchDescriptor<CategoryRule>())
        #expect(storedRules.count == 1)

        // Un comercio nuevo crea una regla persistente con prioridad 1000.
        let newMerchant = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-4.20"), merchant: "Cafetería Central", date: TestCalendar.date(2026, 3, 21))
        try CategorizationEngine.recategorize(
            transaction: newMerchant,
            category: .dining,
            applyToMerchant: true,
            allTransactions: [newMerchant],
            rules: rules,
            context: context
        )
        let allRules = try context.fetch(FetchDescriptor<CategoryRule>())
        #expect(allRules.count == 2)
        let created = allRules.first(where: { $0.normalizedKeyword == "cafeteria central" })
        #expect(created?.category == .dining)
        #expect(created?.priority == 1000)
        #expect(created?.isUserCreated == true)
    }

    @Test("ensureDefaultRules siembra una sola vez")
    func defaultRulesSeededOnce() throws {
        let context = try TestStore.makeContext()
        try CategorizationEngine.ensureDefaultRules(in: context)
        let firstCount = try context.fetchCount(FetchDescriptor<CategoryRule>())
        #expect(firstCount == CategorizationEngine.defaultRuleSeeds().count)
        #expect(firstCount > 40)

        try CategorizationEngine.ensureDefaultRules(in: context)
        let secondCount = try context.fetchCount(FetchDescriptor<CategoryRule>())
        #expect(secondCount == firstCount)

        let rules = try context.fetch(FetchDescriptor<CategoryRule>())
        let result = CategorizationEngine.categorize(
            merchant: "NETFLIX.COM",
            concept: "Cuota mensual",
            amount: TestCalendar.decimal("-12.99"),
            rules: rules
        )
        #expect(result == .subscriptions)
    }

    @Test("Categorización automática a .ai para comandos de IA")
    func automaticAICategorization() throws {
        let context = try TestStore.makeContext()
        try CategorizationEngine.ensureDefaultRules(in: context)
        let rules = try context.fetch(FetchDescriptor<CategoryRule>())

        let _ = TestStore.addTransaction(
            context: context,
            amount: TestCalendar.decimal("-29.99"),
            merchant: "OpenAI",
            date: TestCalendar.date(2026, 6, 15)
        )
        #expect(CategorizationEngine.categorize(
            merchant: "OpenAI",
            concept: "Suscripción ChatGPT Plus",
            amount: TestCalendar.decimal("-29.99"),
            rules: rules
        ) == .ai)

        let _ = TestStore.addTransaction(
            context: context,
            amount: TestCalendar.decimal("-20"),
            merchant: "ChatGPT",
            date: TestCalendar.date(2026, 6, 15)
        )
        #expect(CategorizationEngine.categorize(
            merchant: "ChatGPT",
            concept: "ChatGPT API",
            amount: TestCalendar.decimal("-20"),
            rules: rules
        ) == .ai)

        let _ = TestStore.addTransaction(
            context: context,
            amount: TestCalendar.decimal("-18"),
            merchant: "Anthropic",
            date: TestCalendar.date(2026, 6, 15)
        )
        #expect(CategorizationEngine.categorize(
            merchant: "Anthropic",
            concept: "Claude Pro",
            amount: TestCalendar.decimal("-18"),
            rules: rules
        ) == .ai)
    }

    @Test("aliasMerchantName renombra el cargo y BrandLogoCatalog lo reconoce")
    func aliasMerchantName() throws {
        let context = try TestStore.makeContext()
        // Crear una regla con alias de marca
        let rule = CategoryRule(
            keyword: "restauraciones xyz s.l.",
            category: .dining,
            priority: 1000,
            aliasMerchantName: "McDonald's"
        )
        context.insert(rule)

        // Transaction con cargo bancario genérico
        let transaction = TestStore.addTransaction(
            context: context,
            amount: TestCalendar.decimal("-45.00"),
            merchant: "RESTAURACIONES XYZ S.L.",
            date: TestCalendar.date(2026, 6, 15)
        )

        // Aplicar la regla (esto establece merchantName = alias)
        let result = CategorizationEngine.apply(to: transaction, rules: [rule])
        #expect(result == true)

        // Verifier category
        #expect(transaction.category == .dining)

        // Verificar que merchantName se asignó el alias
        #expect(transaction.merchantName == "McDonald's")

        // Verificar displayTitle muestra la marca
        #expect(transaction.displayTitle == "McDonald's")

        // Verificar BrandLogoCatalog reconocimiento
        let brand = BrandLogoCatalog.brand(for: transaction)
        #expect(brand == .mcdonalds)
    }
}
