import Foundation
import SwiftData

/// Periodicidad estimada de un recibo recurrente (luz, agua, alquiler, seguros, impuestos…).
enum BillCadence: String, CaseIterable, Codable, Sendable, Identifiable {
    case monthly
    case bimonthly
    case quarterly
    case annual

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .monthly: return "Mensual"
        case .bimonthly: return "Bimestral"
        case .quarterly: return "Trimestral"
        case .annual: return "Anual"
        }
    }

    var months: Int {
        switch self {
        case .monthly: return 1
        case .bimonthly: return 2
        case .quarterly: return 3
        case .annual: return 12
        }
    }

    /// Rango de días entre cobros que se considera válido para cada periodicidad.
    var intervalRange: ClosedRange<Int> {
        switch self {
        case .monthly: return 25...36
        case .bimonthly: return 55...68
        case .quarterly: return 82...100
        case .annual: return 350...380
        }
    }

    /// Antigüedad máxima del último pago para seguir considerando el recibo activo.
    var maximumAgeDays: Int {
        intervalRange.upperBound + 15
    }
}

/// Próximo recibo estimado a partir del histórico local. Estructura `Sendable`
/// para cruzar fronteras `async` sin exponer modelos SwiftData.
struct UpcomingBill: Sendable, Equatable, Identifiable {
    let id: String
    let merchantName: String
    let category: TransactionCategory
    let estimatedAmount: Decimal
    let expectedDate: Date
    let cadence: BillCadence
    let lastPaidDate: Date
    let lastPaidAmount: Decimal
    let accountName: String?
    let occurrences: Int
}

/// Previsión local de recibos recurrentes: analiza gastos en categorías de recibos
/// (suministros, vivienda, seguros, impuestos, telefonía, comunidad…) y detecta
/// periodicidad mensual, bimestral, trimestral o anual tolerando variaciones de importe de hasta ±40 %.
enum BillForecastEngine: Sendable {
    /// Variación máxima permitida respecto al importe medio (±40 %).
    static let amountVariationLimit = Decimal(string: "0.40")!
    /// Ventana del total previsto que se muestra en Compromisos e Inicio.
    static let forecastWindowDays = 30

    // MARK: - Detección

