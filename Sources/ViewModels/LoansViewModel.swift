import Foundation
import Observation
import SwiftData

/// Lógica de Préstamos y Deudas: alta/edición manual, vinculación de cuotas bancarias y amortización.
@MainActor
@Observable
final class LoansViewModel {
    // MARK: - Editor

    var isPresentingEditor = false
    var editingLoanID: UUID?
    var name = ""
    var lender = ""
    var outstandingText = ""
    var initialText = ""
    var monthlyPaymentText = ""
    var interestText = ""
    var startDate: Date = .now
    var hasEndDate = false
    var endDate: Date = Calendar.current.date(byAdding: .year, value: 5, to: .now) ?? .now
    var errorMessage: String?

    // MARK: - Selección de cuotas

    var isPresentingPaymentPicker = false
    var pickerLoanID: UUID?
    var paymentSearchText = ""
    var infoMessage: String?

    // MARK: - Ordenación

    func sortedLoans(_ loans: [Loan], now: Date = .now, calendar: Calendar = .current) -> [Loan] {
        loans.sorted { lhs, rhs in
            let lhsSummary = lhs.summary
            let rhsSummary = rhs.summary
            if lhsSummary.isPaidOff != rhsSummary.isPaidOff { return !lhsSummary.isPaidOff }
            let lhsNext = lhsSummary.nextPaymentDate ?? .distantFuture
            let rhsNext = rhsSummary.nextPaymentDate ?? .distantFuture
            if lhsNext != rhsNext { return lhsNext < rhsNext }
            if lhsSummary.effectiveOutstandingPrincipal != rhsSummary.effectiveOutstandingPrincipal {
                return lhsSummary.effectiveOutstandingPrincipal > rhsSummary.effectiveOutstandingPrincipal
            }
            return lhs.name < rhs.name
        }
    }

    func totalDebt(_ loans: [Loan]) -> Decimal {
        loans.reduce(Decimal.zero) { $0 + ($1.summary.isPaidOff ? .zero : $1.summary.effectiveOutstandingPrincipal) }.roundedMoney()
    }

    func totalMonthly(_ loans: [Loan]) -> Decimal {
        loans.reduce(Decimal.zero) { partial, loan in
            let summary = loan.summary
            return partial + (summary.isPaidOff || summary.remainingInstallments == 0 ? .zero : summary.monthlyPayment)
        }.roundedMoney()
    }

    func nextPayment(_ loans: [Loan], after referenceDate: Date = .now, calendar: Calendar = .current) -> (loan: Loan, date: Date)? {
        let today = calendar.startOfDay(for: referenceDate)
        let candidates = loans.compactMap { loan -> (Loan, Date)? in
            let summary = loan.summary
            guard !summary.isPaidOff, summary.remainingInstallments > 0, let date = summary.nextPaymentDate else { return nil }
            return (loan, date)
        }
        let future = candidates.filter { calendar.startOfDay(for: $0.1) >= today }.sorted { $0.1 < $1.1 }
        return (future.first ?? candidates.sorted { $0.1 < $1.1 }.first).map { (loan: $0.0, date: $0.1) }
    }

    // MARK: - Formulario

    func beginCreating() {
        editingLoanID = nil
        name = ""
        lender = ""
        outstandingText = ""
        initialText = ""
        monthlyPaymentText = ""
        interestText = ""
        startDate = .now
        hasEndDate = true
        endDate = Calendar.current.date(byAdding: .year, value: 5, to: .now) ?? .now
        errorMessage = nil
        infoMessage = nil
        isPresentingEditor = true
    }

    func beginEditing(_ loan: Loan) {
        guard !loan.isAutoLinked else {
            errorMessage = "Los préstamos y tarjetas PSD2 se actualizan automáticamente desde el banco."
            return
        }
        editingLoanID = loan.id
        name = loan.name
        lender = loan.lender
        outstandingText = HuchaFormat.plainDecimalString(loan.outstandingPrincipal)
        initialText = HuchaFormat.plainDecimalString(loan.initialPrincipal)
        monthlyPaymentText = loan.monthlyPayment > 0 ? HuchaFormat.plainDecimalString(loan.monthlyPayment) : ""
        interestText = loan.annualInterestRate > 0 ? HuchaFormat.plainDecimalString(Decimal(loan.annualInterestRate)) : ""
        startDate = loan.startDate
        hasEndDate = loan.endDate != nil
        endDate = loan.endDate ?? (Calendar.current.date(byAdding: .year, value: 5, to: loan.startDate) ?? loan.startDate)
        errorMessage = nil
        infoMessage = nil
        isPresentingEditor = true
    }

