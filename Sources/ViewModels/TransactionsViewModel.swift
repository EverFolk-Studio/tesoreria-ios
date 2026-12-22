import Foundation
import Observation
import SwiftData

enum TransactionTypeFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case income
    case expense
    case internalTransfer

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: return "Todos"
        case .income: return "Ingresos"
        case .expense: return "Gastos"
        case .internalTransfer: return "Traspasos"
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "list.bullet"
        case .income: return "arrow.down.left"
        case .expense: return "arrow.up.right"
        case .internalTransfer: return "arrow.left.arrow.right"
        }
    }
}

struct TransactionDaySection: Identifiable {
    let day: Date
    let transactions: [Transaction]

    var id: Date { day }
    var total: Decimal {
        transactions.reduce(Decimal.zero) { $0 + $1.amount }.roundedMoney()
    }
}

/// Lógica de la pantalla Movimientos: búsqueda, filtros combinables, agrupación por día y recategorización.
@MainActor
@Observable
final class TransactionsViewModel {
    // MARK: - Filtros

    var searchText = ""
    var selectedAccountID: UUID?
    var selectedCategory: TransactionCategory?
    var selectedType: TransactionTypeFilter = .all
    var isDateFilterEnabled = false
    var dateFrom = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    var dateTo = Date.now

    // MARK: - Estado de UI

    var selectedTransaction: Transaction?
    var lastErrorMessage: String?
    var lastInfoMessage: String?

    var hasActiveFilters: Bool {
        selectedAccountID != nil || selectedCategory != nil || selectedType != .all || isDateFilterEnabled
    }

    var activeFilterCount: Int {
        var count = 0
        if selectedAccountID != nil { count += 1 }
        if selectedCategory != nil { count += 1 }
        if selectedType != .all { count += 1 }
        if isDateFilterEnabled { count += 1 }
        return count
    }

    func resetFilters() {
        selectedAccountID = nil
        selectedCategory = nil
        selectedType = .all
        isDateFilterEnabled = false
        dateFrom = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
        dateTo = Date.now
    }

    // MARK: - Filtrado

