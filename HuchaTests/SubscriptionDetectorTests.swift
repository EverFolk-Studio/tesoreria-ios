import Foundation
import SwiftData
import Testing
@testable import Hucha

@Suite("SubscriptionDetector")
@MainActor
struct SubscriptionDetectorTests {

    @Test("Detecta suscripción mensual con 3 o más cobros cada 26–35 días")
    func detectsMonthly() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta Nómina BBVA")
        let reference = TestCalendar.date(2026, 3, 20)

        let charges = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "NETFLIX.COM", date: TestCalendar.date(2026, 1, 5)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "NETFLIX.COM", date: TestCalendar.date(2026, 2, 5)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "NETFLIX.COM", date: TestCalendar.date(2026, 3, 5))
        ]

        let detected = SubscriptionDetector.detect(from: charges, referenceDate: reference, calendar: TestCalendar.utc)
        #expect(detected.count == 1)
        let item = try #require(detected.first)
        #expect(item.merchantName == "Netflix.com")
        #expect(item.cadence == .monthly)
        #expect(item.amount == TestCalendar.decimal("12.99"))
        #expect(item.monthlyEquivalent == TestCalendar.decimal("12.99"))
        #expect(item.annualCost == TestCalendar.decimal("155.88"))
        #expect(item.nextChargeDate == TestCalendar.date(2026, 4, 5, hour: 0))
        #expect(item.lastChargeDate == TestCalendar.date(2026, 3, 5))
        #expect(item.occurrences == 3)
        #expect(item.category == .subscriptions)
        #expect(item.transactionIDs.count == 3)
        #expect(item.accountName == "Cuenta Nómina BBVA")
    }

    @Test("Exige al menos 3 cobros mensuales y permite importes similares (±10 %)")
    func monthlyRequiresThreeAndSimilarAmounts() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let reference = TestCalendar.date(2026, 3, 20)

        let onlyTwo = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-9.99"), merchant: "Spotify", date: TestCalendar.date(2026, 1, 10)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-9.99"), merchant: "Spotify", date: TestCalendar.date(2026, 2, 10))
        ]
        #expect(SubscriptionDetector.detect(from: onlyTwo, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        // Tres cobros con una subida de precio moderada se agrupan en una sola suscripción.
        let similar = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-9.99"), merchant: "Spotify", date: TestCalendar.date(2026, 1, 10)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-9.99"), merchant: "Spotify", date: TestCalendar.date(2026, 2, 10)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-10.49"), merchant: "Spotify", date: TestCalendar.date(2026, 3, 10))
        ]
        let detected = SubscriptionDetector.detect(from: similar, referenceDate: reference, calendar: TestCalendar.utc)
        #expect(detected.count == 1)
        #expect(detected.first?.occurrences == 3)
        #expect(detected.first?.amount == TestCalendar.decimal("10.49"))
    }

    @Test("Detecta suscripción anual con 2 cobros separados 350–380 días")
    func detectsAnnual() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Tarjeta")
        let reference = TestCalendar.date(2026, 3, 20)

        let charges = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-49.90"), merchant: "Amazon Prime", date: TestCalendar.date(2025, 3, 10)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-49.90"), merchant: "Amazon Prime", date: TestCalendar.date(2026, 3, 10))
        ]

        let detected = SubscriptionDetector.detect(from: charges, referenceDate: reference, calendar: TestCalendar.utc)
        #expect(detected.count == 1)
        let item = try #require(detected.first)
        #expect(item.cadence == .annual)
        #expect(item.annualCost == TestCalendar.decimal("49.90"))
        #expect(item.monthlyEquivalent == TestCalendar.decimal("4.16"))
        #expect(item.nextChargeDate == TestCalendar.date(2027, 3, 10, hour: 0))
        #expect(item.occurrences == 2)
        #expect(item.category == .subscriptions)
    }

    @Test("Descarta cobros de categorías de recibos recurrentes y cuentas de préstamo")
    func excludesRecurringBillsAndLoans() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let loanAccount = TestStore.addAccount(context: context, name: "Préstamo Personal", type: "LOAN")
        let reference = TestCalendar.date(2026, 3, 20)

        let utilities = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-65.10"), merchant: "Iberdrola", date: TestCalendar.date(2026, 1, 12), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-65.10"), merchant: "Iberdrola", date: TestCalendar.date(2026, 2, 12), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-65.10"), merchant: "Iberdrola", date: TestCalendar.date(2026, 3, 12), category: .utilities)
        ]
        #expect(SubscriptionDetector.detect(from: utilities, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        let housing = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Recibo hipoteca", date: TestCalendar.date(2026, 1, 1), category: .housing),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Recibo hipoteca", date: TestCalendar.date(2026, 2, 1), category: .housing),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-812.45"), merchant: "Recibo hipoteca", date: TestCalendar.date(2026, 3, 1), category: .housing)
        ]
        #expect(SubscriptionDetector.detect(from: housing, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        // Aunque esté categorizado como ocio, un cargo en cuenta de préstamo no es suscripción.
        let loanCharges = [
            TestStore.addTransaction(context: context, account: loanAccount, amount: TestCalendar.decimal("-245.60"), merchant: "Cuota coche", date: TestCalendar.date(2026, 1, 15), category: .leisure),
            TestStore.addTransaction(context: context, account: loanAccount, amount: TestCalendar.decimal("-245.60"), merchant: "Cuota coche", date: TestCalendar.date(2026, 2, 15), category: .leisure),
            TestStore.addTransaction(context: context, account: loanAccount, amount: TestCalendar.decimal("-245.60"), merchant: "Cuota coche", date: TestCalendar.date(2026, 3, 15), category: .leisure)
        ]
        #expect(SubscriptionDetector.detect(from: loanCharges, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)
    }

    @Test("Ignora suscripciones canceladas (último cobro demasiado antiguo) y traspasos internos")
    func excludesStaleAndInternalTransfers() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let reference = TestCalendar.date(2026, 6, 1)

        let stale = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-11.99"), merchant: "Disney Plus", date: TestCalendar.date(2025, 11, 15)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-11.99"), merchant: "Disney Plus", date: TestCalendar.date(2025, 12, 15)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-11.99"), merchant: "Disney Plus", date: TestCalendar.date(2026, 1, 15))
        ]
        #expect(SubscriptionDetector.detect(from: stale, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        let internalTransfers = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-300"), merchant: "Traspaso ahorro", date: TestCalendar.date(2026, 1, 20), isInternalTransfer: true),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-300"), merchant: "Traspaso ahorro", date: TestCalendar.date(2026, 2, 20), isInternalTransfer: true),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-300"), merchant: "Traspaso ahorro", date: TestCalendar.date(2026, 3, 20), isInternalTransfer: true)
        ]
        #expect(SubscriptionDetector.detect(from: internalTransfers, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)
    }

    @Test("sync persiste, actualiza, elimina obsoletas y conserva las descartadas")
    func syncPersistence() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta Nómina BBVA")
        let reference = TestCalendar.date(2026, 3, 20)

        let netflix = "netflix com|monthly|12.99"
        let dismissedNetflix = SubscriptionItem(
            key: netflix,
            merchantName: "Netflix",
            category: .other,
            amount: TestCalendar.decimal("10"),
            cadence: .monthly,
            nextChargeDate: TestCalendar.date(2026, 1, 1),
            lastChargeDate: TestCalendar.date(2025, 12, 1),
            monthlyEquivalent: TestCalendar.decimal("10"),
            annualCost: TestCalendar.decimal("120"),
            isDismissed: true
        )
        let staleSpotify = SubscriptionItem(
            key: "spotify|monthly|9.99",
            merchantName: "Spotify",
            category: .subscriptions,
            amount: TestCalendar.decimal("9.99"),
            cadence: .monthly,
            nextChargeDate: TestCalendar.date(2026, 4, 1),
            lastChargeDate: TestCalendar.date(2026, 3, 1),
            monthlyEquivalent: TestCalendar.decimal("9.99"),
            annualCost: TestCalendar.decimal("119.88"),
            isDismissed: false
        )
        context.insert(dismissedNetflix)
        context.insert(staleSpotify)
        try context.save()

        let charges = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "NETFLIX.COM", date: TestCalendar.date(2026, 1, 5)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "NETFLIX.COM", date: TestCalendar.date(2026, 2, 5)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "NETFLIX.COM", date: TestCalendar.date(2026, 3, 5))
        ]

        let detected = try SubscriptionDetector.sync(
            transactions: charges,
            existing: [dismissedNetflix, staleSpotify],
            context: context,
            referenceDate: reference,
            calendar: TestCalendar.utc
        )
        #expect(detected.count == 1)

        var stored = try context.fetch(FetchDescriptor<SubscriptionItem>())
        #expect(stored.count == 1)
        let updated = try #require(stored.first)
        #expect(updated.key == netflix)
        #expect(updated.isDismissed)
        #expect(updated.amount == TestCalendar.decimal("12.99"))
        #expect(updated.merchantName == "Netflix.com")
        #expect(updated.nextChargeDate == TestCalendar.date(2026, 4, 5, hour: 0))
        // Las descartadas no cuentan en los totales.
        #expect(SubscriptionDetector.monthlyTotal(of: stored) == .zero)
        #expect(SubscriptionDetector.annualTotal(of: stored) == .zero)

        // Restaurada: vuelve a contar en totales.
        updated.isDismissed = false
        try context.save()
        stored = try context.fetch(FetchDescriptor<SubscriptionItem>())
        #expect(SubscriptionDetector.monthlyTotal(of: stored) == TestCalendar.decimal("12.99"))
        #expect(SubscriptionDetector.annualTotal(of: stored) == TestCalendar.decimal("155.88"))

        // Nueva suscripción: se inserta sin duplicar la existente.
        let more = charges + [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-5.99"), merchant: "iCloud", date: TestCalendar.date(2026, 1, 2)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-5.99"), merchant: "iCloud", date: TestCalendar.date(2026, 2, 2)),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-5.99"), merchant: "iCloud", date: TestCalendar.date(2026, 3, 2))
        ]
        let secondPass = try SubscriptionDetector.sync(
            transactions: more,
            existing: stored,
            context: context,
            referenceDate: reference,
            calendar: TestCalendar.utc
        )
        #expect(secondPass.count == 2)
        let finalItems = try context.fetch(FetchDescriptor<SubscriptionItem>())
        #expect(finalItems.count == 2)
        #expect(SubscriptionDetector.monthlyTotal(of: finalItems) == TestCalendar.decimal("18.98"))
        #expect(SubscriptionDetector.annualTotal(of: finalItems) == TestCalendar.decimal("227.76"))
    }
}
