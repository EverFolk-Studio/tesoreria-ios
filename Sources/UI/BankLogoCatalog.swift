import Foundation

/// Catálogo local de bancos españoles (y neobancos habituales en España) para dibujar
/// sus logos vectoriales 100 % offline. Reconoce variantes de nombre o ASPSP ID sin
/// distinguir mayúsculas ni acentos, e ignora sufijos como `ES`, `España`, `S.A.`,
/// `Particulares`, `Banca Digital` o `Banco`.
enum BankLogoCatalog: Sendable {

    // MARK: - Bancos

    enum Bank: String, CaseIterable, Sendable, Hashable, Identifiable {
        // Bancos solicitados
        case bbva
        case caixaBank
        case imagin
        case santander
        case openbank
        case sabadell
        case ing
        case bankinter
        case abanca
        case cajamar
        case cajaRural
        case myInvestor

        // Otros habituales en España (country=ES)
        case unicaja
        case ibercaja
        case kutxabank
        case evoBanco
        case revolut
        case n26
        case tradeRepublic
        case wise
        case bunq

        var id: String { rawValue }
    }

    // MARK: - Normalización

    /// Palabras que acompañan al nombre del banco en extractos y catálogos PSD2 y no
    /// forman parte de la marca (`BBVA ES`, `Banco Santander`, `CaixaBank Particulares`…).
    private static let noiseTokens: Set<String> = [
        "es", "esp", "espana", "spain", "eu", "europe",
        "sa", "sau", "sl", "slu", "sll", "s", "a", "corp", "corporation", "corporacion", "bancaria",
        "banco", "banca", "banking", "digital", "online", "particulares", "particular",
        "de", "del", "la", "el", "los", "las", "y", "e", "grupo", "group",
        "nv", "gmbh", "ltd", "bv", "ab", "plc", "inc"
    ]

    /// Normaliza un nombre de banco o ASPSP ID: minúsculas, sin acentos, sin signos y
    /// sin sufijos societarios, geográficos o comerciales.
    static func normalizedBankName(_ raw: String) -> String {
        raw.foldedForMatching
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty && !noiseTokens.contains($0) }
            .joined(separator: " ")
    }

    // MARK: - Entradas

    private struct Entry: Sendable {
        let bank: Bank
        let keywords: [String]
        var exactKeywords: [String] = []
    }

    /// El orden importa: las entidades más específicas van primero
    /// (p. ej. `Cajamar` antes que `Caja Rural`, `CaixaBank` antes que `Caixa Rural`).
    private static let entries: [Entry] = [
        Entry(bank: .caixaBank, keywords: ["caixabank", "caixa bank"]),
        Entry(bank: .imagin, keywords: ["imaginbank", "imagin bank", "imagin"]),
        Entry(bank: .cajamar, keywords: ["cajamar"]),
        Entry(bank: .cajaRural, keywords: ["caja rural", "caixa rural", "cajas rurales", "cajarural"]),
        Entry(bank: .myInvestor, keywords: ["myinvestor", "my investor"]),
        Entry(bank: .openbank, keywords: ["openbank", "open bank"]),
        Entry(bank: .bbva, keywords: ["bbva"]),
        Entry(bank: .santander, keywords: ["santander"]),
        Entry(bank: .sabadell, keywords: ["sabadell"]),
        Entry(bank: .bankinter, keywords: ["bankinter"]),
        Entry(bank: .abanca, keywords: ["abanca"]),
        Entry(bank: .ing, keywords: ["ing"]),
        Entry(bank: .unicaja, keywords: ["unicaja"]),
        Entry(bank: .ibercaja, keywords: ["ibercaja"]),
        Entry(bank: .kutxabank, keywords: ["kutxabank", "kutxa bank"], exactKeywords: ["kutxa"]),
        Entry(bank: .evoBanco, keywords: ["evo banco", "evobanco"], exactKeywords: ["evo"]),
        Entry(bank: .revolut, keywords: ["revolut"]),
        Entry(bank: .n26, keywords: ["n26"]),
        Entry(bank: .tradeRepublic, keywords: ["trade republic"]),
        Entry(bank: .wise, keywords: ["wise", "transferwise"]),
        Entry(bank: .bunq, keywords: ["bunq"])
    ]

    // MARK: - Reconocimiento

    /// Devuelve el banco reconocido para un nombre de entidad o ASPSP ID, o `nil` si no
    /// pertenece al catálogo (p. ej. un banco regional del listado `country=ES`).
    static func bank(for bankName: String) -> Bank? {
        let normalized = normalizedBankName(bankName)
        guard !normalized.isEmpty else { return nil }
        let padded = " \(normalized) "

        for entry in entries {
            if entry.exactKeywords.contains(normalized) {
                return entry.bank
            }
            for keyword in entry.keywords where padded.contains(" \(keyword) ") {
                return entry.bank
            }
        }
        return nil
    }

    /// Monograma de hasta dos iniciales para el fallback de entidades desconocidas.
    /// Devuelve `nil` si el nombre no contiene letras ni números.
    static func monogram(for bankName: String) -> String? {
        let connectors: Set<String> = ["de", "del", "la", "el", "los", "las", "y", "e", "en", "sa", "sl", "s", "a"]
        let words = bankName.foldedForMatching
            .split(separator: " ")
            .map(String.init)
            .filter { !connectors.contains($0) }

        guard let firstWord = words.first, let first = firstWord.first else {
            guard let fallback = bankName.first(where: { $0.isLetter || $0.isNumber }) else { return nil }
            return String(fallback).uppercased()
        }

        var monogram = String(first).uppercased()
        if words.count > 1, let second = words[1].first {
            monogram.append(String(second).uppercased())
        }
        return monogram
    }
}

