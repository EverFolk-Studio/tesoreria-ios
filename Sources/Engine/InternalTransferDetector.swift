import Foundation

struct InternalTransferMatch: Sendable, Equatable {
    let outflowID: UUID
    let inflowID: UUID
    let amount: Decimal
}

/// Detecta traspasos entre cuentas propias: importes opuestos (mismo valor absoluto)
/// en cuentas distintas dentro de una ventana de ±3 días.
@MainActor
enum InternalTransferDetector {
    static let windowDays = 3
    static let tolerance = Decimal(string: "0.01")!

    /// Busca parejas uno a uno sin modificar los modelos.
    static func findMatches(
        in transactions: [Transaction],
        calendar: Calendar = .current
    ) -> [InternalTransferMatch] {
        let candidates = transactions.filter { transaction in
            guard transaction.amount != 0, transaction.account != nil else { return false }
            return true
        }

        let outflows = candidates
            .filter { $0.amount < 0 }
            .sorted { $0.bookingDate < $1.bookingDate }
        let inflows = candidates
            .filter { $0.amount > 0 }
            .sorted { $0.bookingDate < $1.bookingDate }

        var matchedOutflowIDs = Set<UUID>()
        var matchedInflowIDs = Set<UUID>()
        var matches: [InternalTransferMatch] = []

        for outflow in outflows {
            guard let outflowAccountID = outflow.account?.id else { continue }
            let outflowMagnitude = outflow.amount.absoluteValue
            let outflowDay = calendar.startOfDay(for: outflow.bookingDate)

            var best: (transaction: Transaction, dayDelta: Int, amountDelta: Decimal)?

            for inflow in inflows {
                guard let inflowAccountID = inflow.account?.id else { continue }
                guard inflowAccountID != outflowAccountID else { continue }
                guard !matchedOutflowIDs.contains(outflow.id), !matchedInflowIDs.contains(inflow.id) else { continue }

                let inflowMagnitude = inflow.amount.absoluteValue
                let amountDelta = (outflowMagnitude - inflowMagnitude).absoluteValue
                guard amountDelta <= tolerance else { continue }

                let inflowDay = calendar.startOfDay(for: inflow.bookingDate)
                let dayDelta = abs(calendar.dateComponents([.day], from: outflowDay, to: inflowDay).day ?? .max)
                guard dayDelta <= windowDays else { continue }

                if let currentBest = best {
                    if amountDelta < currentBest.amountDelta || (amountDelta == currentBest.amountDelta && dayDelta < currentBest.dayDelta) {
                        best = (inflow, dayDelta, amountDelta)
                    }
                } else {
                    best = (inflow, dayDelta, amountDelta)
                }
            }

            if let best {
                matchedOutflowIDs.insert(outflow.id)
                matchedInflowIDs.insert(best.transaction.id)
                matches.append(
                    InternalTransferMatch(
                        outflowID: outflow.id,
                        inflowID: best.transaction.id,
                        amount: outflowMagnitude
                    )
                )
            }
        }
        return matches
    }

    /// Marca los traspasos internos (`isInternalTransfer = true`) y devuelve cuántos movimientos se marcaron.
    @discardableResult
    static func detectAndMark(
        transactions: [Transaction],
        calendar: Calendar = .current
    ) -> Int {
        let byID = Dictionary(uniqueKeysWithValues: transactions.map { ($0.id, $0) })
        let pairs = findMatches(in: transactions, calendar: calendar)
        var marked = 0

        for pair in pairs {
            for id in [pair.outflowID, pair.inflowID] {
                guard let transaction = byID[id] else { continue }
                if !transaction.isInternalTransfer {
                    transaction.isInternalTransfer = true
                    marked += 1
                }
                // Mantén la categoría del usuario; si no, etiqueta como transferencia.
                if !transaction.isManualCategory {
                    transaction.category = .transfers
                }
            }
        }
        return marked
    }

    /// Limpia marcas automáticas y vuelve a detectar (útil tras una sincronización completa).
    @discardableResult
    static func recompute(
        transactions: [Transaction],
        calendar: Calendar = .current
    ) -> Int {
        for transaction in transactions where transaction.isInternalTransfer && !transaction.isManualCategory {
            transaction.isInternalTransfer = false
        }
        // Las marcas manuales se conservan y no participan en el reemparejamiento automático.
        let candidates = transactions.filter { !($0.isInternalTransfer && $0.isManualCategory) }
        return detectAndMark(transactions: candidates, calendar: calendar)
    }
}
