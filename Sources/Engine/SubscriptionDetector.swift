import Foundation
import SwiftData

/// Suscripción detectada por análisis local de recurrencias. Estructura `Sendable`
/// para cruzar fronteras `async` sin exponer modelos SwiftData.
struct DetectedSubscription: Sendable, Equatable, Identifiable {
    let key: String
    let merchantName: String
    let category: TransactionCategory
    let amount: Decimal
    let cadence: SubscriptionCadence
    let nextChargeDate: Date
    let lastChargeDate: Date
    let monthlyEquivalent: Decimal
    let annualCost: Decimal
    let accountName: String?
    let occurrences: Int
    let transactionIDs: [UUID]

    var id: String { key }
}

/// Detecta cobros recurrentes mensuales (3+ cobros con intervalos de 26–35 días)
/// y anuales (2+ cobros con intervalos de 350–380 días) de importe igual o similar.
@MainActor
enum SubscriptionDetector {
    static let monthlyIntervalRange = 26...35
    static let annualIntervalRange = 350...380
    static let similarityRatio = Decimal(string: "0.10")!
    static let minimumTolerance = Decimal(1)

    static func detect(
        from transactions: [Transaction],
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [DetectedSubscription] {
        let charges = transactions.filter { transaction in
            guard transaction.amount < 0, !transaction.isInternalTransfer else { return false }
            if let account = transaction.account, account.kind == .loan { return false }
            // Hipoteca, suministros, seguros, impuestos… son recibos recurrentes, no suscripciones.
            guard !transaction.category.isRecurringBillCategory else { return false }
            let key = CategorizationEngine.merchantKey(for: transaction)
            return key.count >= 2
        }

        let grouped = Dictionary(grouping: charges) { CategorizationEngine.merchantKey(for: $0) }
        var detected: [DetectedSubscription] = []

        for (merchantKey, group) in grouped {
            let clusters = amountClusters(for: group)
            for cluster in clusters {
                if let subscription = analyze(
                    cluster: cluster,
                    merchantKey: merchantKey,
                    referenceDate: referenceDate,
                    calendar: calendar
                ) {
                    detected.append(subscription)
                }
            }
        }

        return detected.sorted { lhs, rhs in
            if lhs.nextChargeDate != rhs.nextChargeDate {
                return lhs.nextChargeDate < rhs.nextChargeDate
            }
            return lhs.annualCost > rhs.annualCost
        }
    }

    /// Agrupa cobros del mismo comercio por importes similares (±10 % con mínimo de 1 €).
    private static func amountClusters(for transactions: [Transaction]) -> [[Transaction]] {
        let sorted = transactions.sorted { $0.bookingDate < $1.bookingDate }
        var clusters: [[Transaction]] = []

        for transaction in sorted {
            let magnitude = transaction.amount.absoluteValue
            var bestIndex: Int?
            var bestDifference: Decimal?

            for (index, cluster) in clusters.enumerated() {
                let count = Decimal(cluster.count)
                let mean = cluster.reduce(Decimal.zero) { $0 + $1.amount.absoluteValue } / count
                let tolerance = max(minimumTolerance, (mean * similarityRatio).roundedMoney())
                let difference = (magnitude - mean).absoluteValue
                guard difference <= tolerance else { continue }
                if bestDifference == nil || difference < bestDifference! {
                    bestDifference = difference
                    bestIndex = index
                }
            }

            if let bestIndex {
                clusters[bestIndex].append(transaction)
            } else {
                clusters.append([transaction])
            }
        }
        return clusters
    }

    private static func analyze(
        cluster: [Transaction],
        merchantKey: String,
        referenceDate: Date,
        calendar: Calendar
    ) -> DetectedSubscription? {
        let sorted = cluster.sorted { $0.bookingDate < $1.bookingDate }
        guard sorted.count >= 2 else { return nil }

        let days = sorted.map { calendar.startOfDay(for: $0.bookingDate) }
        var intervals: [Int] = []
        for index in 1..<days.count {
            let interval = calendar.dateComponents([.day], from: days[index - 1], to: days[index]).day ?? 0
            intervals.append(interval)
        }

        let isMonthly = sorted.count >= 3 && intervals.allSatisfy { monthlyIntervalRange.contains($0) }
        let isAnnual = sorted.count >= 2 && intervals.allSatisfy { annualIntervalRange.contains($0) }

        let cadence: SubscriptionCadence
        if isAnnual {
            cadence = .annual
        } else if isMonthly {
            cadence = .monthly
        } else {
            return nil
        }

        guard let latest = sorted.last else { return nil }
        let lastDay = calendar.startOfDay(for: latest.bookingDate)
        let referenceDay = calendar.startOfDay(for: referenceDate)
        let daysSinceLast = calendar.dateComponents([.day], from: lastDay, to: referenceDay).day ?? 0

        // Si el último cobro es demasiado antiguo, probablemente la suscripción se canceló.
        let maximumAge = cadence == .monthly ? 45 : 400
        guard daysSinceLast <= maximumAge else { return nil }

        let amount = latest.amount.absoluteValue.roundedMoney()
        let rawName = latest.merchantName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayName = prettyName(rawName.isEmpty ? latest.displayTitle : rawName)
        let category = latest.category == .other ? .subscriptions : latest.category

        var nextCharge = calendar.date(byAdding: .month, value: cadence.months, to: lastDay) ?? lastDay
        var safety = 0
        while nextCharge <= referenceDay && safety < 24 {
            nextCharge = calendar.date(byAdding: .month, value: cadence.months, to: nextCharge) ?? nextCharge
            safety += 1
        }

        let monthlyEquivalent: Decimal
        let annualCost: Decimal
        switch cadence {
        case .monthly:
            monthlyEquivalent = amount
            annualCost = (amount * 12).roundedMoney()
        case .annual:
            monthlyEquivalent = (amount / 12).roundedMoney()
            annualCost = amount
        }

        let key = "\(merchantKey)|\(cadence.rawValue)|\(amount)"
        return DetectedSubscription(
            key: key,
            merchantName: displayName,
            category: category,
            amount: amount,
            cadence: cadence,
            nextChargeDate: nextCharge,
            lastChargeDate: latest.bookingDate,
            monthlyEquivalent: monthlyEquivalent,
            annualCost: annualCost,
            accountName: latest.account?.displayName,
            occurrences: sorted.count,
            transactionIDs: sorted.map(\.id)
        )
    }

    private static func prettyName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Suscripción" }
        let letters = trimmed.filter(\.isLetter)
        let isAllCaps = !letters.isEmpty && letters == letters.uppercased() && letters != letters.lowercased()
        guard isAllCaps else { return trimmed }
        // Capitaliza solo la primera letra de cada palabra: "NETFLIX.COM" → "Netflix.com".
        return trimmed
            .split(whereSeparator: { $0.isWhitespace })
            .map { token -> String in
                guard let first = token.first else { return String(token) }
                return String(first).uppercased() + String(token.dropFirst()).lowercased()
            }
            .joined(separator: " ")
    }

