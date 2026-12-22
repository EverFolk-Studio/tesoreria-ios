import Foundation
import Testing
@testable import Hucha

@Suite("InternalTransferDetector")
@MainActor
struct InternalTransferDetectorTests {

    @Test("Detecta traspasos entre cuentas propias con importes opuestos y ±3 días")
    func detectsOppositeAmountsDifferentAccounts() throws {
        let context = try TestStore.makeContext()
        let bbva = TestStore.addConnection(context: context, name: "BBVA")
        let ing = TestStore.addConnection(context: context, name: "ING")
        let source = TestStore.addAccount(context: context, name: "Cuenta Nómina BBVA", balance: 2000, connection: bbva)
        let target = TestStore.addAccount(context: context, name: "Cuenta Naranja ING", balance: 500, connection: ing)

        let outflow = TestStore.addTransaction(
            context: context,
            account: source,
            amount: TestCalendar.decimal("-250.00"),
            merchant: "Traspaso a ING",
            date: TestCalendar.date(2026, 3, 10, hour: 9)
        )
        let inflow = TestStore.addTransaction(
            context: context,
            account: target,
            amount: TestCalendar.decimal("250.00"),
            merchant: "Traspaso desde BBVA",
            date: TestCalendar.date(2026, 3, 12, hour: 18)
        )

        let matches = InternalTransferDetector.findMatches(in: [outflow, inflow], calendar: TestCalendar.utc)
        #expect(matches.count == 1)
        #expect(matches.first?.outflowID == outflow.id)
        #expect(matches.first?.inflowID == inflow.id)
        #expect(matches.first?.amount == TestCalendar.decimal("250"))

        let marked = InternalTransferDetector.detectAndMark(transactions: [outflow, inflow], calendar: TestCalendar.utc)
        #expect(marked == 2)
        #expect(outflow.isInternalTransfer)
        #expect(inflow.isInternalTransfer)
        // Categorías automáticas pasan a «transfers».
        #expect(outflow.category == .transfers)
        #expect(inflow.category == .transfers)
    }

    @Test("Acepta diferencias de hasta 0,01 € pero no de 0,02 €")
    func tolerance() throws {
        let context = try TestStore.makeContext()
        let connection = TestStore.addConnection(context: context, name: "BBVA")
        let first = TestStore.addAccount(context: context, name: "Cuenta A", connection: connection)
        let second = TestStore.addAccount(context: context, name: "Cuenta B", connection: connection)

        let outflow = TestStore.addTransaction(
            context: context,
            account: first,
            amount: TestCalendar.decimal("-100.00"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 10)
        )
        let almostEqual = TestStore.addTransaction(
            context: context,
            account: second,
            amount: TestCalendar.decimal("100.01"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 10)
        )
        let tooDifferent = TestStore.addTransaction(
            context: context,
            account: second,
            amount: TestCalendar.decimal("100.02"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 10)
        )

        let accepted = InternalTransferDetector.findMatches(in: [outflow, almostEqual], calendar: TestCalendar.utc)
        #expect(accepted.count == 1)
        #expect(accepted.first?.inflowID == almostEqual.id)

        let rejected = InternalTransferDetector.findMatches(in: [outflow, tooDifferent], calendar: TestCalendar.utc)
        #expect(rejected.isEmpty)
    }

    @Test("No empareja la misma cuenta, más de 3 días ni importes del mismo signo")
    func exclusions() throws {
        let context = try TestStore.makeContext()
        let connection = TestStore.addConnection(context: context, name: "BBVA")
        let first = TestStore.addAccount(context: context, name: "Cuenta A", connection: connection)
        let second = TestStore.addAccount(context: context, name: "Cuenta B", connection: connection)

        // Misma cuenta: no es traspaso interno.
        let sameAccountOut = TestStore.addTransaction(
            context: context,
            account: first,
            amount: TestCalendar.decimal("-75"),
            merchant: "Compra",
            date: TestCalendar.date(2026, 3, 1)
        )
        let sameAccountIn = TestStore.addTransaction(
            context: context,
            account: first,
            amount: TestCalendar.decimal("75"),
            merchant: "Devolución",
            date: TestCalendar.date(2026, 3, 1)
        )
        #expect(InternalTransferDetector.findMatches(in: [sameAccountOut, sameAccountIn], calendar: TestCalendar.utc).isEmpty)

        // 4 días de diferencia: fuera de la ventana de ±3 días.
        let out = TestStore.addTransaction(
            context: context,
            account: first,
            amount: TestCalendar.decimal("-120"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 1)
        )
        let tooLate = TestStore.addTransaction(
            context: context,
            account: second,
            amount: TestCalendar.decimal("120"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 5)
        )
        #expect(InternalTransferDetector.findMatches(in: [out, tooLate], calendar: TestCalendar.utc).isEmpty)

        // En el límite exacto de 3 días sí empareja.
        let boundary = TestStore.addTransaction(
            context: context,
            account: second,
            amount: TestCalendar.decimal("120"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 4)
        )
        #expect(InternalTransferDetector.findMatches(in: [out, boundary], calendar: TestCalendar.utc).count == 1)

        // Dos cargos (mismo signo) nunca forman pareja.
        let otherOut = TestStore.addTransaction(
            context: context,
            account: second,
            amount: TestCalendar.decimal("-120"),
            merchant: "Compra",
            date: TestCalendar.date(2026, 3, 1)
        )
        #expect(InternalTransferDetector.findMatches(in: [out, otherOut], calendar: TestCalendar.utc).isEmpty)
    }