    func filteredTransactions(_ transactions: [Transaction], calendar: Calendar = .current) -> [Transaction] {
        let tokens = searchText.foldedForMatching.split(separator: " ").map(String.init)
        let fromDay = isDateFilterEnabled ? calendar.startOfDay(for: dateFrom) : nil
        let toDayExclusive: Date? = {
            guard isDateFilterEnabled else { return nil }
            let endDay = calendar.startOfDay(for: max(dateFrom, dateTo))
            return calendar.date(byAdding: .day, value: 1, to: endDay)
        }()

        let filtered = transactions.filter { transaction in
            if let selectedAccountID, transaction.account?.id != selectedAccountID { return false }
            if let selectedCategory, transaction.category != selectedCategory { return false }

            switch selectedType {
            case .all:
                break
            case .income:
                guard transaction.amount > 0, !transaction.isInternalTransfer else { return false }
            case .expense:
                guard transaction.amount < 0, !transaction.isInternalTransfer else { return false }
            case .internalTransfer:
                guard transaction.isInternalTransfer else { return false }
            }

            if let fromDay, transaction.bookingDate < fromDay { return false }
            if let toDayExclusive, transaction.bookingDate >= toDayExclusive { return false }

            if !tokens.isEmpty {
                let haystack = transaction.searchableText
                for token in tokens where !haystack.contains(token) {
                    return false
                }
            }
            return true
        }

        return filtered.sorted { lhs, rhs in
            if lhs.bookingDate != rhs.bookingDate { return lhs.bookingDate > rhs.bookingDate }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    func groupedByDay(_ transactions: [Transaction], calendar: Calendar = .current) -> [TransactionDaySection] {
        let groups = Dictionary(grouping: transactions) { calendar.startOfDay(for: $0.bookingDate) }
        return groups
            .map { TransactionDaySection(day: $0.key, transactions: $0.value.sorted { $0.bookingDate > $1.bookingDate }) }
            .sorted { $0.day > $1.day }
    }

    /// Totalizador del resultado filtrado (sin traspasos internos ni cuentas de préstamo).
    func resultSummary(_ transactions: [Transaction]) -> MonthSummary {
        var income: Decimal = .zero
        var expenses: Decimal = .zero
        for transaction in transactions where FinancialAnalytics.isCountable(transaction) {
            if transaction.amount > 0 {
                income += transaction.amount
            } else {
                expenses += transaction.amount.absoluteValue
            }
        }
        return MonthSummary(income: income.roundedMoney(), expenses: expenses.roundedMoney())
    }

    // MARK: - Recategorización

    /// Recategoriza un movimiento; si `applyToMerchant` crea/actualiza una regla local persistente.
    @discardableResult
    func recategorize(
        transaction: Transaction,
        category: TransactionCategory,
        applyToMerchant: Bool,
        allTransactions: [Transaction],
        rules: [CategoryRule],
        context: ModelContext
    ) -> Bool {
        lastErrorMessage = nil
        lastInfoMessage = nil
        do {
            try CategorizationEngine.recategorize(
                transaction: transaction,
                category: category,
                applyToMerchant: applyToMerchant,
                allTransactions: allTransactions,
                rules: rules,
                context: context
            )
            let title = transaction.displayTitle
            if applyToMerchant {
                lastInfoMessage = "«\(title)» se guardó como «\(category.displayName)» y se aplicará siempre."
            } else {
                lastInfoMessage = "«\(title)» ahora es «\(category.displayName)»."
            }
            return true
        } catch {
            lastErrorMessage = "No se pudo guardar la categoría: \(error.localizedDescription)"
            return false
        }
    }

    /// Recategoriza usando un alias de marca (nombre comercial visible) y crea/actualiza
    /// una regla persistente que se reaplicará a todos los movimientos pasados y futuros
    /// que coincidan con ese TPV/comercio.
    func recategorizeMerchantAlias(
        transaction: Transaction,
        alias: String,
        category: TransactionCategory,
        allTransactions: [Transaction],
        rules: inout [CategoryRule],
        context: ModelContext
    ) -> Bool {
        lastErrorMessage = nil
        lastInfoMessage = nil
        do {
            try CategorizationEngine.assignMerchantAlias(
                to: transaction,
                alias: alias,
                category: category,
                allTransactions: allTransactions,
                rules: &rules,
                context: context
            )
            let title = transaction.displayTitle
            lastInfoMessage = "«\(title)» ahora mostrará «\(alias)» como marca comercial y se aplicará siempre."
            return true
        } catch {
            lastErrorMessage = "No se pudo asignar el alias de marca: \(error.localizedDescription)"
            return false
        }
    }

    func uncategorizedCount(in transactions: [Transaction]) -> Int {
        SmartCategorizer.uncategorizedCount(in: transactions)
    }

    /// Recategoriza en lote los movimientos sin categoría usando reglas + IA local (con fallback).
    @discardableResult
    func recategorizeUncategorized(
        transactions: [Transaction],
        rules: [CategoryRule],
        context: ModelContext,
        enableAI: Bool
    ) async -> Int {
        lastErrorMessage = nil
        lastInfoMessage = nil
        let pending = SmartCategorizer.uncategorizedCount(in: transactions)
        guard pending > 0 else {
            lastInfoMessage = "No hay movimientos sin categoría."
            return 0
        }
        do {
            let changed = try await SmartCategorizer.recategorizeUncategorized(
                transactions: transactions,
                rules: rules,
                context: context,
                enableAI: enableAI
            )
            lastInfoMessage = changed == 0
                ? "No se pudo asignar categoría a los \(pending) movimientos sin categoría."
                : "Se recategorizaron \(changed) de \(pending) movimientos sin categoría."
            return changed
        } catch {
            lastErrorMessage = "No se pudieron recategorizar los movimientos: \(error.localizedDescription)"
            return 0
        }
    }

    func clearMessages() {
        lastErrorMessage = nil
        lastInfoMessage = nil
    }

    static func dayTitle(for date: Date, calendar: Calendar = .current, now: Date = .now) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Hoy" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Ayer"
        }
        return HuchaFormat.dayMonthYear(date)
    }
}
