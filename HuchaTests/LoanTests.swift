import Foundation
import SwiftData
import Testing
@testable import Hucha

@Suite("LoanCalculator y préstamos")
@MainActor
struct LoanTests {

    // MARK: - Cálculo puro

    @Test("Cuota francesa: casos conocidos y casos límite")
    func monthlyPayment() {
        // Préstamo de 10.000 € al 7 % anual a 60 meses ≈ 198,01 €/mes.
        let payment = LoanCalculator.monthlyPayment(principal: 10_000, annualInterestRate: 7, months: 60)
        #expect(abs(payment.doubleValue - 198.01) < 0.02)

        // Sin interés: reparto lineal exacto.
        #expect(LoanCalculator.monthlyPayment(principal: 1_200, annualInterestRate: 0, months: 12) == 100)

        // Casos límite.
        #expect(LoanCalculator.monthlyPayment(principal: 0, annualInterestRate: 5, months: 12) == .zero)
        #expect(LoanCalculator.monthlyPayment(principal: 1_000, annualInterestRate: 5, months: 0) == .zero)
        #expect(LoanCalculator.monthlyPayment(principal: -500, annualInterestRate: 5, months: 12) == .zero)
    }

    @Test("monthsBetween cuenta meses naturales y redondea días sueltos hacia arriba")
    func monthsBetween() {
        let calendar = TestCalendar.utc
        let start = TestCalendar.date(2026, 1, 15)
        #expect(LoanCalculator.monthsBetween(start, TestCalendar.date(2026, 1, 15), calendar: calendar) == 0)
        #expect(LoanCalculator.monthsBetween(start, TestCalendar.date(2026, 2, 10), calendar: calendar) == 1)
        #expect(LoanCalculator.monthsBetween(start, TestCalendar.date(2026, 2, 15), calendar: calendar) == 1)
        #expect(LoanCalculator.monthsBetween(start, TestCalendar.date(2026, 2, 16), calendar: calendar) == 2)
        #expect(LoanCalculator.monthsBetween(start, TestCalendar.date(2027, 1, 15), calendar: calendar) == 12)
    }

    @Test("Cuadro de amortización: suma de capital igual al principal y saldo final cero")
    func amortizationSchedule() {
        let principal = TestCalendar.decimal("10000")
        let months = 60
        let rate = 7.0
        let start = TestCalendar.date(2026, 1, 10)
        let schedule = LoanCalculator.amortizationSchedule(
            principal: principal,
            annualInterestRate: rate,
            months: months,
            startDate: start,
            calendar: TestCalendar.utc
        )

        #expect(schedule.count == months)
        #expect(schedule.first?.index == 1)
        #expect(schedule.last?.index == months)
        #expect(schedule.last?.remainingBalance == .zero)

        let totalPrincipal = schedule.reduce(Decimal.zero) { $0 + $1.principal }
        #expect((totalPrincipal - principal).absoluteValue <= TestCalendar.decimal("0.05"))
        #expect(schedule.allSatisfy { $0.remainingBalance >= 0 })
        #expect(schedule.allSatisfy { $0.interest >= 0 && $0.principal >= 0 })

        // Primer mes: interés = capital × tipo mensual.
        let expectedFirstInterest = (principal * Decimal(rate / 100 / 12)).roundedMoney()
        #expect(schedule.first?.interest == expectedFirstInterest)
        // Los intereses decrecen con el tiempo.
        let firstInterest = schedule.first?.interest ?? .zero
        let lastInterest = schedule.last?.interest ?? .zero
        #expect(firstInterest > lastInterest)
        // Fechas mensuales consecutivas.
        #expect(schedule[0].paymentDate == TestCalendar.date(2026, 2, 10))
        #expect(schedule[11].paymentDate == TestCalendar.date(2027, 1, 10))

        // Sin interés: cuota constante y sin intereses.
        let zeroRate = LoanCalculator.amortizationSchedule(
            principal: 1_200,
            annualInterestRate: 0,
            months: 12,
            startDate: start,
            calendar: TestCalendar.utc
        )
        #expect(zeroRate.count == 12)
        #expect(zeroRate.allSatisfy { $0.interest == .zero && $0.principal == 100 })
        #expect(zeroRate.last?.remainingBalance == .zero)

        #expect(LoanCalculator.amortizationSchedule(principal: 0, annualInterestRate: 5, months: 12, startDate: start).isEmpty)
        #expect(LoanCalculator.amortizationSchedule(principal: 1000, annualInterestRate: 5, months: 0, startDate: start).isEmpty)
    }

