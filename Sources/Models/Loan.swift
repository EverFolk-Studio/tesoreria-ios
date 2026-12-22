import Foundation
import SwiftData

/// Préstamo, hipoteca o tarjeta de crédito. Puede provenir de una cuenta PSD2
/// (`LOAN` / `CARD`) o darse de alta manualmente y vincularse a cuotas bancarias.
@Model
final class Loan {
    @Attribute(.unique) var id: UUID
    var name: String
    var lender: String
    var initialPrincipal: Decimal
    /// Capital pendiente de referencia en el momento del alta o de la última sincronización PSD2.
    var outstandingPrincipal: Decimal
    var monthlyPayment: Decimal
    var annualInterestRate: Double
    var startDate: Date
    var endDate: Date?
    var isAutoLinked: Bool
    var externalAccountUID: String?
    var isDemo: Bool
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .nullify, inverse: \Transaction.loan)
    var linkedPayments: [Transaction] = []

    init(
        id: UUID = UUID(),
        name: String,
        lender: String,
        initialPrincipal: Decimal? = nil,
        outstandingPrincipal: Decimal,
        monthlyPayment: Decimal = .zero,
        annualInterestRate: Double = 0,
        startDate: Date = .now,
        endDate: Date? = nil,
        isAutoLinked: Bool = false,
        externalAccountUID: String? = nil,
        isDemo: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.lender = lender
        self.initialPrincipal = initialPrincipal ?? outstandingPrincipal
        self.outstandingPrincipal = outstandingPrincipal
        self.monthlyPayment = monthlyPayment
        self.annualInterestRate = annualInterestRate
        self.startDate = startDate
        self.endDate = endDate
        self.isAutoLinked = isAutoLinked
        self.externalAccountUID = externalAccountUID
        self.isDemo = isDemo
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Cuotas bancarias vinculadas (solo cargos, orden cronológico).
    var linkedInstallments: [Transaction] {
        linkedPayments
            .filter { $0.amount < 0 }
            .sorted { $0.bookingDate < $1.bookingDate }
    }

    var snapshot: LoanSnapshot {
        LoanSnapshot(
            name: name,
            lender: lender,
            initialPrincipal: initialPrincipal,
            outstandingPrincipal: outstandingPrincipal,
            monthlyPayment: monthlyPayment,
            annualInterestRate: annualInterestRate,
            startDate: startDate,
            endDate: endDate,
            linkedPayments: linkedInstallments.map {
                LinkedLoanPayment(id: $0.id, amount: $0.amount.absoluteValue, date: $0.bookingDate)
            }
        )
    }

    var summary: LoanSummary {
        LoanCalculator.summarize(snapshot)
    }
}

/// Datos necesarios para crear o editar un préstamo manual desde el formulario.
struct LoanDraft: Sendable, Equatable {
    var name: String = ""
    var lender: String = ""
    var initialPrincipal: Decimal = .zero
    var outstandingPrincipal: Decimal = .zero
    var monthlyPayment: Decimal = .zero
    var annualInterestRate: Double = 0
    var startDate: Date = .now
    var endDate: Date? = nil

    init() {}

    init(loan: Loan) {
        name = loan.name
        lender = loan.lender
        initialPrincipal = loan.initialPrincipal
        outstandingPrincipal = loan.outstandingPrincipal
        monthlyPayment = loan.monthlyPayment
        annualInterestRate = loan.annualInterestRate
        startDate = loan.startDate
        endDate = loan.endDate
    }
}