    // MARK: - Persistencia

    /// Sincroniza las suscripciones detectadas con SwiftData, conservando las descartadas por el usuario.
    @discardableResult
    static func sync(
        transactions: [Transaction],
        existing: [SubscriptionItem],
        context: ModelContext,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) throws -> [DetectedSubscription] {
        let detected = detect(from: transactions, referenceDate: referenceDate, calendar: calendar)
        let detectedKeys = Set(detected.map(\.key))
        let existingByKey = Dictionary(existing.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })

        for item in existing where !item.isDismissed && !detectedKeys.contains(item.key) {
            context.delete(item)
        }

        for subscription in detected {
            if let item = existingByKey[subscription.key] {
                item.merchantName = subscription.merchantName
                item.category = subscription.category
                item.amount = subscription.amount
                item.cadence = subscription.cadence
                item.nextChargeDate = subscription.nextChargeDate
                item.lastChargeDate = subscription.lastChargeDate
                item.monthlyEquivalent = subscription.monthlyEquivalent
                item.annualCost = subscription.annualCost
                item.accountName = subscription.accountName
                item.updatedAt = referenceDate
            } else {
                let item = SubscriptionItem(
                    key: subscription.key,
                    merchantName: subscription.merchantName,
                    category: subscription.category,
                    amount: subscription.amount,
                    cadence: subscription.cadence,
                    nextChargeDate: subscription.nextChargeDate,
                    lastChargeDate: subscription.lastChargeDate,
                    monthlyEquivalent: subscription.monthlyEquivalent,
                    annualCost: subscription.annualCost,
                    accountName: subscription.accountName,
                    createdAt: referenceDate,
                    updatedAt: referenceDate
                )
                context.insert(item)
            }
        }
        try context.save()
        return detected
    }

    static func monthlyTotal(of items: [SubscriptionItem]) -> Decimal {
        items
            .filter { !$0.isDismissed }
            .reduce(Decimal.zero) { $0 + $1.monthlyEquivalent }
            .roundedMoney()
    }

    static func annualTotal(of items: [SubscriptionItem]) -> Decimal {
        items
            .filter { !$0.isDismissed }
            .reduce(Decimal.zero) { $0 + $1.annualCost }
            .roundedMoney()
    }
}
