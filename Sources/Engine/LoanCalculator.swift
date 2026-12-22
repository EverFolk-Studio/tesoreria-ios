import Foundation

/// Cuota bancaria ya vinculada a un préstamo (importe en positivo).
struct LinkedLoanPayment: Sendable, Equatable, Identifiable {
    let id: UUID
    let amount: Decimal
    let date: Date
}

/// Instantánea `Sendable` de un préstamo para calcular su amortización sin tocar SwiftData.
struct LoanSnapshot: Sendable, Equatable {
    var name: String = ""
    var lender: String = ""
    var initialPrincipal: Decimal
    var outstandingPrincipal: Decimal
    var monthlyPayment: Decimal
    var annualInterestRate: Double
    var startDate: Date
    var endDate: Date?
    var linkedPayments: [LinkedLoanPayment] = []
}

struct LoanScheduleEntry: Sendable, Equatable, Identifiable {
    let index: Int
    let paymentDate: Date
    let payment: Decimal
    let interest: Decimal
    let principal: Decimal
    let remainingBalance: Decimal

    var id: Int { index }
}

struct LoanSummary: Sendable, Equatable {
    let totalInstallments: Int
    let paidInstallments: Int
    let remainingInstallments: Int
    let initialOutstandingPrincipal: Decimal
    let effectiveOutstandingPrincipal: Decimal
    let monthlyPayment: Decimal
    let totalPaid: Decimal
    let totalPrincipalPaid: Decimal
    let totalInterestPaid: Decimal
    let remainingInterest: Decimal
    let totalRemainingCost: Decimal
    /// Progreso de cuotas pagadas (0...1).
    let progress: Double
    let isPaidOff: Bool
    let nextPaymentDate: Date?

    var progressPercent: Int {
        Int((progress * 100).rounded())
    }
}

/// Cálculos financieros puros (sin dependencias de SwiftData ni de UI).
enum LoanCalculator {

