import Foundation

/// Catálogo local de marcas populares de suscripciones, servicios cloud, telecos y suministros.
/// El reconocimiento es 100 % offline: normaliza el comercio (mayúsculas, acentos, sufijos
/// como `.com`, `*1234`, `SPAIN`, `S.L.`…) y devuelve la marca correspondiente o `nil`.
enum BrandLogoCatalog: Sendable {

    // MARK: - Marcas

    enum Brand: String, CaseIterable, Sendable, Hashable, Identifiable {
        // Streaming y ocio
        case netflix
        case hboMax
        case disneyPlus
        case primeVideo
        case spotify
        case appleOne
        case youtubePremium
        case dazn
        case filmin
        case playstationPlus
        case xboxGamePass
        case nintendo
        case audible

        // Cloud, hosting e IA
        case ovh
        case cloudflare
        case hetzner
        case digitalOcean
        case github
        case chatGPT
        case claude
        case gemini
        case googleOne
        case dropbox
        case notion
        case adobe
        case onePassword

        // Telecom y suministros (España)
        case movistar
        case digi
        case vodafone
        case orange
        case pepephone
        case o2
        case lowi
        case iberdrola
        case endesa
        case naturgy
        case repsol

        // Supermercados España
        case mercadona
        case carrefour
        case lidl
        case aldi
        case dia
        case alcampo
        case hipercorte
        case elcorteingles
        case eroski
        case consum
        case ahorramas
        case bonpreu
        case bmSupermercados

        // Otros
        case basicFit
        case vivaGym
        case glovo
        case uberOne

        // Marcas de restaurantes y cafeterías (España)
        case mcdonalds
        case burgerKing
        case fosterHollywood
        case kfc
        case telepizza
        case dominosPizza
        case starbucks
        case tacoBell
        case vips
        case cientoMontaditos
        case goikoGrill
        case tagliatella
        case popeyes
        case fiveGuys
        case rodilla

        // MARK: - Grupo de categoría

        /// Categoría de transacción a la que pertenece esta marca.
        var categoryGroup: TransactionCategory {
            switch self {
            case .mcdonalds, .burgerKing, .fosterHollywood, .kfc, .telepizza,
                 .dominosPizza, .starbucks, .tacoBell, .vips, .cientoMontaditos,
                 .goikoGrill, .tagliatella, .popeyes, .fiveGuys, .rodilla:
                return .dining
            case .mercadona, .carrefour, .lidl, .aldi, .dia, .alcampo,
                 .hipercorte, .elcorteingles, .eroski, .consum, .ahorramas,
                 .bonpreu, .bmSupermercados:
                return .groceries
            case .netflix, .hboMax, .disneyPlus, .primeVideo, .spotify, .appleOne,
                 .youtubePremium, .dazn, .filmin, .playstationPlus, .xboxGamePass,
                 .nintendo, .audible, .ovh, .cloudflare, .hetzner, .digitalOcean,
                 .github, .googleOne, .dropbox, .notion,
                  .adobe, .onePassword:
                 return .subscriptions
            case .chatGPT, .claude, .gemini:
                return .ai
            case .movistar, .digi, .vodafone, .orange, .pepephone, .o2, .lowi,
                 .iberdrola, .endesa, .naturgy, .repsol:
                return .utilities
            case .basicFit, .vivaGym, .glovo, .uberOne:
                return .other
            }
        }

        var id: String { rawValue }
    }

    // MARK: - Normalización

    /// Palabras que aparecen en los extractos bancarios y no forman parte del nombre de la marca.
    private static let noiseTokens: Set<String> = [
        "com", "es", "www", "spain", "espana", "eu", "europe",
        "sl", "slu", "sll", "sa", "sau", "sas", "ab", "inc", "ltd", "llc", "gmbh", "bv", "plc", "corp",
        "bill", "billing", "payment", "payments", "pago", "pagos",
        "recibo", "cuota", "suscripcion", "suscripciones", "subscription", "subscriptions", "membership",
        "international", "global"
    ]