// MARK: - Metadatos de banco

extension BankLogoCatalog.Bank {
    /// Nombre comercial legible para cabeceras y etiquetas.
    var displayName: String {
        switch self {
        case .bbva: return "BBVA"
        case .caixaBank: return "CaixaBank"
        case .imagin: return "imagin"
        case .santander: return "Santander"
        case .openbank: return "Openbank"
        case .sabadell: return "Sabadell"
        case .ing: return "ING"
        case .bankinter: return "Bankinter"
        case .abanca: return "Abanca"
        case .cajamar: return "Cajamar"
        case .cajaRural: return "Caja Rural"
        case .myInvestor: return "MyInvestor"
        case .unicaja: return "Unicaja"
        case .ibercaja: return "Ibercaja"
        case .kutxabank: return "Kutxabank"
        case .evoBanco: return "EVO Banco"
        case .revolut: return "Revolut"
        case .n26: return "N26"
        case .tradeRepublic: return "Trade Republic"
        case .wise: return "Wise"
        case .bunq: return "Bunq"
        }
    }

    /// Color corporativo principal (hex RGB) para tintes y acentos.
    var primaryHex: UInt32 {
        switch self {
        case .bbva: return 0x072146
        case .caixaBank: return 0x0A3A6B
        case .imagin: return 0x00C4B3
        case .santander: return 0xEC0000
        case .openbank: return 0xE6007E
        case .sabadell: return 0x0066B3
        case .ing: return 0xFF6200
        case .bankinter: return 0xF58220
        case .abanca: return 0x0063AF
        case .cajamar: return 0x009540
        case .cajaRural: return 0x1E9B4B
        case .myInvestor: return 0x1C2B6B
        case .unicaja: return 0x00954C
        case .ibercaja: return 0xE30613
        case .kutxabank: return 0x0069B4
        case .evoBanco: return 0x15224A
        case .revolut: return 0x0A0A0A
        case .n26: return 0x1F2D3A
        case .tradeRepublic: return 0x0A0A0A
        case .wise: return 0x9FE870
        case .bunq: return 0x3B22B8
        }
    }
}
