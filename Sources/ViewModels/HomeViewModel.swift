import Foundation
import Observation

struct HomeAlert: Identifiable, Equatable {
    enum Kind: Equatable {
        case consentExpiring
        case consentExpired
        case subscriptionSoon
    }

    let id: String
    let kind: Kind
    let title: String
    let message: String

    var systemImage: String {
        switch kind {
        case .consentExpiring: return "clock.badge.exclamationmark.fill"
        case .consentExpired: return "exclamationmark.triangle.fill"
        case .subscriptionSoon: return "calendar.badge.clock"
        }
    }
}

/// Lógica de la pantalla Inicio: filtro por banco, mazo de tarjetas, movimientos recientes y alertas.
@MainActor
@Observable
final class HomeViewModel {
    static let recentLimit = 8

    /// Banco seleccionado en las pills horizontales (`nil` = Todos).
    var selectedConnectionID: UUID?
    var showsAllRecent = false
    private(set) var expandedConnectionIDs: Set<UUID> = []

    // MARK: - Conexiones y tarjetas

    func activeConnections(_ connections: [BankConnection]) -> [BankConnection] {
        connections
            .filter { !$0.isRevoked && !$0.accounts.isEmpty }
            .sorted { lhs, rhs in
                if lhs.liquidBalance != rhs.liquidBalance { return lhs.liquidBalance > rhs.liquidBalance }
                return lhs.aspspName.localizedCaseInsensitiveCompare(rhs.aspspName) == .orderedAscending
            }
    }

    func selectConnection(_ id: UUID?) {
        selectedConnectionID = id
        showsAllRecent = false
    }

    /// Si el banco seleccionado deja de existir, vuelve a "Todos".
    func reconcileSelection(with connections: [BankConnection]) {
        guard let selectedConnectionID else { return }
        if !connections.contains(where: { $0.id == selectedConnectionID && !$0.isRevoked }) {
            self.selectedConnectionID = nil
        }
    }

    func isExpanded(_ connectionID: UUID) -> Bool {
        expandedConnectionIDs.contains(connectionID)
    }

    func toggleExpanded(_ connectionID: UUID) {
        if expandedConnectionIDs.contains(connectionID) {
            expandedConnectionIDs.remove(connectionID)
        } else {
            expandedConnectionIDs.insert(connectionID)
        }
    }

    func accounts(for connection: BankConnection) -> [BankAccount] {
        connection.sortedAccounts
    }

    // MARK: - Movimientos recientes