    @Test("summarize aplica cuotas vinculadas: interés del periodo y amortización de principal")
    func summarizeWithLinkedPayments() {
        let snapshot = LoanSnapshot(
            name: "Hipoteca",
            lender: "CaixaBank",
            initialPrincipal: TestCalendar.decimal("12000"),
            outstandingPrincipal: TestCalendar.decimal("10000"),
            monthlyPayment: TestCalendar.decimal("300"),
            annualInterestRate: 4,
            startDate: TestCalendar.date(2025, 1, 1),
            endDate: TestCalendar.date(2027, 1, 1),
            linkedPayments: [
                LinkedLoanPayment(id: UUID(), amount: TestCalendar.decimal("300"), date: TestCalendar.date(2025, 2, 1)),
                LinkedLoanPayment(id: UUID(), amount: TestCalendar.decimal("300"), date: TestCalendar.date(2025, 3, 1))
            ]
        )

        let summary = LoanCalculator.summarize(snapshot, calendar: TestCalendar.utc)

        // 24 meses entre 2025-01-01 y 2027-01-01.
        #expect(summary.totalInstallments == 24)
        #expect(summary.paidInstallments == 2)
        #expect(summary.remainingInstallments == 22)
        #expect(summary.initialOutstandingPrincipal == TestCalendar.decimal("10000"))
        #expect(summary.totalPaid == TestCalendar.decimal("600"))

        // Cuota 1: interés 33,33; principal 266,67 → saldo 9733,33.
        // Cuota 2: interés 9733,33 × 0,003333… = 32,44; principal 267,56 → saldo 9465,77.
        #expect(summary.totalInterestPaid == TestCalendar.decimal("65.77"))
        #expect(summary.totalPrincipalPaid == TestCalendar.decimal("534.23"))
        #expect(summary.effectiveOutstandingPrincipal == TestCalendar.decimal("9465.77"))

        #expect(!summary.isPaidOff)
        #expect(summary.progressPercent == 8) // 2/24 = 8,33 %
        #expect(abs(summary.progress - 2.0 / 24.0) < 0.0001)
        #expect(summary.nextPaymentDate == TestCalendar.date(2025, 4, 1))
        #expect(summary.remainingInterest > 0)
        #expect(summary.totalRemainingCost == summary.effectiveOutstandingPrincipal + summary.remainingInterest)
    }

