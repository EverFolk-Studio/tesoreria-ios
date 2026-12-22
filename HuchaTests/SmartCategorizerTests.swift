import Foundation
import SwiftData
import Testing
@testable import Hucha

@Suite("SmartCategorizer")
@MainActor
struct SmartCategorizerTests {

    @Test("Las reglas explícitas del usuario tienen prioridad incluso con IA activada")
    func userRulesWin() async {
        let rule = CategoryRule(keyword: "gasolinera sur", category: .shopping, priority: 500, isUserCreated: true)
        let result = await SmartCategorizer.categorize(
            merchant: "Gasolinera Sur",
            concept: "Repostaje",
            amount: TestCalendar.decimal("-45.00"),
            rules: [rule],
            enableAI: true
        )
        #expect(result.category == .shopping)
        #expect(result.source == .deterministic)
    }

    @Test("Las palabras clave deterministas del motor base se respetan siempre")
    func deterministicKeywordsWin() async {
        let income = await SmartCategorizer.categorize(
            merchant: nil,
            concept: "NÓMINA marzo",
            amount: TestCalendar.decimal("2350.00"),
            rules: [],
            enableAI: true
        )
        #expect(income.category == .income)
        #expect(income.source == .deterministic)

        let housing = await SmartCategorizer.categorize(
            merchant: "CaixaBank",
            concept: "Recibo hipoteca vivienda",
            amount: TestCalendar.decimal("-812.45"),
            rules: [],
            enableAI: true
        )
        #expect(housing.category == .housing)
        #expect(housing.source == .deterministic)
    }

    @Test("Con la IA desactivada, un movimiento desconocido se queda en Otros")
    func disabledAILeavesOther() async {
        let result = await SmartCategorizer.categorize(
            merchant: "Gasolinera Sur",
            concept: "Repostaje",
            amount: TestCalendar.decimal("-45.00"),
            rules: [],
            enableAI: false
        )
        #expect(result.category == .other)
        #expect(result.source == .unresolved)
    }

    @Test("Con la IA activada y sin Apple Intelligence disponible aplica el fallback heurístico local")
    func fallbackWhenAppleIntelligenceUnavailable() async {
        let result = await SmartCategorizer.categorize(
            merchant: "Gasolinera Sur",
            concept: "Repostaje",
            amount: TestCalendar.decimal("-45.00"),
            rules: [],
            enableAI: true
        )
        if SmartCategorizer.isAppleIntelligenceAvailable {
            // En un dispositivo con Apple Intelligence el modelo local puede resolverlo.
            #expect(result.category == .transport)
            #expect(result.source == .appleIntelligence || result.source == .localFallback)
        } else {
            #expect(result.category == .transport)
            #expect(result.source == .localFallback)
        }

        let dining = await SmartCategorizer.categorize(
            merchant: "Pizzería Roma",
            concept: "Cena",
            amount: TestCalendar.decimal("-32.00"),
            rules: [],
            enableAI: true
        )
        #expect(dining.category == .dining)

        let unknown = await SmartCategorizer.categorize(
            merchant: "Zzzqqq",
            concept: "xyz",
            amount: TestCalendar.decimal("-10.00"),
            rules: [],
            enableAI: true
        )
        #expect(unknown.category == .other)
        #expect(unknown.source == .unresolved)
    }

    @Test("El fallback heurístico reconoce comercios españoles sin reglas explícitas")
    func heuristicRecognizesAcceptableCategories() {
        #expect(SmartCategorizer.heuristicCategory(merchant: "Mercadona", concept: "Compra semanal", amount: TestCalendar.decimal("-58.40")) == .groceries)
        #expect(SmartCategorizer.heuristicCategory(merchant: "Cafetería Central", concept: "Café con leche", amount: TestCalendar.decimal("-4.20")) == .dining)
        #expect(SmartCategorizer.heuristicCategory(merchant: "Parking Centro", concept: "Aparcamiento", amount: TestCalendar.decimal("-2.50")) == .transport)
        #expect(SmartCategorizer.heuristicCategory(merchant: "Farmacia del barrio", concept: "Medicamentos", amount: TestCalendar.decimal("-9.50")) == .health)
        #expect(SmartCategorizer.heuristicCategory(merchant: "Netflix", concept: "Cuota mensual", amount: TestCalendar.decimal("-12.99")) == .subscriptions)
        #expect(SmartCategorizer.heuristicCategory(merchant: "Hotel Sol", concept: "Alojamiento", amount: TestCalendar.decimal("-95.00")) == .travel)
        #expect(SmartCategorizer.heuristicCategory(merchant: "Zzzqqq", concept: "xyz", amount: TestCalendar.decimal("-10.00")) == .other)
    }

    @Test("Recategorizar sin categoría respeta categorías manuales y usa reglas + fallback")
    func recategorizeUncategorizedBatch() async throws {
        let context = try TestStore.makeContext()
        let rules = [CategoryRule(keyword: "netflix", category: .subscriptions, priority: 180)]
        context.insert(rules[0])

        let unknown = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-45.00"), merchant: "Gasolinera Sur", concept: "Repostaje", date: TestCalendar.date(2026, 3, 1))
        let ruled = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-12.99"), merchant: "Netflix", concept: "Cuota mensual", date: TestCalendar.date(2026, 3, 5))
        let manualOther = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-10.00"), merchant: "Zzzqqq", concept: "xyz", date: TestCalendar.date(2026, 3, 6), category: .other, isManualCategory: true)
        let alreadyKnown = TestStore.addTransaction(context: context, amount: TestCalendar.decimal("-20.00"), merchant: "Mercadona", date: TestCalendar.date(2026, 3, 7), category: .groceries)
        try context.save()

        let all = [unknown, ruled, manualOther, alreadyKnown]
        #expect(SmartCategorizer.uncategorizedCount(in: all) == 2)

        let changed = try await SmartCategorizer.recategorizeUncategorized(
            transactions: all,
            rules: rules,
            context: context,
            enableAI: true
        )
        #expect(changed == 2)
        #expect(ruled.category == .subscriptions)
        #expect(ruled.isManualCategory == false)
        #expect(unknown.category == .transport)
        #expect(manualOther.category == .other)
        #expect(manualOther.isManualCategory)
        #expect(alreadyKnown.category == .groceries)
        #expect(SmartCategorizer.uncategorizedCount(in: all) == 0)

        // Con la IA desactivada no se fuerza el fallback heurístico.
        let secondPass = try await SmartCategorizer.recategorizeUncategorized(
            transactions: all,
            rules: rules,
            context: context,
            enableAI: false
        )
        #expect(secondPass == 0)
    }
}
