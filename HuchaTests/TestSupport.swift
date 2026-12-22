import Foundation
import SwiftData
@testable import Hucha

/// Calendario y fechas deterministas en UTC para los tests del motor financiero.
enum TestCalendar {
    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 10) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: 0, second: 0)
        return utc.date(from: components)!
    }

    static func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }
}

/// Contenedor SwiftData en memoria (nunca toca disco) para los tests.
@MainActor
enum TestStore {
    static func makeContext() throws -> ModelContext {
        let schema = Schema([
            BankConnection.self,
            BankAccount.self,
            Transaction.self,
            CategoryRule.self,
            Budget.self,
            SubscriptionItem.self,
            Loan.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        return ModelContext(container)
    }

    @discardableResult
    static func addConnection(
        context: ModelContext,
        name: String = "BBVA",
        isDemo: Bool = false,
        consentValidUntil: Date = Date().addingTimeInterval(60 * 60 * 24 * 90)
    ) -> BankConnection {
        let connection = BankConnection(
            aspspName: name,
            sessionId: "session-\(name)",
            consentValidUntil: consentValidUntil,
            isDemo: isDemo
        )
        context.insert(connection)
        return connection
    }

    @discardableResult
    static func addAccount(
        context: ModelContext,
        name: String,
        type: String = "CACC",
        balance: Decimal = .zero,
        externalUID: String? = nil,
        connection: BankConnection? = nil
    ) -> BankAccount {
        let account = BankAccount(
            externalUID: externalUID ?? "uid-\(name)-\(UUID().uuidString.prefix(6))",
            name: name,
            currencyCode: "EUR",
            cashAccountTypeRaw: type,
            balance: balance
        )
        context.insert(account)
        account.connection = connection
        return account
    }

    @discardableResult
    static func addTransaction(
        context: ModelContext,
        account: BankAccount? = nil,
        amount: Decimal,
        merchant: String,
        concept: String = "",
        date: Date,
        category: TransactionCategory = .other,
        isInternalTransfer: Bool = false,
        isManualCategory: Bool = false,
        externalId: String? = nil
    ) -> Transaction {
        let transaction = Transaction(
            externalId: externalId ?? "tx-\(UUID().uuidString)",
            bookingDate: date,
            valueDate: date,
            amount: amount,
            currencyCode: "EUR",
            creditorName: amount < 0 ? merchant : nil,
            debtorName: amount > 0 ? merchant : nil,
            remittance: concept.isEmpty ? merchant : concept,
            merchantName: merchant,
            category: category,
            isInternalTransfer: isInternalTransfer,
            isManualCategory: isManualCategory
        )
        context.insert(transaction)
        transaction.account = account
        return transaction
    }
}