    /// Meses entre dos fechas. Si el día final es mayor que el inicial se cuenta el mes extra.
    static func monthsBetween(_ start: Date, _ end: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.year, .month, .day], from: start, to: end)
        let years = components.year ?? 0
        let months = components.month ?? 0
        let days = components.day ?? 0
        let total = years * 12 + months + (days > 0 ? 1 : 0)
        return max(0, total)
    }

    /// Cuota mensual por el sistema francés (interés compuesto).
    static func monthlyPayment(principal: Decimal, annualInterestRate: Double, months: Int) -> Decimal {
        guard months > 0, principal > 0 else { return .zero }
        if annualInterestRate <= 0 {
            return (principal / Decimal(months)).roundedMoney()
        }
        let monthlyRate = annualInterestRate / 100.0 / 12.0
        let factor = pow(1.0 + monthlyRate, Double(months))
        let amount = principal.doubleValue * monthlyRate * factor / (factor - 1.0)
        return Decimal(amount).roundedMoney()
    }

    /// Cuadro de amortización completo mes a mes.
    static func amortizationSchedule(
        principal: Decimal,
        annualInterestRate: Double,
        months: Int,
        startDate: Date,
        calendar: Calendar = .current
    ) -> [LoanScheduleEntry] {
        guard months > 0, principal > 0 else { return [] }
        let payment = monthlyPayment(principal: principal, annualInterestRate: annualInterestRate, months: months)
        let monthlyRate = Decimal(annualInterestRate / 100.0 / 12.0)
        var balance = principal.roundedMoney()
        var entries: [LoanScheduleEntry] = []
        entries.reserveCapacity(months)

        for index in 1...months {
            let interest = annualInterestRate > 0 ? (balance * monthlyRate).roundedMoney() : .zero
            var principalPart: Decimal
            var periodPayment: Decimal
            if index == months {
                principalPart = balance
                periodPayment = (principalPart + interest).roundedMoney()
            } else {
                principalPart = (payment - interest).roundedMoney()
                if principalPart < 0 { principalPart = .zero }
                if principalPart > balance { principalPart = balance }
                periodPayment = payment
            }
            balance = (balance - principalPart).roundedMoney()
            let date = calendar.date(byAdding: .month, value: index, to: startDate) ?? startDate
            entries.append(
                LoanScheduleEntry(
                    index: index,
                    paymentDate: date,
                    payment: periodPayment,
                    interest: interest,
                    principal: principalPart,
                    remainingBalance: balance
                )
            )
        }
        return entries
    }

    /// Resumen del préstamo aplicando las cuotas vinculadas al capital pendiente.
    /// Cada cuota se descompone en intereses del periodo y amortización de principal.
    static func summarize(_ snapshot: LoanSnapshot, calendar: Calendar = .current) -> LoanSummary {
        let initial = snapshot.outstandingPrincipal.absoluteValue.roundedMoney()
        let monthlyRate = Decimal(snapshot.annualInterestRate / 100.0 / 12.0)
        let payments = snapshot.linkedPayments
            .filter { $0.amount > 0 }
            .sorted { $0.date < $1.date }

        var balance = initial
        var totalPaid: Decimal = .zero
        var totalInterestPaid: Decimal = .zero
        var totalPrincipalPaid: Decimal = .zero

        for payment in payments where balance > 0 {
            let interest = snapshot.annualInterestRate > 0 ? (balance * monthlyRate).roundedMoney() : .zero
            let principalPart = min(balance, max(.zero, (payment.amount - interest).roundedMoney()))
            balance = (balance - principalPart).roundedMoney()
            totalPaid += payment.amount
            totalInterestPaid += interest
            totalPrincipalPaid += principalPart
        }

        let paidCount = payments.count
        let scheduledMonths: Int
        if let endDate = snapshot.endDate, endDate > snapshot.startDate {
            scheduledMonths = max(1, monthsBetween(snapshot.startDate, endDate, calendar: calendar))
        } else {
            scheduledMonths = 0
        }

        let totalInstallments: Int
        let remainingInstallments: Int
        if scheduledMonths > 0 {
            totalInstallments = scheduledMonths
            remainingInstallments = max(0, scheduledMonths - paidCount)
        } else if snapshot.monthlyPayment > 0, balance > 0 {
            let estimated = Int(ceil((balance / snapshot.monthlyPayment).doubleValue))
            remainingInstallments = max(0, estimated)
            totalInstallments = paidCount + remainingInstallments
        } else {
            remainingInstallments = 0
            totalInstallments = paidCount
        }

        let isPaidOff = balance <= Decimal(string: "0.005")!
        let remainingInterest: Decimal
        if !isPaidOff, remainingInstallments > 0, snapshot.monthlyPayment > 0, snapshot.annualInterestRate > 0 {
            var projectedBalance = balance
            var projectedInterest: Decimal = .zero
            for _ in 0..<remainingInstallments where projectedBalance > 0 {
                let interest = (projectedBalance * monthlyRate).roundedMoney()
                let principalPart = min(projectedBalance, max(.zero, (snapshot.monthlyPayment - interest).roundedMoney()))
                projectedBalance = (projectedBalance - principalPart).roundedMoney()
                projectedInterest += interest
            }
            remainingInterest = projectedInterest.roundedMoney()
        } else {
            remainingInterest = .zero
        }

        let clampedPaid = totalInstallments > 0 ? min(paidCount, totalInstallments) : paidCount
        let progress: Double
        if isPaidOff {
            progress = 1
        } else if totalInstallments > 0 {
            progress = min(1, max(0, Double(clampedPaid) / Double(totalInstallments)))
        } else {
            progress = 0
        }

        let nextPaymentDate: Date?
        if isPaidOff || remainingInstallments == 0 {
            nextPaymentDate = nil
        } else {
            let base = payments.last?.date ?? snapshot.startDate
            nextPaymentDate = calendar.date(byAdding: .month, value: 1, to: base)
        }

        return LoanSummary(
            totalInstallments: totalInstallments,
            paidInstallments: clampedPaid,
            remainingInstallments: remainingInstallments,
            initialOutstandingPrincipal: initial,
            effectiveOutstandingPrincipal: balance,
            monthlyPayment: snapshot.monthlyPayment,
            totalPaid: totalPaid.roundedMoney(),
            totalPrincipalPaid: totalPrincipalPaid,
            totalInterestPaid: totalInterestPaid,
            remainingInterest: remainingInterest,
            totalRemainingCost: (balance + remainingInterest).roundedMoney(),
            progress: progress,
            isPaidOff: isPaidOff,
            nextPaymentDate: nextPaymentDate
        )
    }
}