    @Test("summarize sin fecha de fin estima cuotas y detecta préstamo pagado")
    func summarizeWithoutEndDateAndPaidOff() {
        let openEnded = LoanSnapshot(
            initialPrincipal: TestCalendar.decimal("3000"),
            outstandingPrincipal: TestCalendar.decimal("3000"),
            monthlyPayment: TestCalendar.decimal("250"),
            annualInterestRate: 0,
            startDate: TestCalendar.date(2026, 1, 1),
            endDate: nil
        )
        let estimate = LoanCalculator.summarize(openEnded, calendar: TestCalendar.utc)
        #expect(estimate.totalInstallments == 12)
        #expect(estimate.paidInstallments == 0)
        #expect(estimate.remainingInstallments == 12)
        #expect(estimate.progress == 0)
        #expect(!estimate.isPaidOff)
        #expect(estimate.nextPaymentDate == TestCalendar.date(2026, 2, 1))
        #expect(estimate.remainingInterest == .zero)

        // Una cuota que cubre todo el capital deja el préstamo a cero.
        let paidOff = LoanSnapshot(
            initialPrincipal: 100,
            outstandingPrincipal: 100,
            monthlyPayment: 200,
            annualInterestRate: 4,
            startDate: TestCalendar.date(2026, 1, 1),
            endDate: TestCalendar.date(2026, 7, 1),
            linkedPayments: [
                LinkedLoanPayment(id: UUID(), amount: 200, date: TestCalendar.date(2026, 2, 1))
            ]
        )
        let paidSummary = LoanCalculator.summarize(paidOff, calendar: TestCalendar.utc)
        #expect(paidSummary.isPaidOff)
        #expect(paidSummary.effectiveOutstandingPrincipal == .zero)
        #expect(paidSummary.progress == 1)
        #expect(paidSummary.progressPercent == 100)
        #expect(paidSummary.remainingInterest == .zero)
        #expect(paidSummary.totalRemainingCost == .zero)
        #expect(paidSummary.nextPaymentDate == nil)
        #expect(paidSummary.remainingInstallments == 5) // 6 meses programados − 1 pagado
        // Interés del primer mes: 100 × 0,04/12 = 0,33; el resto amortiza principal.
        #expect(paidSummary.totalInterestPaid == TestCalendar.decimal("0.33"))
        #expect(paidSummary.totalPrincipalPaid == 100)
    }

    // MARK: - Modelo SwiftData + vinculación de cuotas

    @Test("Loan.linkedInstallments ordena cronológicamente solo los cargos y alimenta summary")
    func loanModelWithLinkedInstallments() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta Corriente")
        let loan = Loan(
            name: "Préstamo Coche",
            lender: "BBVA",
            initialPrincipal: TestCalendar.decimal("5000"),
            outstandingPrincipal: TestCalendar.decimal("5000"),
            monthlyPayment: TestCalendar.decimal("200"),
            annualInterestRate: 6,
            startDate: TestCalendar.date(2026, 1, 1),
            endDate: TestCalendar.date(2029, 1, 1)
        )
        context.insert(loan)

