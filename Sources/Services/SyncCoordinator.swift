import Foundation
import SwiftData
import Observation
import WidgetKit

enum SyncReason: Sendable {
    case manual
    case launch
    case background
}

enum SyncError: LocalizedError {
    case missingCredentials

    var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "Configura Enable Banking en Ajustes para sincronizar tus bancos."
        }
    }
}

/// Orquesta la sincronización de cuentas y movimientos (Enable Banking + Modo Demo),
/// el post-procesado local (categorías, traspasos, suscripciones, préstamos) y el widget.
@MainActor
@Observable
final class SyncCoordinator {
    private(set) var isSyncing = false
    private(set) var lastSyncDate: Date?
    private(set) var lastError: String?
    private(set) var progressMessage: String?
    private(set) var lastNewTransactionsCount = 0

    @ObservationIgnored private let keychain: KeychainService

    init(keychain: KeychainService = KeychainService()) {
        self.keychain = keychain
    }

    /// Sincroniza todas las conexiones activas y devuelve el nº de movimientos nuevos.
    @discardableResult
    func syncAll(
        context: ModelContext,
        reason: SyncReason = .manual,
        referenceDate: Date = .now
    ) async -> Int {
        guard !isSyncing else { return 0 }
        isSyncing = true
        lastError = nil
        progressMessage = "Preparando sincronización…"
        defer {
            isSyncing = false
            progressMessage = nil
        }

        var newCount = 0
        var errors: [String] = []

        do {
            let connections = try context.fetch(FetchDescriptor<BankConnection>())
            let rules = try context.fetch(FetchDescriptor<CategoryRule>())
            let activeReal = connections.filter { !$0.isDemo && !$0.isRevoked && $0.canSync }
            let expiredReal = connections.filter { !$0.isDemo && !$0.isRevoked && !$0.canSync }

            if !expiredReal.isEmpty {
                errors.append("Hay \(expiredReal.count) conexión(es) con el consentimiento caducado. Reautoriza en Ajustes.")
            }

            if !activeReal.isEmpty {
                guard let applicationId = keychain.applicationId, let privateKeyPEM = keychain.privateKeyPEM else {
                    throw SyncError.missingCredentials
                }
                let client = EnableBankingClient(applicationId: applicationId, privateKeyPEM: privateKeyPEM)
                for connection in activeReal {
                    do {
                        let added = try await sync(
                            connection: connection,
                            client: client,
                            rules: rules,
                            context: context,
                            referenceDate: referenceDate
                        )
                        newCount += added
                    } catch {
                        errors.append("\(connection.aspspName): \(error.localizedDescription)")
                    }
                }
            }

            // Las conexiones demo no tienen red: solo actualizamos la fecha de última sincronización.
            for connection in connections where connection.isDemo && connection.canSync {
                connection.lastSyncedAt = referenceDate
            }

            try postProcess(context: context, referenceDate: referenceDate)
            try context.save()
            lastSyncDate = referenceDate
        } catch {
            errors.append(error.localizedDescription)
        }

        lastError = errors.isEmpty ? nil : errors.joined(separator: "\n")
        lastNewTransactionsCount = newCount
        refreshWidgetSummary(context: context)
        return newCount
    }

    // MARK: - Enable Banking

