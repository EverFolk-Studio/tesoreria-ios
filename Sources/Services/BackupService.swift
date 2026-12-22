import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Modelo del backup JSON

struct BackupRule: Codable, Sendable, Equatable {
    var keyword: String
    var category: String
    var priority: Int
    var isUserCreated: Bool
    var aliasMerchantName: String?
    var minAmount: Decimal?
    var maxAmount: Decimal?
}

struct BackupBudget: Codable, Sendable, Equatable {
    var category: String
    var monthlyLimit: Decimal
}

struct BackupLoan: Codable, Sendable, Equatable {
    var id: UUID
    var name: String
    var lender: String
    var initialPrincipal: Decimal
    var outstandingPrincipal: Decimal
    var monthlyPayment: Decimal
    var annualInterestRate: Double
    var startDate: Date
    var endDate: Date?
    var createdAt: Date
    var updatedAt: Date
}

struct BackupPayload: Codable, Sendable, Equatable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var exportedAt: Date
    var rules: [BackupRule]
    var budgets: [BackupBudget]
    var loans: [BackupLoan]
}

struct BackupImportSummary: Sendable, Equatable {
    var rulesAdded: Int = 0
    var rulesUpdated: Int = 0
    var budgetsAdded: Int = 0
    var budgetsUpdated: Int = 0
    var loansAdded: Int = 0
    var loansUpdated: Int = 0
    var skipped: Int = 0

    var summaryText: String {
        "Reglas: \(rulesAdded) nuevas, \(rulesUpdated) actualizadas · Presupuestos: \(budgetsAdded) nuevos, \(budgetsUpdated) actualizados · Préstamos: \(loansAdded) nuevos, \(loansUpdated) actualizados"
    }
}

enum BackupError: LocalizedError {
    case unsupportedSchema(Int)
    case emptyData

    var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version):
            return "El backup usa una versión (\(version)) no compatible con esta app."
        case .emptyData:
            return "El archivo de backup está vacío."
        }
    }
}

// MARK: - Servicio de backup local

/// Exporta e importa copias locales: reglas, presupuestos y préstamos manuales en JSON,
/// y movimientos en CSV. Todo ocurre en el dispositivo.
@MainActor
final class BackupService {

    // MARK: JSON

    func makePayload(context: ModelContext, now: Date = .now) throws -> BackupPayload {
        let rules = try context.fetch(FetchDescriptor<CategoryRule>()).map { rule in
            BackupRule(
                keyword: rule.keyword,
                category: rule.category.rawValue,
                priority: rule.priority,
                isUserCreated: rule.isUserCreated,
                aliasMerchantName: rule.aliasMerchantName,
                minAmount: rule.minAmount,
                maxAmount: rule.maxAmount
            )
        }
        let budgets = try context.fetch(FetchDescriptor<Budget>()).map { budget in
            BackupBudget(category: budget.category.rawValue, monthlyLimit: budget.monthlyLimit)
        }
        let loans = try context.fetch(FetchDescriptor<Loan>())
            .filter { !$0.isAutoLinked && !$0.isDemo }
            .map { loan in
                BackupLoan(
                    id: loan.id,
                    name: loan.name,
                    lender: loan.lender,
                    initialPrincipal: loan.initialPrincipal,
                    outstandingPrincipal: loan.outstandingPrincipal,
                    monthlyPayment: loan.monthlyPayment,
                    annualInterestRate: loan.annualInterestRate,
                    startDate: loan.startDate,
                    endDate: loan.endDate,
                    createdAt: loan.createdAt,
                    updatedAt: loan.updatedAt
                )
            }

        return BackupPayload(
            schemaVersion: BackupPayload.currentSchemaVersion,
            exportedAt: now,
            rules: rules,
            budgets: budgets,
            loans: loans
        )
    }