    /// Normaliza un comercio: minúsculas, sin acentos, sin signos, sin sufijos ni referencias de tarjeta.
    static func normalizedMerchant(_ raw: String) -> String {
        raw.foldedForMatching
            .split(separator: " ")
            .map(String.init)
            .filter { token in
                token.count > 1 && !noiseTokens.contains(token) && !isReferenceToken(token)
            }
            .joined(separator: " ")
    }

    /// Detecta referencias de tarjeta o comercio: `1234`, `P1234`, `ES1234`…
    private static func isReferenceToken(_ token: String) -> Bool {
        let characters = Array(token)
        guard !characters.isEmpty else { return false }
        if characters.allSatisfy(\.isNumber) { return true }
        guard characters.count >= 3 else { return false }
        var index = 0
        while index < characters.count, characters[index].isLetter, index < 2 {
            index += 1
        }
        guard index > 0, index < characters.count else { return false }
        let suffix = characters[index...]
        return suffix.count >= 2 && suffix.allSatisfy(\.isNumber)
    }

    // MARK: - Entradas

    private struct Entry: Sendable {
        let brand: Brand
        let keywords: [String]
        var exactKeywords: [String] = []
    }

    /// El orden importa: las marcas más específicas van primero.
    private static let entries: [Entry] = [
        // Streaming y ocio
        Entry(brand: .netflix, keywords: ["netflix"]),
        Entry(brand: .hboMax, keywords: ["hbo", "hbo max", "hbo espana", "hbo europe"], exactKeywords: ["max", "max streaming"]),
        Entry(brand: .disneyPlus, keywords: ["disney", "disney plus", "disneyplus"]),
        Entry(brand: .primeVideo, keywords: ["amazon prime", "prime video", "amazon prime video", "amzn prime", "primevideo"]),
        Entry(brand: .spotify, keywords: ["spotify"]),
        Entry(brand: .appleOne, keywords: ["icloud", "apple one", "apple music", "apple tv", "apple arcade", "apple fitness", "apple"]),
        Entry(brand: .youtubePremium, keywords: ["youtube", "youtube premium", "youtube music", "youtube tv"]),
        Entry(brand: .dazn, keywords: ["dazn"]),
        Entry(brand: .filmin, keywords: ["filmin"]),
        Entry(brand: .playstationPlus, keywords: ["playstation", "playstation plus", "ps plus", "psn", "ps now"]),
        Entry(brand: .xboxGamePass, keywords: ["xbox", "xbox game pass", "game pass"]),
        Entry(brand: .nintendo, keywords: ["nintendo", "nintendo switch", "nintendo eshop"]),
        Entry(brand: .audible, keywords: ["audible"]),

        // Cloud, hosting e IA
        Entry(brand: .ovh, keywords: ["ovh", "ovhcloud", "ovh cloud", "ovh telecom"]),
        Entry(brand: .cloudflare, keywords: ["cloudflare"]),
        Entry(brand: .hetzner, keywords: ["hetzner"]),
        Entry(brand: .digitalOcean, keywords: ["digitalocean", "digital ocean"]),
        Entry(brand: .github, keywords: ["github"]),
        Entry(brand: .chatGPT, keywords: ["chatgpt", "chat gpt", "openai", "open ai"]),
        Entry(brand: .claude, keywords: ["claude", "anthropic", "claude ai"]),
        Entry(brand: .gemini, keywords: ["gemini", "google gemini", "google ai", "ai premium"]),
        Entry(brand: .googleOne, keywords: ["google one", "google storage", "google one storage"]),
        Entry(brand: .dropbox, keywords: ["dropbox"]),
        Entry(brand: .notion, keywords: ["notion", "notion labs"]),
        Entry(brand: .adobe, keywords: ["adobe", "creative cloud"]),
        Entry(brand: .onePassword, keywords: ["1password", "1 password", "bitwarden"]),

        // Telecom y suministros (España)
        Entry(brand: .movistar, keywords: ["movistar", "movistar plus", "movistar fibra"]),
        Entry(brand: .digi, keywords: ["digi", "digimobil", "digi mobil"]),
        Entry(brand: .vodafone, keywords: ["vodafone", "vodafone espana"]),
        Entry(brand: .orange, keywords: ["orange", "orange fibra"]),
        Entry(brand: .pepephone, keywords: ["pepephone"]),
        Entry(brand: .o2, keywords: ["o2"]),
        Entry(brand: .lowi, keywords: ["lowi"]),
        Entry(brand: .iberdrola, keywords: ["iberdrola"]),
        Entry(brand: .endesa, keywords: ["endesa"]),
        Entry(brand: .naturgy, keywords: ["naturgy", "gas natural"]),
        Entry(brand: .repsol, keywords: ["repsol", "repsol butano", "repsol luz", "repsol electricidad"]),

        // Supermercados España
        Entry(brand: .mercadona, keywords: ["mercadona", "mercadona madrid"]),
        Entry(brand: .carrefour, keywords: ["carrefour", "carrefour express", "carrefour espana"]),
        Entry(brand: .lidl, keywords: ["lidl", "lidl supermercados"]),
        Entry(brand: .aldi, keywords: ["aldi", "aldi spain"]),
        // "dia" requiere exactKeywords para evitar choques con fechas; normalizedMerchant lo limpia pero usamos exact match seguro
        Entry(brand: .dia, keywords: ["dia", "supermercados dia", "la plaza de dia"], exactKeywords: ["dia"]),
        Entry(brand: .alcampo, keywords: ["alcampo", "auchan"]),
        Entry(brand: .hipercorte, keywords: ["hipercorte", "hipercor", "supercor"]),
        Entry(brand: .elcorteingles, keywords: ["el corte ingles", "elcorteingles"]),
        Entry(brand: .eroski, keywords: ["eroski", "caprabo"]),
        Entry(brand: .consum, keywords: ["consum", "charter"]),
        Entry(brand: .ahorramas, keywords: ["ahorramas"]),
        Entry(brand: .bonpreu, keywords: ["bonpreu", "bon preu", "esclat"]),
        Entry(brand: .bmSupermercados, keywords: ["bm", "bm supermercados", "supermercados bm"]),

        // Otros
        Entry(brand: .basicFit, keywords: ["basic fit", "basicfit"]),
        Entry(brand: .vivaGym, keywords: ["vivagym", "viva gym"]),
        Entry(brand: .glovo, keywords: ["glovo", "glovoapp"]),
        Entry(brand: .uberOne, keywords: ["uber one", "uberone"]),

        // Marcas de restaurantes y cafeterías (España)
        Entry(brand: .mcdonalds, keywords: ["mcdonald", "mcdonalds", "mcdonald s", "mc donalds", "mc donald s", "arcos dorados"]),
        Entry(brand: .burgerKing, keywords: ["burger king", "burgerking"]),
        Entry(brand: .fosterHollywood, keywords: ["foster", "fosters", "foster s", "foster hollywood", "fosters hollywood", "foster s hollywood"]),
        Entry(brand: .kfc, keywords: ["kfc", "kentucky fried"]),
        Entry(brand: .telepizza, keywords: ["telepizza"]),
        Entry(brand: .dominosPizza, keywords: ["dominos", "domino pizza", "domino s", "domino's", "dominoes"]),
        Entry(brand: .starbucks, keywords: ["starbucks"]),
        Entry(brand: .tacoBell, keywords: ["taco bell", "tacobell"]),
        Entry(brand: .vips, keywords: ["vips", "vips smart"]),
        Entry(brand: .cientoMontaditos, keywords: ["100 montaditos", "cien montaditos", "montaditos"]),
        Entry(brand: .goikoGrill, keywords: ["goiko", "goiko grill"]),
        Entry(brand: .tagliatella, keywords: ["tagliatella", "la tagliatella"]),
        Entry(brand: .popeyes, keywords: ["popeyes"]),
        Entry(brand: .fiveGuys, keywords: ["five guys", "fiveguys"]),
        Entry(brand: .rodilla, keywords: ["rodilla"])
    ]

