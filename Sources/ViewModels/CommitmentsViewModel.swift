import Foundation
import Observation
import SwiftData

enum BudgetStatus: Equatable, Sendable {
    case ok
    case warning
    case exceeded

    var label: String {
        switch self {
        case .ok: return "En buen camino"
        case .warning: return "Cerca del límite"
        case .exceeded: return "Límite superado"
        }
    }
}

struct BudgetProgress: Identifiable, Equatable, Sendable {
    let id: UUID
    let category: TransactionCategory
    let limit: Decimal
    let spent: Decimal

    var remaining: Decimal {
        (limit - spent).roundedMoney()
    }

    /// Proporción gastada sin recortar (puede superar 1).
    var ratio: Double {
        guard limit > 0 else { return 0 }
        return spent.doubleValue / limit.doubleValue
    }

    /// Proporción para dibujar la barra (0...1).
    var clampedRatio: Double {
        min(1, max(0, ratio))
    }

    var percent: Int {
        Int((ratio * 100).rounded())
    }

    var status: BudgetStatus {
        if ratio >= 1 { return .exceeded }
        if ratio >= 0.8 { return .warning }
        return .ok
    }

    /// Texto de aviso formateado por la vista (la formateación monetaria es @MainActor).
    func alertText(excessText: String) -> String? {
        switch status {
        case .ok: return nil
        case .warning: return "Has consumido el \(percent) % del presupuesto."
        case .exceeded: return "Superado en \(excessText) (\(percent) %)."
        }
    }
}

/// Lógica de Compromisos: suscripciones detectadas + presupuestos mensuales y gráficos.
@MainActor
@Observable
final class CommitmentsViewModel {
    enum Segment: String, CaseIterable, Identifiable {
        case subscriptions
        case bills
        case budgets

        var id: String { rawValue }

        var title: String {
            switch self {
            case .subscriptions: return "Suscripciones"
            case .bills: return "Recibos"
            case .budgets: return "Presupuestos"
            }
        }

        var systemImage: String {
            switch self {
            case .subscriptions: return "arrow.triangle.2.circlepath"
            case .bills: return "calendar.badge.clock"
            case .budgets: return "chart.pie.fill"
            }
        }
    }

    var selectedSegment: Segment = .subscriptions
    var showDismissed = false

    // MARK: - Editor de presupuesto

    var isPresentingBudgetEditor = false
    var editingBudgetID: UUID?
    var budgetCategory: TransactionCategory = .groceries
    var budgetLimitText = ""
    var errorMessage: String?

    // MARK: - Suscripciones

    func activeSubscriptions(_ items: [SubscriptionItem]) -> [SubscriptionItem] {
        items
            .filter { !$0.isDismissed }
            .sorted { lhs, rhs in
                if lhs.nextChargeDate != rhs.nextChargeDate { return lhs.nextChargeDate < rhs.nextChargeDate }
                return lhs.merchantName < rhs.merchantName
            }
    }

    func dismissedSubscriptions(_ items: [SubscriptionItem]) -> [SubscriptionItem] {
        items
            .filter { $0.isDismissed }
            .sorted { $0.merchantName < $1.merchantName }
    }

    func monthlyTotal(_ items: [SubscriptionItem]) -> Decimal {
        SubscriptionDetector.monthlyTotal(of: items)
    }

    func annualTotal(_ items: [SubscriptionItem]) -> Decimal {
        SubscriptionDetector.annualTotal(of: items)
    }

    func upcomingCount(_ items: [SubscriptionItem], withinDays days: Int = 7, now: Date = .now, calendar: Calendar = .current) -> Int {
        let today = calendar.startOfDay(for: now)
        return items.filter { item in
            guard !item.isDismissed else { return false }
            let chargeDay = calendar.startOfDay(for: item.nextChargeDate)
            let delta = calendar.dateComponents([.day], from: today, to: chargeDay).day ?? .max
            return delta >= 0 && delta <= days
        }.count
    }

    /// Descartar una suscripción (o restaurarla). No vuelve a aparecer hasta que cambie su firma detectada.
    func setDismissed(_ item: SubscriptionItem, dismissed: Bool, context: ModelContext) {
        item.isDismissed = dismissed
        item.updatedAt = .now
        do {
            try context.save()
        } catch {
            errorMessage = "No se pudo actualizar la suscripción: \(error.localizedDescription)"
        }
    }