        let second = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-200"), merchant: "Cuota préstamo coche", date: TestCalendar.date(2026, 3, 1))
        let first = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-200"), merchant: "Cuota préstamo coche", date: TestCalendar.date(2026, 2, 1))
        second.loan = loan
        first.loan = loan
        // Un abono (positivo) vinculado no cuenta como cuota.
        let refund = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("50"), merchant: "Devolución", date: TestCalendar.date(2026, 2, 15))
        refund.loan = loan

        #expect(loan.linkedInstallments.map(\.id) == [first.id, second.id])
        #expect(loan.snapshot.linkedPayments.count == 2)
        #expect(loan.snapshot.linkedPayments.first?.amount == 200)

        let summary = loan.summary
        #expect(summary.paidInstallments == 2)
        #expect(summary.totalPaid == TestCalendar.decimal("400"))
        // 5000 × 6%/12 = 25,00; luego 4825 × 0,005 = 24,13.
        #expect(summary.totalInterestPaid == TestCalendar.decimal("49.13"))
        #expect(summary.effectiveOutstandingPrincipal == TestCalendar.decimal("4649.13"))
    }

    @Test("LoanPaymentLinker detecta candidatas por importe, fechas y texto, y autoLink las vincula")
    func paymentLinker() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta Corriente CaixaBank")
        let loan = Loan(
            name: "Hipoteca Vivienda",
            lender: "CaixaBank",
            outstandingPrincipal: TestCalendar.decimal("120000"),
            monthlyPayment: TestCalendar.decimal("812.45"),
            annualInterestRate: 2.15,
            startDate: TestCalendar.date(2026, 1, 1),
            endDate: TestCalendar.date(2056, 1, 1)
        )
        context.insert(loan)

        let now = TestCalendar.date(2026, 4, 15)
        let match = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Recibo hipoteca vivienda", date: TestCalendar.date(2026, 3, 1))
        let matchByLenderOnly = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.12"), merchant: "CaixaBank", concept: "Cuota mensual", date: TestCalendar.date(2026, 2, 1))
        let wrongAmount = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-120.00"), merchant: "Recibo hipoteca", date: TestCalendar.date(2026, 3, 2))
        let tooEarly = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Hipoteca", date: TestCalendar.date(2025, 12, 20))
        let future = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Hipoteca", date: TestCalendar.date(2026, 4, 20))
        let noKeyword = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Compra genérica", date: TestCalendar.date(2026, 3, 3))
        let incoming = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("812.45"), merchant: "Hipoteca", date: TestCalendar.date(2026, 3, 1))
        let internalTransfer = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Hipoteca", date: TestCalendar.date(2026, 3, 1), isInternalTransfer: true)

        let all = [match, matchByLenderOnly, wrongAmount, tooEarly, future, noKeyword, incoming, internalTransfer]

        let calendar = TestCalendar.utc
        #expect(LoanPaymentLinker.isCandidate(match, for: loan, referenceDate: now, calendar: calendar))
        #expect(LoanPaymentLinker.isCandidate(matchByLenderOnly, for: loan, referenceDate: now, calendar: calendar))
        #expect(!LoanPaymentLinker.isCandidate(wrongAmount, for: loan, referenceDate: now, calendar: calendar))
        #expect(!LoanPaymentLinker.isCandidate(tooEarly, for: loan, referenceDate: now, calendar: calendar))
        #expect(!LoanPaymentLinker.isCandidate(future, for: loan, referenceDate: now, calendar: calendar))
        #expect(!LoanPaymentLinker.isCandidate(noKeyword, for: loan, referenceDate: now, calendar: calendar))
        #expect(!LoanPaymentLinker.isCandidate(incoming, for: loan, referenceDate: now, calendar: calendar))
        #expect(!LoanPaymentLinker.isCandidate(internalTransfer, for: loan, referenceDate: now, calendar: calendar))

        let candidates = LoanPaymentLinker.candidates(for: loan, among: all, referenceDate: now, calendar: calendar)
        #expect(candidates.map(\.id) == [match.id, matchByLenderOnly.id] || candidates.map(\.id) == [matchByLenderOnly.id, match.id])
        #expect(candidates.count == 2)

        let linked = LoanPaymentLinker.autoLink(for: loan, among: all, now: now, calendar: calendar)
        #expect(linked == 2)
        #expect(match.loan?.id == loan.id)
        #expect(matchByLenderOnly.loan?.id == loan.id)
        #expect(wrongAmount.loan == nil)
        #expect(loan.updatedAt == now)
        // Ya vinculadas, dejan de ser candidatas.
        #expect(LoanPaymentLinker.candidates(for: loan, among: all, referenceDate: now, calendar: calendar).isEmpty)
    }

    @Test("Un préstamo automático PSD2 no acepta cuotas candidatas")
    func autoLinkedLoanIsNotCandidate() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let loan = Loan(
            name: "Préstamo Personal ING",
            lender: "ING",
            outstandingPrincipal: TestCalendar.decimal("4000"),
            monthlyPayment: TestCalendar.decimal("150"),
            annualInterestRate: 8,
            startDate: TestCalendar.date(2026, 1, 1),
            isAutoLinked: true,
            externalAccountUID: "loan-uid"
        )
        context.insert(loan)
        let charge = TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-150"), merchant: "Cuota préstamo ING", date: TestCalendar.date(2026, 2, 1))
        #expect(!LoanPaymentLinker.isCandidate(charge, for: loan, referenceDate: TestCalendar.date(2026, 4, 1), calendar: TestCalendar.utc))
        #expect(LoanPaymentLinker.autoLink(for: loan, among: [charge], now: TestCalendar.date(2026, 4, 1), calendar: TestCalendar.utc) == 0)
        #expect(charge.loan == nil)
    }
}
