import Foundation
import SwiftData

/// Convierte cuentas PSD2 de tipo `LOAN` / `CARD` en préstamos automáticos del apartado Préstamos.
@MainActor
enum LoanAutoSync {
    @discardableResult
    static func sync(
        accounts: [BankAccount],
        existingLoans: [Loan],
        context: ModelContext,
        referenceDate: Date = .now
    ) -> [Loan] {
        let liabilityAccounts = accounts.filter { account in
            guard account.isLiability, let uid = account.externalUID, !uid.isEmpty else { return false }
            return true
        }
        let activeUIDs = Set(liabilityAccounts.compactMap(\.externalUID))

        // Elimina préstamos automáticos de cuentas que ya no existen (p. ej. banco desconectado).
        for loan in existingLoans where loan.isAutoLinked {
            if let uid = loan.externalAccountUID, !activeUIDs.contains(uid) {
                context.delete(loan)
            }
        }

        var result: [Loan] = []
        for account in liabilityAccounts {
            guard let uid = account.externalUID else { continue }
            let debt = account.balance.absoluteValue.roundedMoney()
            let lender = account.connection?.aspspName ?? "Banco"
            if let existing = existingLoans.first(where: { $0.externalAccountUID == uid }) {
                existing.name = account.displayName
                existing.lender = lender
                existing.outstandingPrincipal = debt
                existing.isDemo = account.isDemo
                existing.updatedAt = referenceDate
                result.append(existing)
            } else {
                let loan = Loan(
                    name: account.displayName,
                    lender: lender,
                    initialPrincipal: debt,
                    outstandingPrincipal: debt,
                    monthlyPayment: .zero,
                    annualInterestRate: 0,
                    startDate: account.createdAt,
                    endDate: nil,
                    isAutoLinked: true,
                    externalAccountUID: uid,
                    isDemo: account.isDemo,
                    createdAt: referenceDate,
                    updatedAt: referenceDate
                )
                context.insert(loan)
                result.append(loan)
            }
        }
        return result
    }
}