    /// Movimientos recientes (excluye cuentas de préstamo y traspasos internos).
    func recentTransactions(
        _ transactions: [Transaction],
        connections: [BankConnection],
        selectedBankID: UUID?
    ) -> [Transaction] {
        let filtered = transactions.filter { transaction in
            guard transaction.amount != 0 else { return false }
            guard let account = transaction.account else { return false }
            if account.kind == .loan { return false }
            if transaction.isInternalTransfer { return false }
            if let selectedBankID {
                return account.connection?.id == selectedBankID
            }
            return true
        }
        return filtered.sorted { lhs, rhs in
            if lhs.bookingDate != rhs.bookingDate { return lhs.bookingDate > rhs.bookingDate }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    func visibleRecentTransactions(
        _ transactions: [Transaction],
        selectedBankID: UUID?
    ) -> [Transaction] {
        if showsAllRecent { return transactions }
        return Array(transactions.prefix(Self.recentLimit))
    }

    // MARK: - Alertas

    func alerts(
        connections: [BankConnection],
        subscriptions: [SubscriptionItem],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [HomeAlert] {
        var result: [HomeAlert] = []

        for connection in connections where !connection.isRevoked {
            switch connection.consentStatus(asOf: now, calendar: calendar) {
            case .expired(let daysAgo):
                result.append(
                    HomeAlert(
                        id: "consent-expired-\(connection.id.uuidString)",
                        kind: .consentExpired,
                        title: "\(connection.aspspName): consentimiento caducado",
                        message: daysAgo <= 1
                            ? "Vuelve a autorizar el acceso de solo lectura para seguir sincronizando."
                            : "Caducó hace \(daysAgo) días. Reautoriza para seguir sincronizando."
                    )
                )
            case .expiringSoon(let days):
                result.append(
                    HomeAlert(
                        id: "consent-soon-\(connection.id.uuidString)",
                        kind: .consentExpiring,
                        title: "\(connection.aspspName): consentimiento caduca pronto",
                        message: days <= 0
                            ? "Caduca hoy. Reautoriza desde Ajustes para no perder la sincronización."
                            : "Caduca en \(days) \(days == 1 ? "día" : "días"). Reautoriza desde Ajustes."
                    )
                )
            case .active:
                break
            }
        }

        let today = calendar.startOfDay(for: now)
        for item in subscriptions where !item.isDismissed {
            let chargeDay = calendar.startOfDay(for: item.nextChargeDate)
            let days = calendar.dateComponents([.day], from: today, to: chargeDay).day ?? 0
            guard days >= 0, days <= 7 else { continue }
            let amountText = HuchaFormat.currency(item.amount, currencyCode: "EUR")
            let when: String
            switch days {
            case 0: when = "hoy"
            case 1: when = "mañana"
            default: when = "en \(days) días"
            }
            result.append(
                HomeAlert(
                    id: "subscription-\(item.id.uuidString)",
                    kind: .subscriptionSoon,
                    title: "\(item.merchantName) se cobra \(when)",
                    message: "Próximo cobro estimado: \(amountText) (\(item.cadence.displayName.lowercased()))."
                )
            )
        }

        return result.sorted { lhs, rhs in
            let lhsPriority = lhs.kind == .subscriptionSoon ? 1 : 0
            let rhsPriority = rhs.kind == .subscriptionSoon ? 1 : 0
            if lhsPriority != rhsPriority { return lhsPriority < rhsPriority }
            return lhs.title < rhs.title
        }
    }

    // MARK: - Próximos recibos (resumen rápido)

    /// Recibos más cercanos que vencen en los próximos 30 días (por defecto, los 3 primeros).
    func upcomingBills(
        from transactions: [Transaction],
        now: Date = .now,
        calendar: Calendar = .current,
        withinDays days: Int = BillForecastEngine.forecastWindowDays,
        limit: Int = 3
    ) -> [UpcomingBill] {
        let upcoming = BillForecastEngine.upcoming(
            from: transactions,
            withinDays: days,
            referenceDate: now,
            calendar: calendar
        )
        return Array(upcoming.prefix(max(0, limit)))
    }

    /// Total previsto de recibos para los próximos 30 días.
    func upcomingBillsTotal(
        from transactions: [Transaction],
        now: Date = .now,
        calendar: Calendar = .current,
        withinDays days: Int = BillForecastEngine.forecastWindowDays
    ) -> Decimal {
        BillForecastEngine.totalUpcoming(
            from: transactions,
            withinDays: days,
            referenceDate: now,
            calendar: calendar
        )
    }

    // MARK: - Préstamos (resumen rápido)

    func sortedLoans(_ loans: [Loan]) -> [Loan] {
        loans.sorted { lhs, rhs in
            let lhsSummary = lhs.summary
            let rhsSummary = rhs.summary
            if lhsSummary.isPaidOff != rhsSummary.isPaidOff { return !lhsSummary.isPaidOff }
            if lhsSummary.effectiveOutstandingPrincipal != rhsSummary.effectiveOutstandingPrincipal {
                return lhsSummary.effectiveOutstandingPrincipal > rhsSummary.effectiveOutstandingPrincipal
            }
            return lhs.name < rhs.name
        }
    }

    func totalDebt(_ loans: [Loan]) -> Decimal {
        loans.reduce(Decimal.zero) { $0 + ($1.summary.isPaidOff ? .zero : $1.summary.effectiveOutstandingPrincipal) }.roundedMoney()
    }

    func nextLoanPayment(_ loans: [Loan], after now: Date = .now) -> (loan: Loan, date: Date, amount: Decimal)? {
        let upcoming = loans.compactMap { loan -> (Loan, Date, Decimal)? in
            let summary = loan.summary
            guard !summary.isPaidOff, let date = summary.nextPaymentDate, summary.monthlyPayment > 0 else { return nil }
            return (loan, date, summary.monthlyPayment)
        }
        return upcoming
            .sorted { lhs, rhs in
                let lhsFuture = lhs.1 >= now
                let rhsFuture = rhs.1 >= now
                if lhsFuture != rhsFuture { return lhsFuture }
                return lhs.1 < rhs.1
            }
            .first
            .map { (loan: $0.0, date: $0.1, amount: $0.2) }
    }
}