    // MARK: - Reconocimiento

    /// Devuelve la marca reconocida para un nombre de comercio o concepto bancario.
    static func brand(for merchant: String) -> Brand? {
        let normalized = normalizedMerchant(merchant)
        guard !normalized.isEmpty else { return nil }
        let padded = " \(normalized) "

        for entry in entries {
            if entry.exactKeywords.contains(normalized) {
                return entry.brand
            }
            for keyword in entry.keywords where padded.contains(" \(keyword) ") {
                return entry.brand
            }
        }
        return nil
    }

    /// Reconoce la marca de un movimiento: primero por comercio y, si no, por concepto.
    static func brand(for transaction: Transaction) -> Brand? {
        if let brand = brand(for: transaction.displayTitle) {
            return brand
        }
        return brand(for: transaction.remittance)
    }

    /// Devuelve solo las marcas de la categoría indicada, o todas las marcas si la categoría no tiene asignación específica.
    static func brands(for category: TransactionCategory) -> [Brand] {
        guard category != .other else { return Brand.allCases }
        let filtered = Brand.allCases.filter { $0.categoryGroup == category }
        return filtered.isEmpty ? Brand.allCases : filtered
    }
}

// MARK: - Metadatos de marca

extension BrandLogoCatalog.Brand {
    /// Nombre comercial legible para cabeceras y etiquetas.
    var displayName: String {
        switch self {
        case .netflix: return "Netflix"
        case .hboMax: return "HBO Max"
        case .disneyPlus: return "Disney+"
        case .primeVideo: return "Prime Video"
        case .spotify: return "Spotify"
        case .appleOne: return "Apple One / iCloud+"
        case .youtubePremium: return "YouTube Premium"
        case .dazn: return "DAZN"
        case .filmin: return "Filmin"
        case .playstationPlus: return "PlayStation Plus"
        case .xboxGamePass: return "Xbox Game Pass"
        case .nintendo: return "Nintendo"
        case .audible: return "Audible"
        case .ovh: return "OVHcloud"
        case .cloudflare: return "Cloudflare"
        case .hetzner: return "Hetzner"
        case .digitalOcean: return "DigitalOcean"
        case .github: return "GitHub"
        case .chatGPT: return "ChatGPT"
        case .claude: return "Claude"
        case .gemini: return "Gemini"
        case .googleOne: return "Google One"
        case .dropbox: return "Dropbox"
        case .notion: return "Notion"
        case .adobe: return "Adobe"
        case .onePassword: return "1Password"
        case .movistar: return "Movistar"
        case .digi: return "Digi"
        case .vodafone: return "Vodafone"
        case .orange: return "Orange"
        case .pepephone: return "Pepephone"
        case .o2: return "O2"
        case .lowi: return "Lowi"
        case .iberdrola: return "Iberdrola"
        case .endesa: return "Endesa"
        case .naturgy: return "Naturgy"
        case .repsol: return "Repsol"
        case .basicFit: return "Basic-Fit"
        case .vivaGym: return "VivaGym"
        case .glovo: return "Glovo"
        case .uberOne: return "Uber One"
        case .mercadona: return "Mercadona"
        case .carrefour: return "Carrefour"
        case .lidl: return "Lidl"
        case .aldi: return "Aldi"
        case .dia: return "Dia"
        case .alcampo: return "Alcampo"
        case .hipercorte: return "Hipercorte"
        case .elcorteingles: return "El Corte Inglés"
        case .eroski: return "Eroski"
        case .consum: return "Consum"
        case .ahorramas: return "Ahorramas"
        case .bonpreu: return "Bonpreu"
        case .bmSupermercados: return "BM Supermercados"
        case .mcdonalds: return "McDonald's"
        case .burgerKing: return "Burger King"
        case .fosterHollywood: return "Foster's Hollywood"
        case .kfc: return "KFC"
        case .telepizza: return "Telepizza"
        case .dominosPizza: return "Domino's Pizza"
        case .starbucks: return "Starbucks"
        case .tacoBell: return "Taco Bell"
        case .vips: return "VIPS"
        case .cientoMontaditos: return "100 Montaditos"
        case .goikoGrill: return "Goiko Grill"
        case .tagliatella: return "Tagliatella"
        case .popeyes: return "Popeyes"
        case .fiveGuys: return "Five Guys"
        case .rodilla: return "Rodilla"
        }
    }