    private func sync(
        connection: BankConnection,
        client: EnableBankingClient,
        rules: [CategoryRule],
        context: ModelContext,
        referenceDate: Date
    ) async throws -> Int {
        progressMessage = "Sincronizando \(connection.aspspName)…"
        let calendar = Calendar.current
        var newCount = 0

        for account in connection.accounts {
            guard let uid = account.externalUID, !uid.isEmpty else { continue }

            // 1. Saldos
            do {
                let balances = try await client.fetchBalances(accountUID: uid)
                let response = EnableBankingBalancesResponse(balances: balances)
                if let preferred = response.preferredBalance() {
                    account.balance = preferred.decimalValue
                    let type = (preferred.balanceType ?? "").uppercased()
                    if ["ITAV", "CLAV", "OPAV", "FWAV"].contains(type) {
                        account.availableBalance = preferred.decimalValue
                    }
                    account.balanceUpdatedAt = preferred.referenceDateValue ?? referenceDate
                }
            } catch {
                lastError = "\(connection.aspspName) · \(account.displayName): \(error.localizedDescription)"
            }

            // 2. Movimientos
            do {
                let today = calendar.startOfDay(for: referenceDate)
                let defaultFrom = calendar.date(byAdding: .day, value: -90, to: today) ?? today
                let lastKnown = account.transactions.map(\.bookingDate).max()
                let dateFrom: Date
                if let lastKnown, let overlap = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: lastKnown)) {
                    dateFrom = min(overlap, today)
                } else {
                    dateFrom = defaultFrom
                }

                let remoteTransactions = try await client.fetchAllTransactions(
                    accountUID: uid,
                    dateFrom: dateFrom,
                    dateTo: referenceDate
                )

                let existingByExternal = Dictionary(
                    account.transactions.compactMap { transaction -> (String, Transaction)? in
                        guard let externalId = transaction.externalId else { return nil }
                        return (externalId, transaction)
                    },
                    uniquingKeysWith: { first, _ in first }
                )

                for dto in remoteTransactions {
                    let signedAmount = dto.signedAmount
                    guard signedAmount != 0 else { continue }
                    let externalId = dto.externalIdentifier ?? Self.fallbackExternalId(accountUID: uid, dto: dto)
                    let merchant = dto.primaryPartyName
                    let remittance = dto.remittanceText
                    let category = CategorizationEngine.categorize(
                        merchant: merchant,
                        concept: remittance,
                        amount: signedAmount,
                        rules: rules
                    )

                    if let existing = existingByExternal[externalId] {
                        existing.amount = signedAmount
                        existing.bookingDate = dto.resolvedBookingDate
                        existing.valueDate = EnableBankingDateParser.parse(dto.valueDate)
                        existing.creditorName = dto.creditorName
                        existing.debtorName = dto.debtorName
                        existing.remittance = remittance
                        if existing.merchantName == nil { existing.merchantName = merchant }
                        existing.statusRaw = dto.status
                        if !existing.isManualCategory {
                            existing.categoryRaw = category.rawValue
                        }
                    } else {
                        let transaction = Transaction(
                            externalId: externalId,
                            bookingDate: dto.resolvedBookingDate,
                            valueDate: EnableBankingDateParser.parse(dto.valueDate),
                            amount: signedAmount,
                            currencyCode: dto.currencyCode,
                            creditorName: dto.creditorName,
                            debtorName: dto.debtorName,
                            remittance: remittance,
                            merchantName: merchant,
                            category: category,
                            statusRaw: dto.status,
                            importedAt: referenceDate
                        )
                        context.insert(transaction)
                        transaction.account = account
                        newCount += 1
                    }
                }
            } catch {
                lastError = "\(connection.aspspName) · \(account.displayName): \(error.localizedDescription)"
            }
        }

        connection.lastSyncedAt = referenceDate
        return newCount
    }

    private static func fallbackExternalId(accountUID: String, dto: EnableBankingTransaction) -> String {
        let day = EnableBankingDateParser.isoDay(dto.resolvedBookingDate)
        let amount = "\(dto.signedAmount.roundedMoney())"
        let concept = String(dto.remittanceText.foldedForMatching.prefix(40))
        return "auto:\(accountUID):\(day):\(amount):\(concept)"
    }

    // MARK: - Post-procesado local

    func postProcess(context: ModelContext, referenceDate: Date = .now) throws {
        let transactions = try context.fetch(FetchDescriptor<Transaction>())
        let accounts = try context.fetch(FetchDescriptor<BankAccount>())
        let rules = try context.fetch(FetchDescriptor<CategoryRule>())
        let subscriptions = try context.fetch(FetchDescriptor<SubscriptionItem>())
        let loans = try context.fetch(FetchDescriptor<Loan>())

        // Categorización automática (respeta categorías manuales).
        for transaction in transactions where !transaction.isManualCategory {
            CategorizationEngine.apply(to: transaction, rules: rules)
        }

        // Traspasos internos entre cuentas propias.
        InternalTransferDetector.recompute(transactions: transactions)

        // Suscripciones recurrentes.
        try SubscriptionDetector.sync(
            transactions: transactions,
            existing: subscriptions,
            context: context,
            referenceDate: referenceDate
        )

        // Vínculo automático de cuotas con préstamos manuales.
        for loan in loans where !loan.isAutoLinked {
            LoanPaymentLinker.autoLink(for: loan, among: transactions, now: referenceDate)
        }

        // Préstamos/tarjetas expuestos por PSD2.
        LoanAutoSync.sync(accounts: accounts, existingLoans: loans, context: context, referenceDate: referenceDate)
        try context.save()
    }

    // MARK: - Widget

    /// Recalcula el resumen agregado del widget (sin datos sensibles) y recarga sus timelines.
    func refreshWidgetSummary(context: ModelContext, isDiscreet: Bool? = nil) {
        do {
            let accounts = try context.fetch(FetchDescriptor<BankAccount>())
            let transactions = try context.fetch(FetchDescriptor<Transaction>())
            let connections = try context.fetch(FetchDescriptor<BankConnection>())
            let subscriptions = try context.fetch(FetchDescriptor<SubscriptionItem>())

            let liquidity = FinancialAnalytics.liquidity(of: accounts)
            let month = FinancialAnalytics.monthSummary(transactions: transactions, month: .now)
            let nextSubscription = subscriptions
                .filter { !$0.isDismissed }
                .sorted { $0.nextChargeDate < $1.nextChargeDate }
                .first
            let discreet = isDiscreet ?? UserDefaults.standard.bool(forKey: AppStorageKeys.widgetDiscreet)

            let summary = SharedWidgetSummary(
                totalLiquidity: liquidity,
                monthIncome: month.income,
                monthExpenses: month.expenses,
                nextSubscriptionName: nextSubscription?.merchantName,
                nextSubscriptionAmount: nextSubscription?.amount,
                nextSubscriptionDate: nextSubscription?.nextChargeDate,
                currencyCode: "EUR",
                isDiscreet: discreet,
                bankCount: connections.filter { !$0.isRevoked }.count,
                updatedAt: .now
            )
            SharedWidgetStore.save(summary)
            WidgetCenter.shared.reloadTimelines(ofKind: SharedWidgetStore.widgetKind)
        } catch {
            lastError = error.localizedDescription
        }
    }
}