    func encode(_ payload: BackupPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    func decode(_ data: Data) throws -> BackupPayload {
        guard !data.isEmpty else { throw BackupError.emptyData }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(BackupPayload.self, from: data)
        guard payload.schemaVersion <= BackupPayload.currentSchemaVersion else {
            throw BackupError.unsupportedSchema(payload.schemaVersion)
        }
        return payload
    }

    func exportJSON(context: ModelContext, now: Date = .now) throws -> Data {
        let payload = try makePayload(context: context, now: now)
        return try encode(payload)
    }

    /// Importa un backup fusionando por clave (palabra clave / categoría / id de préstamo).
    @discardableResult
    func importJSON(_ data: Data, context: ModelContext, now: Date = .now) throws -> BackupImportSummary {
        let payload = try decode(data)
        var summary = BackupImportSummary()

        let existingRules = try context.fetch(FetchDescriptor<CategoryRule>())
        for rule in payload.rules {
            let keyword = rule.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !keyword.isEmpty, let category = TransactionCategory(rawValue: rule.category) else {
                summary.skipped += 1
                continue
            }
            let normalized = keyword.foldedForMatching
            if let existing = existingRules.first(where: { $0.normalizedKeyword == normalized }) {
                existing.category = category
                existing.priority = rule.priority
                existing.minAmount = rule.minAmount
                existing.maxAmount = rule.maxAmount
                existing.isUserCreated = existing.isUserCreated || rule.isUserCreated
                existing.aliasMerchantName = rule.aliasMerchantName
                summary.rulesUpdated += 1
            } else {
                context.insert(
                    CategoryRule(
                        keyword: keyword,
                        category: category,
                        priority: rule.priority,
                        isUserCreated: rule.isUserCreated,
                        aliasMerchantName: rule.aliasMerchantName,
                        minAmount: rule.minAmount,
                        maxAmount: rule.maxAmount,
                        createdAt: now
                    )
                )
                summary.rulesAdded += 1
            }
        }

        let existingBudgets = try context.fetch(FetchDescriptor<Budget>())
        for budget in payload.budgets {
            guard let category = TransactionCategory(rawValue: budget.category), budget.monthlyLimit > 0 else {
                summary.skipped += 1
                continue
            }
            if let existing = existingBudgets.first(where: { $0.categoryRaw == budget.category }) {
                existing.monthlyLimit = budget.monthlyLimit.roundedMoney()
                existing.updatedAt = now
                summary.budgetsUpdated += 1
            } else {
                context.insert(
                    Budget(
                        category: category,
                        monthlyLimit: budget.monthlyLimit.roundedMoney(),
                        createdAt: now,
                        updatedAt: now
                    )
                )
                summary.budgetsAdded += 1
            }
        }

        let existingLoans = try context.fetch(FetchDescriptor<Loan>())
        let existingManualLoans = existingLoans.filter { !$0.isAutoLinked }
        for loan in payload.loans {
            let name = loan.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, loan.outstandingPrincipal >= 0, loan.monthlyPayment >= 0, loan.annualInterestRate >= 0 else {
                summary.skipped += 1
                continue
            }
            if let existing = existingManualLoans.first(where: { $0.id == loan.id }) {
                existing.name = name
                existing.lender = loan.lender
                existing.initialPrincipal = loan.initialPrincipal
                existing.outstandingPrincipal = loan.outstandingPrincipal
                existing.monthlyPayment = loan.monthlyPayment
                existing.annualInterestRate = loan.annualInterestRate
                existing.startDate = loan.startDate
                existing.endDate = loan.endDate
                existing.updatedAt = now
                summary.loansUpdated += 1
            } else {
                let newLoan = Loan(
                    id: loan.id,
                    name: name,
                    lender: loan.lender,
                    initialPrincipal: loan.initialPrincipal,
                    outstandingPrincipal: loan.outstandingPrincipal,
                    monthlyPayment: loan.monthlyPayment,
                    annualInterestRate: loan.annualInterestRate,
                    startDate: loan.startDate,
                    endDate: loan.endDate,
                    isAutoLinked: false,
                    isDemo: false,
                    createdAt: loan.createdAt,
                    updatedAt: now
                )
                context.insert(newLoan)
                summary.loansAdded += 1
            }
        }

        try context.save()
        return summary
    }

    // MARK: CSV

    /// CSV de movimientos (UTF-8 con BOM para Excel en español, separador coma, importes con punto decimal).
    func makeCSV(transactions: [Transaction], calendar: Calendar = .current) -> String {
        var lines: [String] = [
            "Fecha,Comercio,Concepto,Importe,Moneda,Categoria,Cuenta,Banco,Traspaso interno"
        ]
        let sorted = transactions.sorted { lhs, rhs in
            if lhs.bookingDate != rhs.bookingDate { return lhs.bookingDate < rhs.bookingDate }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        for transaction in sorted {
            let fields: [String] = [
                EnableBankingDateParser.isoDay(transaction.bookingDate),
                transaction.displayTitle,
                transaction.concept,
                String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), transaction.amount.doubleValue),
                transaction.currencyCode,
                transaction.category.displayName,
                transaction.account?.displayName ?? "",
                transaction.account?.connection?.aspspName ?? "",
                transaction.isInternalTransfer ? "si" : "no"
            ]
            lines.append(fields.map(Self.escapeCSV).joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func escapeCSV(_ field: String) -> String {
        let needsQuoting = field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r")
        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
        return needsQuoting ? "\"\(escaped)\"" : escaped
    }
}

// MARK: - FileDocument para fileExporter / fileImporter

struct BackupJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct TransactionsCSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText, .plainText] }

    var data: Data

    init(csv: String) {
        self.data = Data(csv.utf8)
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