    /// Devuelve los próximos recibos estimados ordenados por fecha prevista.
    @MainActor
    static func detect(
        from transactions: [Transaction],
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [UpcomingBill] {
        let referenceDay = calendar.startOfDay(for: referenceDate)

        let eligible = transactions.filter { transaction in
            guard transaction.amount < 0, !transaction.isInternalTransfer else { return false }
            if let account = transaction.account, account.kind == .loan { return false }
            guard transaction.category.isRecurringBillCategory else { return false }
            let key = CategorizationEngine.merchantKey(for: transaction)
            return key.count >= 2
        }

        let grouped = Dictionary(grouping: eligible) { CategorizationEngine.merchantKey(for: $0) }
        var bills: [UpcomingBill] = []

        for (merchantKey, group) in grouped {
            if let bill = analyze(
                group: group,
                merchantKey: merchantKey,
                referenceDay: referenceDay,
                calendar: calendar
            ) {
                bills.append(bill)
            }
        }

        return bills.sorted { lhs, rhs in
            if lhs.expectedDate != rhs.expectedDate { return lhs.expectedDate < rhs.expectedDate }
            if lhs.estimatedAmount != rhs.estimatedAmount { return lhs.estimatedAmount > rhs.estimatedAmount }
            return lhs.merchantName < rhs.merchantName
        }
    }

    /// Recibos que vencen dentro de la ventana indicada (por defecto, próximos 30 días).
    @MainActor
    static func upcoming(
        from transactions: [Transaction],
        withinDays days: Int = forecastWindowDays,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [UpcomingBill] {
        let window = windowBounds(days: days, referenceDate: referenceDate, calendar: calendar)
        return detect(from: transactions, referenceDate: referenceDate, calendar: calendar).filter { bill in
            let day = calendar.startOfDay(for: bill.expectedDate)
            return day >= window.start && day <= window.end
        }
    }

    // MARK: - Totales

    /// Suma de importes estimados de los recibos que vencen dentro de la ventana indicada.
    static func totalDue(
        _ bills: [UpcomingBill],
        withinDays days: Int = forecastWindowDays,
        from referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> Decimal {
        let window = windowBounds(days: days, referenceDate: referenceDate, calendar: calendar)
        let total = bills.reduce(Decimal.zero) { partial, bill in
            let day = calendar.startOfDay(for: bill.expectedDate)
            guard day >= window.start && day <= window.end else { return partial }
            return partial + bill.estimatedAmount
        }
        return total.roundedMoney()
    }

    /// Total previsto directamente desde los movimientos para los próximos 30 días.
    @MainActor
    static func totalUpcoming(
        from transactions: [Transaction],
        withinDays days: Int = forecastWindowDays,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> Decimal {
        totalDue(
            upcoming(from: transactions, withinDays: days, referenceDate: referenceDate, calendar: calendar),
            withinDays: days,
            from: referenceDate,
            calendar: calendar
        )
    }

    /// Número de recibos que vencen dentro de la ventana indicada.
    static func countDue(
        _ bills: [UpcomingBill],
        withinDays days: Int = forecastWindowDays,
        from referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        let window = windowBounds(days: days, referenceDate: referenceDate, calendar: calendar)
        return bills.filter { bill in
            let day = calendar.startOfDay(for: bill.expectedDate)
            return day >= window.start && day <= window.end
        }.count
    }

    // MARK: - Análisis interno

    private static func windowBounds(days: Int, referenceDate: Date, calendar: Calendar) -> (start: Date, end: Date) {
        let start = calendar.startOfDay(for: referenceDate)
        let end = calendar.date(byAdding: .day, value: max(0, days), to: start) ?? start
        return (start, end)
    }

    private static func analyze(
        group: [Transaction],
        merchantKey: String,
        referenceDay: Date,
        calendar: Calendar
    ) -> UpcomingBill? {
        let sorted = group.sorted { $0.bookingDate < $1.bookingDate }
        guard sorted.count >= 2 else { return nil }

        // Busca el sufijo más largo (empezando lo más antiguo posible) que tenga
        // intervalos regulares y un importe dentro de ±40 % respecto a su media.
        for start in 0..<(sorted.count - 1) {
            let slice = Array(sorted[start...])
            let days = slice.map { calendar.startOfDay(for: $0.bookingDate) }
            guard let cadence = cadence(for: days, calendar: calendar) else { continue }

            let amounts = slice.map { $0.amount.absoluteValue }
            let count = Decimal(amounts.count)
            let mean = (amounts.reduce(Decimal.zero, +) / count).roundedMoney()
            guard mean > 0 else { continue }
            let tolerance = mean * amountVariationLimit
            guard amounts.allSatisfy({ ($0 - mean).absoluteValue <= tolerance }) else { continue }

            guard let latest = slice.last else { continue }
            let lastDay = calendar.startOfDay(for: latest.bookingDate)
            let daysSinceLast = calendar.dateComponents([.day], from: lastDay, to: referenceDay).day ?? .max
            guard daysSinceLast >= 0, daysSinceLast <= cadence.maximumAgeDays else { continue }

            var expected = calendar.date(byAdding: .month, value: cadence.months, to: lastDay) ?? lastDay
            var safety = 0
            while expected < referenceDay && safety < 24 {
                expected = calendar.date(byAdding: .month, value: cadence.months, to: expected) ?? expected
                safety += 1
            }

            let rawName = latest.merchantName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let displayName = prettyName(rawName.isEmpty ? latest.displayTitle : rawName)
            let lastPaidAmount = latest.amount.absoluteValue.roundedMoney()

            return UpcomingBill(
                id: "\(merchantKey)|\(cadence.rawValue)",
                merchantName: displayName,
                category: latest.category,
                estimatedAmount: mean,
                expectedDate: expected,
                cadence: cadence,
                lastPaidDate: latest.bookingDate,
                lastPaidAmount: lastPaidAmount,
                accountName: latest.account?.displayName,
                occurrences: slice.count
            )
        }
        return nil
    }

    /// Determina la periodicidad si todos los intervalos entre días caen en un mismo rango.
    private static func cadence(for days: [Date], calendar: Calendar) -> BillCadence? {
        guard days.count >= 2 else { return nil }
        var intervals: [Int] = []
        intervals.reserveCapacity(days.count - 1)
        for index in 1..<days.count {
            let interval = calendar.dateComponents([.day], from: days[index - 1], to: days[index]).day ?? 0
            intervals.append(interval)
        }
        for cadence in BillCadence.allCases where intervals.allSatisfy({ cadence.intervalRange.contains($0) }) {
            return cadence
        }
        return nil
    }

    private static func prettyName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Recibo" }
        let letters = trimmed.filter(\.isLetter)
        let isAllCaps = !letters.isEmpty && letters == letters.uppercased() && letters != letters.lowercased()
        guard isAllCaps else { return trimmed }
        return trimmed
            .split(whereSeparator: { $0.isWhitespace })
            .map { token -> String in
                guard let first = token.first else { return String(token) }
                return String(first).uppercased() + String(token.dropFirst()).lowercased()
            }
            .joined(separator: " ")
    }
}
