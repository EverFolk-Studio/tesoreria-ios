import Foundation
import SwiftData
import Testing
@testable import Hucha

@Suite("BillForecastEngine")
@MainActor
struct BillForecastEngineTests {

    @Test("Detecta recibo mensual tolerando variación de importe y calcula el total a 30 días")
    func detectsMonthlyWithAmountVariation() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta Corriente CaixaBank")
        let reference = TestCalendar.date(2026, 3, 20)

        let charges = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-60.00"), merchant: "Iberdrola", concept: "Recibo luz", date: TestCalendar.date(2026, 1, 12), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-82.00"), merchant: "Iberdrola", concept: "Recibo luz", date: TestCalendar.date(2026, 2, 12), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-70.00"), merchant: "Iberdrola", concept: "Recibo luz", date: TestCalendar.date(2026, 3, 12), category: .utilities)
        ]

        let bills = BillForecastEngine.detect(from: charges, referenceDate: reference, calendar: TestCalendar.utc)
        #expect(bills.count == 1)
        let bill = try #require(bills.first)
        #expect(bill.merchantName == "Iberdrola")
        #expect(bill.category == .utilities)
        #expect(bill.cadence == .monthly)
        #expect(bill.estimatedAmount == TestCalendar.decimal("70.67"))
        #expect(bill.lastPaidAmount == TestCalendar.decimal("70.00"))
        #expect(bill.lastPaidDate == TestCalendar.date(2026, 3, 12))
        #expect(bill.expectedDate == TestCalendar.date(2026, 4, 12, hour: 0))
        #expect(bill.accountName == "Cuenta Corriente CaixaBank")
        #expect(bill.occurrences == 3)
        #expect(bill.id == "iberdrola|monthly")

        let total = BillForecastEngine.totalDue(bills, withinDays: 30, from: reference, calendar: TestCalendar.utc)
        #expect(total == TestCalendar.decimal("70.67"))
        #expect(BillForecastEngine.countDue(bills, withinDays: 30, from: reference, calendar: TestCalendar.utc) == 1)
        #expect(BillForecastEngine.totalUpcoming(from: charges, withinDays: 30, referenceDate: reference, calendar: TestCalendar.utc) == TestCalendar.decimal("70.67"))
    }

    @Test("Detecta periodicidad bimestral (55–68 días)")
    func detectsBimonthly() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let reference = TestCalendar.date(2026, 6, 20)

        let charges = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-24.15"), merchant: "Canal de Isabel II", concept: "Recibo agua", date: TestCalendar.date(2026, 1, 10), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-31.40"), merchant: "Canal de Isabel II", concept: "Recibo agua", date: TestCalendar.date(2026, 3, 10), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-27.90"), merchant: "Canal de Isabel II", concept: "Recibo agua", date: TestCalendar.date(2026, 5, 10), category: .utilities)
        ]

        let bills = BillForecastEngine.detect(from: charges, referenceDate: reference, calendar: TestCalendar.utc)
        let bill = try #require(bills.first)
        #expect(bills.count == 1)
        #expect(bill.cadence == .bimonthly)
        #expect(bill.expectedDate == TestCalendar.date(2026, 7, 10, hour: 0))
        #expect(bill.estimatedAmount == TestCalendar.decimal("27.82"))
        #expect(BillForecastEngine.totalDue(bills, withinDays: 30, from: reference, calendar: TestCalendar.utc) == TestCalendar.decimal("27.82"))
    }

    @Test("Detecta periodicidad trimestral (82–100 días)")
    func detectsQuarterly() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let reference = TestCalendar.date(2026, 9, 20)

        let charges = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-45.00"), merchant: "Aguas de Madrid", concept: "Trimestre agua", date: TestCalendar.date(2026, 1, 15), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-48.00"), merchant: "Aguas de Madrid", concept: "Trimestre agua", date: TestCalendar.date(2026, 4, 15), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-42.00"), merchant: "Aguas de Madrid", concept: "Trimestre agua", date: TestCalendar.date(2026, 7, 15), category: .utilities)
        ]

        let bills = BillForecastEngine.detect(from: charges, referenceDate: reference, calendar: TestCalendar.utc)
        let bill = try #require(bills.first)
        #expect(bills.count == 1)
        #expect(bill.cadence == .quarterly)
        #expect(bill.expectedDate == TestCalendar.date(2026, 10, 15, hour: 0))
        #expect(bill.estimatedAmount == TestCalendar.decimal("45.00"))
        #expect(BillForecastEngine.totalDue(bills, withinDays: 30, from: reference, calendar: TestCalendar.utc) == TestCalendar.decimal("45.00"))
    }

    @Test("Detecta periodicidad anual (350–380 días) y solo suma lo que vence en 30 días")
    func detectsAnnual() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let charges = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-320.00"), merchant: "Mapfre", concept: "Seguro hogar", date: TestCalendar.date(2025, 3, 10), category: .insurance),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-340.00"), merchant: "Mapfre", concept: "Seguro hogar", date: TestCalendar.date(2026, 3, 10), category: .insurance)
        ]

        let marchReference = TestCalendar.date(2026, 3, 20)
        let marchBills = BillForecastEngine.detect(from: charges, referenceDate: marchReference, calendar: TestCalendar.utc)
        let bill = try #require(marchBills.first)
        #expect(marchBills.count == 1)
        #expect(bill.cadence == .annual)
        #expect(bill.expectedDate == TestCalendar.date(2027, 3, 10, hour: 0))
        #expect(bill.estimatedAmount == TestCalendar.decimal("330.00"))
        // Falta casi un año: no entra en los próximos 30 días.
        #expect(BillForecastEngine.totalDue(marchBills, withinDays: 30, from: marchReference, calendar: TestCalendar.utc) == .zero)
        #expect(BillForecastEngine.upcoming(from: charges, withinDays: 30, referenceDate: marchReference, calendar: TestCalendar.utc).isEmpty)

        // Un mes antes del vencimiento sí cuenta en los próximos 30 días.
        let februaryReference = TestCalendar.date(2027, 2, 20)
        let februaryBills = BillForecastEngine.detect(from: charges, referenceDate: februaryReference, calendar: TestCalendar.utc)
        #expect(februaryBills.first?.expectedDate == TestCalendar.date(2027, 3, 10, hour: 0))
        #expect(BillForecastEngine.totalDue(februaryBills, withinDays: 30, from: februaryReference, calendar: TestCalendar.utc) == TestCalendar.decimal("330.00"))
    }

    @Test("Rechaza variaciones de importe superiores al ±40 % y recibos puntuales")
    func rejectsExcessiveVariationAndOneOffs() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let reference = TestCalendar.date(2026, 3, 20)

        let tooVariable = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-50.00"), merchant: "Iberdrola", date: TestCalendar.date(2026, 1, 12), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-150.00"), merchant: "Iberdrola", date: TestCalendar.date(2026, 2, 12), category: .utilities)
        ]
        #expect(BillForecastEngine.detect(from: tooVariable, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        let single = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-65.00"), merchant: "Naturgy", date: TestCalendar.date(2026, 2, 12), category: .utilities)
        ]
        #expect(BillForecastEngine.detect(from: single, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)
    }

    @Test("Excluye categorías que no son recibos, traspasos internos, cuentas de préstamo y recibos antiguos")
    func excludesNonBillsTransfersLoansAndStale() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let loanAccount = TestStore.addAccount(context: context, name: "Préstamo", type: "LOAN")
        let reference = TestCalendar.date(2026, 3, 20)

        // Suscripción de ocio: no es un recibo de BillForecastEngine.
        let subscriptions = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "Netflix", date: TestCalendar.date(2026, 1, 5), category: .subscriptions),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "Netflix", date: TestCalendar.date(2026, 2, 5), category: .subscriptions),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-12.99"), merchant: "Netflix", date: TestCalendar.date(2026, 3, 5), category: .subscriptions)
        ]
        #expect(BillForecastEngine.detect(from: subscriptions, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        // Traspaso interno en categoría de recibos: excluido.
        let transfers = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-500"), merchant: "Cuenta Ahorro", date: TestCalendar.date(2026, 1, 1), category: .savings, isInternalTransfer: true),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-500"), merchant: "Cuenta Ahorro", date: TestCalendar.date(2026, 2, 1), category: .savings, isInternalTransfer: true)
        ]
        #expect(BillForecastEngine.detect(from: transfers, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        // Cuenta de préstamo: excluida aunque la categoría sea de recibos.
        let loanCharges = [
            TestStore.addTransaction(context: context, account: loanAccount, amount: TestCalendar.decimal("-245.60"), merchant: "Cuota coche", date: TestCalendar.date(2026, 1, 15), category: .debt),
            TestStore.addTransaction(context: context, account: loanAccount, amount: TestCalendar.decimal("-245.60"), merchant: "Cuota coche", date: TestCalendar.date(2026, 2, 15), category: .debt)
        ]
        #expect(BillForecastEngine.detect(from: loanCharges, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)

        // Recibo cancelado: último pago demasiado antiguo.
        let stale = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-65.00"), merchant: "Endesa", date: TestCalendar.date(2025, 10, 12), category: .utilities),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-66.00"), merchant: "Endesa", date: TestCalendar.date(2025, 11, 12), category: .utilities)
        ]
        #expect(BillForecastEngine.detect(from: stale, referenceDate: reference, calendar: TestCalendar.utc).isEmpty)
    }

    @Test("Ordena por fecha prevista y suma solo los recibos de los próximos 30 días")
    func sortsAndTotalsWithinWindow() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let reference = TestCalendar.date(2026, 3, 20)

        var charges: [Transaction] = []
        // Vence el 25 de marzo → dentro de 30 días (25.00).
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-25.00"), merchant: "Canal de Isabel II", date: TestCalendar.date(2026, 1, 25), category: .utilities))
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-25.00"), merchant: "Canal de Isabel II", date: TestCalendar.date(2026, 2, 25), category: .utilities))
        // Vence el 5 de abril → dentro de 30 días (50.00).
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-50.00"), merchant: "Movistar", date: TestCalendar.date(2026, 1, 5), category: .utilities))
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-50.00"), merchant: "Movistar", date: TestCalendar.date(2026, 2, 5), category: .utilities))
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-50.00"), merchant: "Movistar", date: TestCalendar.date(2026, 3, 5), category: .utilities))
        // Alquiler mensual (día 15): vence el 15 de abril → 26 días, dentro de la ventana (900.00).
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-900.00"), merchant: "Alquiler piso", date: TestCalendar.date(2026, 1, 15), category: .housing))
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-900.00"), merchant: "Alquiler piso", date: TestCalendar.date(2026, 2, 15), category: .housing))
        charges.append(TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-900.00"), merchant: "Alquiler piso", date: TestCalendar.date(2026, 3, 15), category: .housing))

        let bills = BillForecastEngine.detect(from: charges, referenceDate: reference, calendar: TestCalendar.utc)
        #expect(bills.count == 3)
        #expect(bills.map(\.expectedDate) == [
            TestCalendar.date(2026, 3, 25, hour: 0),
            TestCalendar.date(2026, 4, 5, hour: 0),
            TestCalendar.date(2026, 4, 15, hour: 0)
        ])
        #expect(BillForecastEngine.totalDue(bills, withinDays: 30, from: reference, calendar: TestCalendar.utc) == TestCalendar.decimal("975.00"))
        #expect(BillForecastEngine.upcoming(from: charges, withinDays: 30, referenceDate: reference, calendar: TestCalendar.utc).count == 3)
    }
}