    @Test("Emparejamiento uno a uno: cada movimiento se usa como máximo una vez")
    func oneToOne() throws {
        let context = try TestStore.makeContext()
        let connection = TestStore.addConnection(context: context, name: "BBVA")
        let first = TestStore.addAccount(context: context, name: "Cuenta A", connection: connection)
        let second = TestStore.addAccount(context: context, name: "Cuenta B", connection: connection)

        let out1 = TestStore.addTransaction(context: context, account: first, amount: TestCalendar.decimal("-50"), merchant: "Traspaso 1", date: TestCalendar.date(2026, 3, 1))
        let out2 = TestStore.addTransaction(context: context, account: first, amount: TestCalendar.decimal("-50"), merchant: "Traspaso 2", date: TestCalendar.date(2026, 3, 2))
        let in1 = TestStore.addTransaction(context: context, account: second, amount: TestCalendar.decimal("50"), merchant: "Traspaso 1", date: TestCalendar.date(2026, 3, 2))
        let in2 = TestStore.addTransaction(context: context, account: second, amount: TestCalendar.decimal("50"), merchant: "Traspaso 2", date: TestCalendar.date(2026, 3, 3))

        let matches = InternalTransferDetector.findMatches(in: [out1, out2, in1, in2], calendar: TestCalendar.utc)
        #expect(matches.count == 2)
        let outflowIDs = Set(matches.map(\.outflowID))
        let inflowIDs = Set(matches.map(\.inflowID))
        #expect(outflowIDs == Set([out1.id, out2.id]))
        #expect(inflowIDs == Set([in1.id, in2.id]))
    }

    @Test("recompute limpia marcas automáticas obsoletas y respeta las manuales")
    func recompute() throws {
        let context = try TestStore.makeContext()
        let connection = TestStore.addConnection(context: context, name: "BBVA")
        let first = TestStore.addAccount(context: context, name: "Cuenta A", connection: connection)
        let second = TestStore.addAccount(context: context, name: "Cuenta B", connection: connection)

        // Marca obsoleta: ya no tiene pareja.
        let stale = TestStore.addTransaction(
            context: context,
            account: first,
            amount: TestCalendar.decimal("-30"),
            merchant: "Cargo suelto",
            date: TestCalendar.date(2026, 2, 1),
            category: .transfers,
            isInternalTransfer: true
        )

        let out = TestStore.addTransaction(
            context: context,
            account: first,
            amount: TestCalendar.decimal("-400"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 10)
        )
        let inflow = TestStore.addTransaction(
            context: context,
            account: second,
            amount: TestCalendar.decimal("400"),
            merchant: "Traspaso",
            date: TestCalendar.date(2026, 3, 10)
        )
        // Traspaso marcado a mano como manual: conserva su categoría.
        let manual = TestStore.addTransaction(
            context: context,
            account: second,
            amount: TestCalendar.decimal("-90"),
            merchant: "Traspaso manual",
            date: TestCalendar.date(2026, 3, 11),
            category: .savings,
            isInternalTransfer: true,
            isManualCategory: true
        )
        let manualIn = TestStore.addTransaction(
            context: context,
            account: first,
            amount: TestCalendar.decimal("90"),
            merchant: "Traspaso manual",
            date: TestCalendar.date(2026, 3, 11)
        )

        let all = [stale, out, inflow, manual, manualIn]
        let marked = InternalTransferDetector.recompute(transactions: all, calendar: TestCalendar.utc)
        #expect(marked == 2) // out + inflow; manual y manualIn ya estaban o son manuales.
        #expect(!stale.isInternalTransfer)
        #expect(out.isInternalTransfer)
        #expect(inflow.isInternalTransfer)
        #expect(manual.isInternalTransfer)
        #expect(manual.category == .savings)
    }
}