    func cancelEditor() {
        isPresentingEditor = false
        editingLoanID = nil
        errorMessage = nil
    }

    /// Crea o actualiza un préstamo manual y vincula automáticamente las cuotas candidatas.
    @discardableResult
    func saveLoan(
        loans: [Loan],
        transactions: [Transaction],
        context: ModelContext,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLender = lender.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Indica un nombre para el préstamo (por ejemplo, Hipoteca Vivienda)."
            return false
        }
        guard let outstanding = DecimalInput.parse(outstandingText), outstanding >= 0 else {
            errorMessage = "El capital pendiente debe ser un importe válido (0 o mayor)."
            return false
        }
        let initial: Decimal
        if initialText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            initial = outstanding
        } else if let parsedInitial = DecimalInput.parse(initialText), parsedInitial >= 0 {
            initial = parsedInitial
        } else {
            errorMessage = "El capital inicial no es válido."
            return false
        }
        guard initial >= outstanding else {
            errorMessage = "El capital inicial no puede ser menor que el capital pendiente."
            return false
        }
        let monthlyPayment: Decimal
        if monthlyPaymentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            monthlyPayment = .zero
        } else if let parsedPayment = DecimalInput.parse(monthlyPaymentText), parsedPayment >= 0 {
            monthlyPayment = parsedPayment
        } else {
            errorMessage = "La cuota mensual no es válida."
            return false
        }
        let rate: Double
        if interestText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rate = 0
        } else if let parsedRate = Double(interestText.replacingOccurrences(of: ",", with: ".")), parsedRate >= 0, parsedRate <= 100 {
            rate = parsedRate
        } else {
            errorMessage = "El tipo de interés debe estar entre 0 y 100."
            return false
        }
        let resolvedEndDate: Date?
        if hasEndDate {
            guard endDate > startDate else {
                errorMessage = "La fecha fin debe ser posterior a la fecha de inicio."
                return false
            }
            resolvedEndDate = endDate
        } else {
            resolvedEndDate = nil
        }

        let loan: Loan
        if let editingLoanID, let existing = loans.first(where: { $0.id == editingLoanID }) {
            guard !existing.isAutoLinked else {
                errorMessage = "Los préstamos PSD2 se actualizan automáticamente desde el banco."
                return false
            }
            existing.name = trimmedName
            existing.lender = trimmedLender
            existing.initialPrincipal = initial.roundedMoney()
            existing.outstandingPrincipal = outstanding.roundedMoney()
            existing.monthlyPayment = monthlyPayment.roundedMoney()
            existing.annualInterestRate = rate
            existing.startDate = startDate
            existing.endDate = resolvedEndDate
            existing.updatedAt = now
            loan = existing
        } else {
            let newLoan = Loan(
                name: trimmedName,
                lender: trimmedLender,
                initialPrincipal: initial.roundedMoney(),
                outstandingPrincipal: outstanding.roundedMoney(),
                monthlyPayment: monthlyPayment.roundedMoney(),
                annualInterestRate: rate,
                startDate: startDate,
                endDate: resolvedEndDate,
                isAutoLinked: false,
                isDemo: false,
                createdAt: now,
                updatedAt: now
            )
            context.insert(newLoan)
            loan = newLoan
        }

        let linkedCount = LoanPaymentLinker.autoLink(for: loan, among: transactions, now: now, calendar: calendar)
        do {
            try context.save()
            isPresentingEditor = false
            editingLoanID = nil
            errorMessage = nil
            infoMessage = linkedCount > 0
                ? "Préstamo guardado. Se vincularon \(linkedCount) \(linkedCount == 1 ? "cuota" : "cuotas") automáticamente."
                : "Préstamo guardado."
            return true
        } catch {
            errorMessage = "No se pudo guardar el préstamo: \(error.localizedDescription)"
            return false
        }
    }

    func deleteLoan(_ loan: Loan, context: ModelContext) {
        for transaction in loan.linkedPayments {
            transaction.loan = nil
        }
        context.delete(loan)
        do {
            try context.save()
            infoMessage = "Préstamo eliminado."
        } catch {
            errorMessage = "No se pudo eliminar el préstamo: \(error.localizedDescription)"
        }
    }

    // MARK: - Vinculación de cuotas

    func beginSelectingPayments(for loan: Loan) {
        pickerLoanID = loan.id
        paymentSearchText = ""
        errorMessage = nil
        isPresentingPaymentPicker = true
    }

    func cancelSelectingPayments() {
        isPresentingPaymentPicker = false
        pickerLoanID = nil
        paymentSearchText = ""
    }

    /// Movimientos candidatos a cuota: importe compatible, fecha dentro de la vida del préstamo y texto de entidad/cuota.
    func candidatePayments(
        for loan: Loan,
        among transactions: [Transaction],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Transaction] {
        LoanPaymentLinker.candidates(for: loan, among: transactions, referenceDate: now, calendar: calendar)
    }

    /// Todos los cargos recientes no vinculados (para elegir manualmente si el detector no los propone).
    func otherUnlinkedPayments(
        for loan: Loan,
        among transactions: [Transaction],
        limit: Int = 60
    ) -> [Transaction] {
        let candidates = Set(candidatePayments(for: loan, among: transactions).map(\.id))
        let others = transactions.filter { transaction in
            guard transaction.amount < 0, !transaction.isInternalTransfer else { return false }
            guard transaction.loan == nil, !candidates.contains(transaction.id) else { return false }
            if let kind = transaction.account?.kind, kind == .loan { return false }
            return true
        }
        return Array(others.sorted { $0.bookingDate > $1.bookingDate }.prefix(limit))
    }

    func filteredPickerTransactions(_ transactions: [Transaction]) -> [Transaction] {
        let tokens = paymentSearchText.foldedForMatching.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return transactions }
        return transactions.filter { transaction in
            let haystack = transaction.searchableText
            return tokens.allSatisfy { haystack.contains($0) }
        }
    }

    /// Vincula una cuota bancaria al préstamo. Si pertenecía a otro préstamo, la reasigna.
    @discardableResult
    func link(_ transaction: Transaction, to loan: Loan, context: ModelContext, now: Date = .now) -> Bool {
        guard !loan.isAutoLinked else {
            errorMessage = "Los préstamos PSD2 no vinculan cuotas manualmente."
            return false
        }
        guard transaction.amount < 0 else {
            errorMessage = "Solo puedes vincular cargos (cuotas) a un préstamo."
            return false
        }
        transaction.loan = loan
        loan.updatedAt = now
        do {
            try context.save()
            errorMessage = nil
            return true
        } catch {
            errorMessage = "No se pudo vincular la cuota: \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func unlink(_ transaction: Transaction, from loan: Loan, context: ModelContext, now: Date = .now) -> Bool {
        transaction.loan = nil
        loan.updatedAt = now
        do {
            try context.save()
            errorMessage = nil
            return true
        } catch {
            errorMessage = "No se pudo desvincular la cuota: \(error.localizedDescription)"
            return false
        }
    }

    /// Busca y vincula automáticamente todas las cuotas compatibles con el préstamo.
    @discardableResult
    func autoLink(
        loan: Loan,
        among transactions: [Transaction],
        context: ModelContext,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        guard !loan.isAutoLinked else { return 0 }
        let count = LoanPaymentLinker.autoLink(for: loan, among: transactions, now: now, calendar: calendar)
        do {
            try context.save()
            errorMessage = nil
            infoMessage = count > 0
                ? "Se vincularon \(count) \(count == 1 ? "cuota" : "cuotas") a «\(loan.name)»."
                : "No se encontraron cuotas compatibles para «\(loan.name)»."
        } catch {
            errorMessage = "No se pudieron vincular las cuotas: \(error.localizedDescription)"
        }
        return count
    }

    func clearMessages() {
        errorMessage = nil
        infoMessage = nil
    }
}
