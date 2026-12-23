import Foundation
import Testing
@testable import Hucha

@Suite("BrandLogoCatalog")
@MainActor
struct BrandLogoCatalogTests {

    @Test("Reconoce variantes reales de streaming y ocio")
    func recognizesStreaming() {
        let cases: [(String, BrandLogoCatalog.Brand)] = [
            ("NETFLIX.COM", .netflix),
            ("Netflix *1234", .netflix),
            ("Netflix, S.L.", .netflix),
            ("HBO MAX", .hboMax),
            ("HBO Spain", .hboMax),
            ("Max", .hboMax),
            ("Disney+", .disneyPlus),
            ("DISNEY PLUS ESPAÑA", .disneyPlus),
            ("AMAZON PRIME", .primeVideo),
            ("Prime Video", .primeVideo),
            ("SPOTIFY P1234", .spotify),
            ("SPOTIFY AB", .spotify),
            ("APPLE.COM/BILL ICLOUD+", .appleOne),
            ("Apple Music", .appleOne),
            ("Apple One", .appleOne),
            ("YouTube Premium", .youtubePremium),
            ("DAZN", .dazn),
            ("Filmin", .filmin),
            ("PlayStation Plus", .playstationPlus),
            ("Xbox Game Pass", .xboxGamePass),
            ("Nintendo eShop", .nintendo),
            ("AUDIBLE SPAIN", .audible)
        ]
        for (input, expected) in cases {
            #expect(BrandLogoCatalog.brand(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Reconoce variantes reales de cloud, hosting e IA")
    func recognizesCloudAndAI() {
        let cases: [(String, BrandLogoCatalog.Brand)] = [
            ("OVHCLOUD", .ovh),
            ("OVH SPAIN", .ovh),
            ("OVH SAS", .ovh),
            ("Cloudflare, Inc.", .cloudflare),
            ("Hetzner Online GmbH", .hetzner),
            ("DigitalOcean", .digitalOcean),
            ("GitHub, Inc.", .github),
            ("OPENAI *CHATGPT", .chatGPT),
            ("ChatGPT Plus", .chatGPT),
            ("Anthropic Claude", .claude),
            ("Google One", .googleOne),
            ("Dropbox", .dropbox),
            ("Notion Labs", .notion),
            ("Adobe Creative Cloud", .adobe),
            ("1PASSWORD", .onePassword),
            ("Bitwarden Inc", .onePassword)
        ]
        for (input, expected) in cases {
            #expect(BrandLogoCatalog.brand(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Reconoce variantes de Gemini")
    func recognizesGemini() {
        let cases: [(String, BrandLogoCatalog.Brand)] = [
            ("GEMINI", .gemini),
            ("GOOGLE GEMINI", .gemini),
            ("Google Gemini", .gemini),
        ]
        for (input, expected) in cases {
            #expect(BrandLogoCatalog.brand(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Reconoce variantes reales de telecomunicaciones y suministros en España")
    func recognizesTelecomAndUtilities() {
        let cases: [(String, BrandLogoCatalog.Brand)] = [
            ("Movistar", .movistar),
            ("MOVISTAR SPAIN", .movistar),
            ("DIGI SPAIN", .digi),
            ("Digi, S.L.", .digi),
            ("Vodafone España", .vodafone),
            ("ORANGE *1234", .orange),
            ("Pepephone", .pepephone),
            ("O2 SPAIN", .o2),
            ("Lowi", .lowi),
            ("IBERDROLA S.L.", .iberdrola),
            ("Endesa S.A.", .endesa),
            ("Naturgy", .naturgy),
            ("REPSOL BUTANO", .repsol)
        ]
        for (input, expected) in cases {
            #expect(BrandLogoCatalog.brand(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Reconoce gimnasios, delivery y Uber One")
    func recognizesOthers() {
        let cases: [(String, BrandLogoCatalog.Brand)] = [
            ("Basic Fit", .basicFit),
            ("BASIC-FIT SPAIN", .basicFit),
            ("VivaGym", .vivaGym),
            ("Glovo", .glovo),
            ("UBER ONE", .uberOne)
        ]
        for (input, expected) in cases {
            #expect(BrandLogoCatalog.brand(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Normaliza sufijos, tarjetas, acentos y mayúsculas")
    func normalization() {
        #expect(BrandLogoCatalog.normalizedMerchant("NETFLIX.COM") == "netflix")
        #expect(BrandLogoCatalog.normalizedMerchant("SPOTIFY P1234") == "spotify")
        #expect(BrandLogoCatalog.normalizedMerchant("DIGI SPAIN") == "digi")
        #expect(BrandLogoCatalog.normalizedMerchant("Iberdrola, S.L.") == "iberdrola")
        #expect(BrandLogoCatalog.normalizedMerchant("  Disney+  ") == "disney")
        #expect(BrandLogoCatalog.normalizedMerchant("") == "")
    }

    @Test("brands(for: .dining) solo contiene restaurantes")
    func brandsForDining() {
        let diningBrands = BrandLogoCatalog.brands(for: .dining)
        for brand in diningBrands {
            #expect(brand.categoryGroup == .dining, "\(brand) should have category .dining")
        }
        // Debería contener las marcas de restaurantes
        #expect(diningBrands.contains(.mcdonalds))
        #expect(diningBrands.contains(.starbucks))
    }

    @Test("brands(for: .groceries) solo contiene supermercados")
    func brandsForGroceries() {
        let groceryBrands = BrandLogoCatalog.brands(for: .groceries)
        for brand in groceryBrands {
            #expect(brand.categoryGroup == .groceries, "\(brand) should have category .groceries")
        }
        // Debería contener las marcas de supermercados
        #expect(groceryBrands.contains(.mercadona))
        #expect(groceryBrands.contains(.carrefour))
    }

    @Test("brands(for: .subscriptions) solo contiene streaming/cloud/IA/fitness")
    func brandsForSubscriptions() {
        let subBrands = BrandLogoCatalog.brands(for: .subscriptions)
        for brand in subBrands {
            #expect(brand.categoryGroup == .subscriptions, "\(brand) should have category .subscriptions")
        }
        #expect(subBrands.contains(.netflix))
        #expect(subBrands.contains(.spotify))
    }

    @Test("brands(for: .ai) incluye ChatGPT, Claude y Gemini")
    func brandsForAI() {
        let aiBrands = BrandLogoCatalog.brands(for: .ai)
        for brand in aiBrands {
            #expect(brand.categoryGroup == .ai, "\(brand) should have category .ai")
        }
        #expect(aiBrands.contains(.chatGPT))
        #expect(aiBrands.contains(.claude))
        #expect(aiBrands.contains(.gemini))
    }

    @Test("brands(for: .utilities) solo contiene telecos y energía")
    func brandsForUtilities() {
        let utilBrands = BrandLogoCatalog.brands(for: .utilities)
        for brand in utilBrands {
            #expect(brand.categoryGroup == .utilities, "\(brand) should have category .utilities")
        }
        #expect(utilBrands.contains(.movistar))
        #expect(utilBrands.contains(.repsol))
    }

    @Test("brands(for: .other) devuelve todas las marcas")
    func brandsForOther() {
        let otherBrands = BrandLogoCatalog.brands(for: .other)
        // Debería devolver todas las marcas cuando la categoría no tiene asignación específica
        #expect(otherBrands.count == BrandLogoCatalog.Brand.allCases.count)
    }

    @Test("Reconoce variantes reales de restaurantes y cafeterías en España")
    func recognizesRestaurants() {
        let cases: [(String, BrandLogoCatalog.Brand)] = [
            ("MCDONALDS MADRID", .mcdonalds),
            ("McDonald's", .mcdonalds),
            ("Mc Donalds", .mcdonalds),
            ("ARCOS DORADOS", .mcdonalds),
            ("Burger King España", .burgerKing),
            ("BURGER KING SPAIN", .burgerKing),
            ("Burger King", .burgerKing),
            ("Foster's Hollywood *123", .fosterHollywood),
            ("FOSTERS HOLLYWOOD", .fosterHollywood),
            ("Foster Hollywood", .fosterHollywood),
            ("KFC RESTAURANTE", .kfc),
            ("KFC", .kfc),
            ("Kentucky Fried", .kfc),
            ("TELEPIZZA", .telepizza),
            ("Telepizza", .telepizza),
            ("DOMINOS PIZZA", .dominosPizza),
            ("Domino's Pizza", .dominosPizza),
            ("STARBUCKS COFFEE", .starbucks),
            ("Starbucks", .starbucks),
            ("TACO BELL", .tacoBell),
            ("Taco Bell", .tacoBell),
            ("VIPS Smart", .vips),
            ("VIPS", .vips),
            ("100 MONTADITOS", .cientoMontaditos),
            ("100 Montaditos", .cientoMontaditos),
            ("GOIKO GRILL", .goikoGrill),
            ("Goiko Grill", .goikoGrill),
            ("TAGLIATELLA", .tagliatella),
            ("Tagliatella", .tagliatella),
            ("POPEYES", .popeyes),
            ("Popeyes", .popeyes),
            ("FIVE GUYS", .fiveGuys),
            ("Five Guys", .fiveGuys),
            ("RODILLA", .rodilla),
            ("Rodilla", .rodilla)
        ]
        for (input, expected) in cases {
            #expect(BrandLogoCatalog.brand(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("No reconoce comercios genéricos ni variantes ambiguas")
    func rejectsUnknownAndAmbiguous() {
        let unknown = [
            "Canal de Isabel II",
            "Restaurante El Puerto",
            "CaixaBank",
            "Renfe",
            "Zara",
            "Amazon",
            "Uber",
            "",
            "   "
        ]
        for input in unknown {
            #expect(BrandLogoCatalog.brand(for: input) == nil, "No debería reconocer «\(input)»")
        }
    }

    @Test("Reconoce variantes reales de supermercados en España")
    func recognizesSupermarketVariants() {
        let cases: [(String, BrandLogoCatalog.Brand)] = [
            // Mercadona
            ("MERCADONA MADRID", .mercadona),
            ("Mercadona", .mercadona),
            ("MERCADONA", .mercadona),
            // Carrefour
            ("CARREFOUR EXPRESS", .carrefour),
            ("Carrefour", .carrefour),
            ("CARREFOUR", .carrefour),
            // Lidl
            ("LIDL SUPERMERCADOS", .lidl),
            ("Lidl", .lidl),
            ("LIDL", .lidl),
            // Aldi
            ("ALDI SPAIN", .aldi),
            ("Aldi", .aldi),
            ("ALDI", .aldi),
            // Dia
            ("SUPERMERCADOS DIA", .dia),
            ("Dia", .dia),
            ("dia", .dia),
            // Alcampo
            ("ALCAMPO", .alcampo),
            ("Alcampo", .alcampo),
            // Hipercorte / El Corte Inglés
            ("HIPERCOR", .hipercorte),
            ("El Corte Inglés", .elcorteingles),
            ("el corte ingles", .elcorteingles),
            ("SUPERCOR", .hipercorte),
            // Eroski
            ("EROSKI", .eroski),
            ("Eroski", .eroski),
            // Consum
            ("CONSUM", .consum),
            ("Consum", .consum),
            // Ahorramas
            ("AHORRAMAS", .ahorramas),
            ("Ahorramas", .ahorramas),
            // Bonpreu / Esclat
            ("BONPREU", .bonpreu),
            ("Bonpreu", .bonpreu),
            ("Bon Preu", .bonpreu),
            ("ESCLAT", .bonpreu),
            // BM Supermercados
            ("BM SUPERMERCADOS", .bmSupermercados),
            ("BM", .bmSupermercados),
        ]
        for (input, expected) in cases {
            #expect(BrandLogoCatalog.brand(for: input) == expected, "Falló el reconocimiento de «\(input)»")
        }
    }

    @Test("Cada marca se reconoce por su propio nombre comercial")
    func selfRecognition() {
        #expect(BrandLogoCatalog.Brand.allCases.count == 69)
        for brand in BrandLogoCatalog.Brand.allCases {
            #expect(!brand.displayName.isEmpty)
            #expect(BrandLogoCatalog.brand(for: brand.displayName) == brand, "El nombre «\(brand.displayName)» debería resolver a \(brand)")
        }
    }

    @Test("Reconoce marcas en movimientos bancarios por comercio o por concepto")
    func transactionRecognition() {
        let icloud = Transaction(
            bookingDate: .now,
            amount: TestCalendar.decimal("-2.99"),
            remittance: "APPLE.COM/BILL ICLOUD+",
            merchantName: "Apple iCloud"
        )
        #expect(BrandLogoCatalog.brand(for: icloud) == .appleOne)

        let netflix = Transaction(
            bookingDate: .now,
            amount: TestCalendar.decimal("-12.99"),
            remittance: "NETFLIX.COM",
            merchantName: "Netflix"
        )
        #expect(BrandLogoCatalog.brand(for: netflix) == .netflix)

        let utility = Transaction(
            bookingDate: .now,
            amount: TestCalendar.decimal("-64.20"),
            remittance: "Recibo luz Iberdrola",
            merchantName: "Comercio local"
        )
        #expect(BrandLogoCatalog.brand(for: utility) == .iberdrola)

        let mercadona = Transaction(
            bookingDate: .now,
            amount: TestCalendar.decimal("-58.40"),
            remittance: "Compra semanal Mercadona",
            merchantName: "Mercadona"
        )
        #expect(BrandLogoCatalog.brand(for: mercadona) == .mercadona)

        let unknown = Transaction(
            bookingDate: .now,
            amount: TestCalendar.decimal("-4.80"),
            remittance: "Panadería San Juan",
            merchantName: "Panadería San Juan"
        )
        #expect(BrandLogoCatalog.brand(for: unknown) == nil)
    }
}
