import Foundation
import Testing
@testable import Hucha

@Suite("BankLogoCatalog")
@MainActor
struct BankLogoCatalogTests {

    @Test("Reconoce las variantes reales de los bancos solicitados")
    func recognizesRequestedBanks() {
        let cases: [(String, BankLogoCatalog.Bank)] = [
            ("BBVA ES", .bbva),
            ("CaixaBank Particulares", .caixaBank),
            ("imaginBank", .imagin),
            ("Banco Santander", .santander),
            ("Openbank", .openbank),
            ("Banco Sabadell", .sabadell),
            ("ING España", .ing),
            ("Bankinter", .bankinter),
            ("ABANCA", .abanca),
            ("Cajamar", .cajamar),
            ("Caja Rural Central", .cajaRural),
            ("MyInvestor", .myInvestor)
        ]
        for (input, expected) in cases {
            #expect(BankLogoCatalog.bank(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Reconoce otros bancos habituales en España (country=ES)")
    func recognizesOtherSpanishBanks() {
        let cases: [(String, BankLogoCatalog.Bank)] = [
            ("Unicaja Banco", .unicaja),
            ("Ibercaja Banco, S.A.", .ibercaja),
            ("Kutxabank", .kutxabank),
            ("EVO Banco", .evoBanco),
            ("Revolut Bank", .revolut),
            ("N26 Bank GmbH", .n26),
            ("Trade Republic Bank GmbH", .tradeRepublic),
            ("Wise Europe SA", .wise),
            ("Bunq B.V.", .bunq)
        ]
        for (input, expected) in cases {
            #expect(BankLogoCatalog.bank(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Ignora mayúsculas, acentos, sufijos societarios y variantes digitales")
    func normalization() {
        let cases: [(String, BankLogoCatalog.Bank)] = [
            ("bbva, s.a.", .bbva),
            ("BBVA Banca Digital", .bbva),
            ("CAIXABANK", .caixaBank),
            ("CaixaBank Banca Digital", .caixaBank),
            ("Caixa Bank", .caixaBank),
            ("Imagin Bank", .imagin),
            ("IMAGIN", .imagin),
            ("Santander ES", .santander),
            ("Santander Particulares", .santander),
            ("Open Bank, S.A.", .openbank),
            ("Openbank España", .openbank),
            ("Banco de Sabadell, S.A.", .sabadell),
            ("ING Bank NV", .ing),
            ("ING Direct", .ing),
            ("Bankinter S.A.", .bankinter),
            ("Abanca Corporación Bancaria", .abanca),
            ("Cajamar Caja Rural", .cajamar),
            ("Caja Rural del Sur", .cajaRural),
            ("Caixa Rural", .cajaRural),
            ("MYINVESTOR BANK", .myInvestor),
            ("Andbank MyInvestor", .myInvestor)
        ]
        for (input, expected) in cases {
            #expect(BankLogoCatalog.bank(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
        #expect(BankLogoCatalog.normalizedBankName("BBVA ES") == "bbva")
        #expect(BankLogoCatalog.normalizedBankName("CaixaBank Particulares") == "caixabank")
        #expect(BankLogoCatalog.normalizedBankName("ING España") == "ing")
        #expect(BankLogoCatalog.normalizedBankName("  ") == "")
    }

    @Test("Devuelve nil para bancos regionales fuera del catálogo")
    func rejectsUnknownRegionalBanks() {
        let unknown = [
            "Banca March",
            "Laboral Kutxa",
            "Caja Laboral",
            "Caja de Ingenieros",
            "Caixa Popular",
            "Targobank",
            "Banco Mediolanum",
            "Renta 4 Banco",
            "Triodos Bank",
            "Andbank",
            "Wizink",
            "",
            "   "
        ]
        for input in unknown {
            #expect(BankLogoCatalog.bank(for: input) == nil, "No debería reconocer «\(input)»")
        }
    }

    @Test("No confunde entidades parecidas entre sí")
    func avoidsFalsePositives() {
        #expect(BankLogoCatalog.bank(for: "Openbank") == .openbank)
        #expect(BankLogoCatalog.bank(for: "Cajamar Caja Rural") == .cajamar)
        #expect(BankLogoCatalog.bank(for: "Caja Rural Central") == .cajaRural)
        #expect(BankLogoCatalog.bank(for: "Caja de Ingenieros") == nil)
        #expect(BankLogoCatalog.bank(for: "Caixa Popular") == nil)
        #expect(BankLogoCatalog.bank(for: "Kutxabank") == .kutxabank)
        #expect(BankLogoCatalog.bank(for: "Laboral Kutxa") == nil)
    }

    @Test("Cada banco se reconoce por su nombre comercial")
    func selfRecognition() {
        #expect(BankLogoCatalog.Bank.allCases.count == 21)
        for bank in BankLogoCatalog.Bank.allCases {
            #expect(!bank.displayName.isEmpty)
            #expect(BankLogoCatalog.bank(for: bank.displayName) == bank, "El nombre «\(bank.displayName)» debería resolver a \(bank)")
        }
    }

    @Test("Genera monogramas limpios para el fallback")
    func monograms() {
        #expect(BankLogoCatalog.monogram(for: "Banca March") == "BM")
        #expect(BankLogoCatalog.monogram(for: "Caja de Ingenieros") == "CI")
        #expect(BankLogoCatalog.monogram(for: "Laboral Kutxa") == "LK")
        #expect(BankLogoCatalog.monogram(for: "Targobank") == "T")
        #expect(BankLogoCatalog.monogram(for: "  ") == nil)
        #expect(BankLogoCatalog.monogram(for: "") == nil)
    }
}