    /// Color principal oficial de la marca (hex RGB) para tintes de cabecera y acentos.
    var primaryHex: UInt32 {
        switch self {
        case .netflix: return 0xE50914
        case .hboMax: return 0x4B1E9C
        case .disneyPlus: return 0x11246B
        case .primeVideo: return 0x00A8E1
        case .spotify: return 0x1DB954
        case .appleOne: return 0x0B66F5
        case .youtubePremium: return 0xFF0000
        case .dazn: return 0x1A1A1A
        case .filmin: return 0x1B6CA8
        case .playstationPlus: return 0x0070D1
        case .xboxGamePass: return 0x107C10
        case .nintendo: return 0xE60012
        case .audible: return 0xF8991C
        case .ovh: return 0x0050D1
        case .cloudflare: return 0xF38020
        case .hetzner: return 0xD50C2D
        case .digitalOcean: return 0x0080FF
        case .github: return 0x24292F
        case .chatGPT: return 0x10A37F
        case .claude: return 0xD97757
        case .gemini: return 0x1A73E8
        case .googleOne: return 0x1A73E8
        case .dropbox: return 0x0061FF
        case .notion: return 0x111111
        case .adobe: return 0xFA0F00
        case .onePassword: return 0x0364D3
        case .movistar: return 0x019DF4
        case .digi: return 0xE30613
        case .vodafone: return 0xE60000
        case .orange: return 0xFF7900
        case .pepephone: return 0xFFD200
        case .o2: return 0x0019A5
        case .lowi: return 0x9CCF00
        case .iberdrola: return 0x00A650
        case .endesa: return 0x0067B1
        case .naturgy: return 0x0046AD
        case .repsol: return 0xFF6A13
        case .basicFit: return 0xFF5A00
        case .vivaGym: return 0x00A859
        case .glovo: return 0xFFC700
        case .uberOne: return 0x0B0B0B
        case .mercadona: return 0x007A33
        case .carrefour: return 0x004E9A
        case .lidl: return 0x0050AA
        case .aldi: return 0x001E62
        case .dia: return 0xD71920
        case .alcampo: return 0xE2001A
        case .hipercorte: return 0x006838
        case .elcorteingles: return 0x006838
        case .eroski: return 0xE30613
        case .consum: return 0xF26522
        case .ahorramas: return 0x007A33
        case .bonpreu: return 0xEC6608
        case .bmSupermercados: return 0x00843D
        case .mcdonalds: return 0xDA291C
        case .burgerKing: return 0xF5EBDC
        case .fosterHollywood: return 0x0F2C59
        case .kfc: return 0xE4002B
        case .telepizza: return 0xE30613
        case .dominosPizza: return 0x006491
        case .starbucks: return 0x00704A
        case .tacoBell: return 0x702082
        case .vips: return 0xD71920
        case .cientoMontaditos: return 0x8B1E24
        case .goikoGrill: return 0x111827
        case .tagliatella: return 0x7C1D24
        case .popeyes: return 0xFF6B00
        case .fiveGuys: return 0xD52B1E
        case .rodilla: return 0x006847
        }
    }
}