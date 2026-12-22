import Foundation

/// Empareja cuotas bancarias con préstamos manuales para actualizar su amortización.
@MainActor
enum LoanPaymentLinker {
    private static let genericKeywords = [
        "hipoteca", "prestamo", "cuota", "financiacion", "amortizacion", "credito", "recibo prestamo"
    ]

    static func normalizedText(for transaction: Transaction) -> String {
        [
            transaction.displayTitle,
            transaction.remittance,
            transaction.creditorName ?? "",
            transaction.merchantName ?? ""
        ]
        .joined(separator: " ")
        .foldedForMatching
    }

    /// Indica si un movimiento puede ser una cuota del préstamo indicado.
    static func isCandidate(
        _ transaction: Transaction,
        for loan: Loan,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        // Los préstamos PSD2 ya reciben su capital pendiente del banco.
        guard !loan.isAutoLinked else { return false }
        guard transaction.amount < 0, !transaction.isInternalTransfer else { return false }
        guard transaction.loan == nil else { return false }

        let amount = transaction.amount.absoluteValue

        if loan.monthlyPayment > 0 {
            let tolerance = max(Decimal(string: "1.5")!, (loan.monthlyPayment * Decimal(string: "0.03")!).roundedMoney())
            guard (amount - loan.monthlyPayment).absoluteValue <= tolerance else { return false }
        } else {
            // Sin cuota conocida exigimos coincidencia textual fuerte más adelante.
        }

        let day = calendar.startOfDay(for: transaction.bookingDate)
        let startDay = calendar.startOfDay(for: loan.startDate)
        if let lower = calendar.date(byAdding: .day, value: -5, to: startDay), day < lower {
            return false
        }
        if let endDate = loan.endDate {
            let endDay = calendar.startOfDay(for: endDate)
            if let upper = calendar.date(byAdding: .day, value: 40, to: endDay), day > upper {
                return false
            }
        }
        // No vinculamos movimientos con fecha futura respecto a la fecha de referencia.
        if day > calendar.startOfDay(for: referenceDate) { return false }

        let text = normalizedText(for: transaction)
        let lenderKey = loan.lender.foldedForMatching
        let lenderTokens = lenderKey
            .split(separator: " ")
            .map(String.init)
            .filter { $0.count >= 3 && !["banco", "bank", "sau", "slu"].contains($0) }
        let lenderMatches = (!lenderKey.isEmpty && text.contains(lenderKey)) || lenderTokens.contains { text.contains($0) }
        let genericMatches = genericKeywords.contains { text.contains($0) }

        return lenderMatches || genericMatches
    }

    static func candidates(
        for loan: Loan,
        among transactions: [Transaction],
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [Transaction] {
        transactions
            .filter { isCandidate($0, for: loan, referenceDate: referenceDate, calendar: calendar) }
            .sorted { $0.bookingDate > $1.bookingDate }
    }

    /// Vincula automáticamente todas las cuotas candidatas y actualiza la fecha del préstamo.
    @discardableResult
    static func autoLink(
        for loan: Loan,
        among transactions: [Transaction],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        let matches = candidates(for: loan, among: transactions, referenceDate: now, calendar: calendar)
        for transaction in matches {
            transaction.loan = loan
        }
        if !matches.isEmpty {
            loan.updatedAt = now
        }
        return matches.count
    }
}