    /// Vuelve a ejecutar la detección local con los movimientos actuales.
    @discardableResult
    func refreshSubscriptions(transactions: [Transaction], existing: [SubscriptionItem], context: ModelContext) -> Bool {
        do {
            try SubscriptionDetector.sync(transactions: transactions, existing: existing, context: context)
            errorMessage = nil
            return true
        } catch {
            errorMessage = "No se pudieron analizar las suscripciones: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Previsión de recibos

    /// Próximos recibos estimados (luz, agua, alquiler, seguros, impuestos…) ordenados por fecha.
    func upcomingBills(
        from transactions: [Transaction],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [UpcomingBill] {
        BillForecastEngine.detect(from: transactions, referenceDate: now, calendar: calendar)
    }

    /// Total previsto de recibos para los próximos 30 días.
    func upcomingBillsTotal(
        _ bills: [UpcomingBill],
        now: Date = .now,
        calendar: Calendar = .current,
        withinDays days: Int = BillForecastEngine.forecastWindowDays
    ) -> Decimal {
        BillForecastEngine.totalDue(bills, withinDays: days, from: now, calendar: calendar)
    }

    func billsDueSoonCount(
        _ bills: [UpcomingBill],
        now: Date = .now,
        calendar: Calendar = .current,
        withinDays days: Int = BillForecastEngine.forecastWindowDays
    ) -> Int {
        BillForecastEngine.countDue(bills, withinDays: days, from: now, calendar: calendar)
    }

    // MARK: - Presupuestos

    func budgetProgress(
        budgets: [Budget],
        transactions: [Transaction],
        month: Date = .now,
        calendar: Calendar = .current
    ) -> [BudgetProgress] {
        let spending = Dictionary(
            uniqueKeysWithValues: FinancialAnalytics.spendingByCategory(transactions: transactions, month: month, calendar: calendar)
                .map { ($0.category, $0.amount) }
        )
        return budgets.map { budget in
            BudgetProgress(
                id: budget.id,
                category: budget.category,
                limit: budget.monthlyLimit,
                spent: spending[budget.category, default: .zero]
            )
        }
        .sorted { lhs, rhs in
            if lhs.ratio != rhs.ratio { return lhs.ratio > rhs.ratio }
            return lhs.category.displayName < rhs.category.displayName
        }
    }

    func totalBudgeted(_ progress: [BudgetProgress]) -> Decimal {
        progress.reduce(Decimal.zero) { $0 + $1.limit }.roundedMoney()
    }

    func totalSpentAgainstBudgets(_ progress: [BudgetProgress]) -> Decimal {
        progress.reduce(Decimal.zero) { $0 + $1.spent }.roundedMoney()
    }

    var categoriesAvailableForNewBudget: [TransactionCategory] {
        TransactionCategory.allCases.filter { $0 != .income && $0 != .transfers && $0 != .savings }
    }

    func beginAddingBudget(existingBudgets: [Budget]) {
        editingBudgetID = nil
        errorMessage = nil
        let used = Set(existingBudgets.map(\.category))
        budgetCategory = categoriesAvailableForNewBudget.first(where: { !used.contains($0) }) ?? .other
        budgetLimitText = ""
        isPresentingBudgetEditor = true
    }

    func beginEditingBudget(_ budget: Budget) {
        editingBudgetID = budget.id
        errorMessage = nil
        budgetCategory = budget.category
        budgetLimitText = HuchaFormat.plainDecimalString(budget.monthlyLimit)
        isPresentingBudgetEditor = true
    }

    func cancelBudgetEditor() {
        isPresentingBudgetEditor = false
        editingBudgetID = nil
        errorMessage = nil
    }

    /// Crea o actualiza el presupuesto. Si la categoría ya tiene presupuesto, lo actualiza.
    @discardableResult
    func saveBudget(budgets: [Budget], context: ModelContext, now: Date = .now) -> Bool {
        guard let limit = DecimalInput.parse(budgetLimitText), limit > 0 else {
            errorMessage = "Introduce un límite mensual mayor que 0 (por ejemplo, 350,00)."
            return false
        }
        let rounded = limit.roundedMoney()

        if let editingBudgetID, let existing = budgets.first(where: { $0.id == editingBudgetID }) {
            existing.category = budgetCategory
            existing.monthlyLimit = rounded
            existing.updatedAt = now
        } else if let duplicate = budgets.first(where: { $0.category == budgetCategory }) {
            // Un presupuesto por categoría: si ya existe, se actualiza el límite.
            duplicate.monthlyLimit = rounded
            duplicate.updatedAt = now
        } else {
            context.insert(
                Budget(category: budgetCategory, monthlyLimit: rounded, createdAt: now, updatedAt: now)
            )
        }

        do {
            try context.save()
            isPresentingBudgetEditor = false
            editingBudgetID = nil
            errorMessage = nil
            return true
        } catch {
            errorMessage = "No se pudo guardar el presupuesto: \(error.localizedDescription)"
            return false
        }
    }

    func deleteBudget(_ budget: Budget, context: ModelContext) {
        context.delete(budget)
        do {
            try context.save()
        } catch {
            errorMessage = "No se pudo eliminar el presupuesto: \(error.localizedDescription)"
        }
    }

    // MARK: - Gráficos

    func monthlyTotals(transactions: [Transaction], months: Int = 6, now: Date = .now, calendar: Calendar = .current) -> [MonthlyTotal] {
        FinancialAnalytics.monthlyTotals(transactions: transactions, months: months, endingAt: now, calendar: calendar)
    }

    func spendingByCategory(transactions: [Transaction], month: Date = .now, calendar: Calendar = .current) -> [CategorySpend] {
        FinancialAnalytics.spendingByCategory(transactions: transactions, month: month, calendar: calendar)
    }

    /// Categorías con gasto este mes (usadas para colorear/etiquetar el gráfico).
    func categorySpendsMatchingBudgets(
        budgets: [Budget],
        transactions: [Transaction],
        month: Date = .now,
        calendar: Calendar = .current
    ) -> [CategorySpend] {
        let budgetedCategories = Set(budgets.map(\.category))
        return spendingByCategory(transactions: transactions, month: month, calendar: calendar)
            .filter { budgetedCategories.contains($0.category) }
    }
}
