import Foundation
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Disponibilidad de Apple Intelligence en el dispositivo actual.
enum AppleIntelligenceStatus: Equatable, Sendable {
    case available
    case requiresNewerOS
    case deviceNotEligible
    case notEnabled
    case modelNotReady
    case unsupported

    var isAvailable: Bool { self == .available }

    var label: String {
        switch self {
        case .available:
            return "Disponible en este dispositivo"
        case .requiresNewerOS:
            return "Requiere iOS 26 o posterior"
        case .deviceNotEligible:
            return "No disponible en este dispositivo"
        case .notEnabled:
            return "Apple Intelligence está desactivada en Ajustes"
        case .modelNotReady:
            return "El modelo local se está preparando"
        case .unsupported:
            return "No disponible en este dispositivo"
        }
    }

    var systemImage: String {
        switch self {
        case .available: return "checkmark.seal.fill"
        case .requiresNewerOS, .deviceNotEligible, .unsupported: return "info.circle.fill"
        case .notEnabled, .modelNotReady: return "exclamationmark.circle.fill"
        }
    }
}

/// Origen de la categoría final asignada por `SmartCategorizer`.
enum SmartCategorizationSource: String, Sendable, Equatable {
    case deterministic
    case appleIntelligence
    case localFallback
    case unresolved
}

struct SmartCategorizationResult: Sendable, Equatable {
    let category: TransactionCategory
    let source: SmartCategorizationSource
}

/// Categorización inteligente en dos capas:
/// 1. Siempre evalúa `CategorizationEngine` (reglas del usuario + palabras clave deterministas).
/// 2. Solo si el resultado es `.other` y la IA local está activada, intenta Apple Intelligence
///    (`FoundationModels`) en el dispositivo y, si no está disponible, un clasificador heurístico local.
@MainActor
enum SmartCategorizer {
    static let defaultAIEnabled = true

    // MARK: - Disponibilidad

    /// Se consulta una sola vez por sesión: comprobar `availability` en Simulator es costoso
    /// y evita repetirlo en cada movimiento al recategorizar en lote.
    private static let cachedAppleIntelligenceStatus: AppleIntelligenceStatus = computeAppleIntelligenceStatus()

    static var appleIntelligenceStatus: AppleIntelligenceStatus {
        cachedAppleIntelligenceStatus
    }

    private static func computeAppleIntelligenceStatus() -> AppleIntelligenceStatus {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return .deviceNotEligible
                case .appleIntelligenceNotEnabled:
                    return .notEnabled
                case .modelNotReady:
                    return .modelNotReady
                @unknown default:
                    return .unsupported
                }
            }
        }
        return .requiresNewerOS
        #else
        return .unsupported
        #endif
    }

    static var isAppleIntelligenceAvailable: Bool {
        appleIntelligenceStatus.isAvailable
    }

    // MARK: - Clasificación

    /// Flujo principal. Devuelve la categoría y su origen sin bloquear ni fallar nunca.
    static func categorize(
        merchant: String?,
        concept: String,
        amount: Decimal,
        rules: [CategoryRule],
        enableAI: Bool
    ) async -> SmartCategorizationResult {
        let base = CategorizationEngine.categorize(
            merchant: merchant,
            concept: concept,
            amount: amount,
            rules: rules
        )
        guard base == .other else {
            return SmartCategorizationResult(category: base, source: .deterministic)
        }

        guard enableAI else {
            return SmartCategorizationResult(category: .other, source: .unresolved)
        }

        if let aiCategory = await appleIntelligenceCategory(merchant: merchant, concept: concept, amount: amount) {
            return SmartCategorizationResult(category: aiCategory, source: .appleIntelligence)
        }

        let fallback = heuristicCategory(merchant: merchant, concept: concept, amount: amount)
        if fallback != .other {
            return SmartCategorizationResult(category: fallback, source: .localFallback)
        }

        return SmartCategorizationResult(category: .other, source: .unresolved)
    }

    /// Variante cómoda para movimientos SwiftData.
    static func categorize(
        transaction: Transaction,
        rules: [CategoryRule],
        enableAI: Bool
    ) async -> SmartCategorizationResult {
        await categorize(
            merchant: transaction.displayTitle,
            concept: transaction.remittance,
            amount: transaction.amount,
            rules: rules,
            enableAI: enableAI
        )
    }

    // MARK: - Apple Intelligence (FoundationModels)

    private static func appleIntelligenceCategory(
        merchant: String?,
        concept: String,
        amount: Decimal
    ) async -> TransactionCategory? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard model.availability == .available else { return nil }

            let options = TransactionCategory.allCases
                .filter { $0 != .other }
                .map { "\($0.rawValue) (\($0.displayName))" }
                .joined(separator: ", ")
            let merchantText = merchant?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let conceptText = concept.trimmingCharacters(in: .whitespacesAndNewlines)
            let amountText = String(
                format: "%.2f",
                locale: Locale(identifier: "en_US_POSIX"),
                amount.absoluteValue.doubleValue
            )
            let prompt = """
            Clasifica este movimiento bancario español en una sola categoría.
            Categorías válidas: \(options).
            Comercio: \(merchantText.isEmpty ? "(desconocido)" : merchantText)
            Concepto: \(conceptText.isEmpty ? "(vacío)" : conceptText)
            Importe: \(amountText) EUR
            Responde únicamente con el identificador en inglés de la categoría (por ejemplo: groceries). Si no lo sabes, responde other.
            """

            do {
                let session = LanguageModelSession(
                    model: model,
                    instructions: "Eres un clasificador de gastos personales. Responde solo con una categoría."
                )
                let response = try await session.respond(
                    to: prompt,
                    options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 16)
                )
                return parseCategory(response.content)
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }

    private static func parseCategory(_ raw: String) -> TransactionCategory? {
        let normalized = CategorizationEngine.normalize(raw)
        guard !normalized.isEmpty else { return nil }
        let padded = " \(normalized) "

        var best: (length: Int, category: TransactionCategory)?
        for category in TransactionCategory.allCases where category != .other {
            let candidates = [
                category.rawValue.lowercased(),
                CategorizationEngine.normalize(category.displayName)
            ]
            for candidate in candidates where !candidate.isEmpty {
                let matches = normalized == candidate || padded.contains(" \(candidate) ")
                guard matches else { continue }
                if best == nil || candidate.count > best!.length {
                    best = (candidate.count, category)
                }
            }
        }
        return best?.category
    }

    // MARK: - Clasificador heurístico local (fallback)

    /// Clasificador local seguro basado en tokens normalizados (sin red ni modelos).
    /// Devuelve `.other` si ningún token reconocible coincide.
    static func heuristicCategory(merchant: String?, concept: String, amount: Decimal) -> TransactionCategory {
        let normalized = CategorizationEngine.normalize([merchant ?? "", concept].joined(separator: " "))
        guard normalized.count >= 2 else { return .other }
        let padded = " \(normalized) "
        for entry in sortedHeuristicKeywords where padded.contains(" \(entry.keyword) ") {
            return entry.category
        }
        return .other
    }

    private static let heuristicKeywordSeeds: [(keyword: String, category: TransactionCategory)] = [
        // Supermercado y alimentación
        ("supermercado", .groceries), ("mercadona", .groceries), ("carrefour", .groceries),
        ("lidl", .groceries), ("alcampo", .groceries), ("eroski", .groceries), ("consum", .groceries),
        ("ahorramas", .groceries), ("aldi", .groceries), ("hipercor", .groceries), ("sirena", .groceries),
        ("fruteria", .groceries), ("carniceria", .groceries), ("pescaderia", .groceries),
        ("panaderia", .groceries), ("pasteleria", .groceries), ("alimentacion", .groceries),
        ("supermercados", .groceries), ("mercado municipal", .groceries),
        // Restaurantes y comida a domicilio
        ("restaurante", .dining), ("restaurantes", .dining), ("cafeteria", .dining), ("cafeterias", .dining),
        ("pizzeria", .dining), ("hamburgueseria", .dining), ("cerveceria", .dining), ("heladeria", .dining),
        ("taberna", .dining), ("tapas", .dining), ("glovo", .dining), ("just eat", .dining),
        ("uber eats", .dining), ("deliveroo", .dining), ("mcdonalds", .dining), ("burger king", .dining),
        ("kfc", .dining), ("telepizza", .dining), ("starbucks", .dining), ("cafeteria central", .dining),
        ("bar", .dining), ("cafe", .dining), ("pizza", .dining),
        // Transporte
        ("gasolinera", .transport), ("gasolina", .transport), ("gasoil", .transport), ("diesel", .transport),
        ("repsol", .transport), ("cepsa", .transport), ("shell", .transport), ("ballenoil", .transport),
        ("plenergy", .transport), ("parking", .transport), ("aparcamiento", .transport), ("garaje", .transport),
        ("taxi", .transport), ("cabify", .transport), ("uber", .transport), ("renfe", .transport),
        ("metro", .transport), ("autobus", .transport), ("cercanias", .transport), ("alsa", .transport),
        ("peaje", .transport), ("autopista", .transport), ("via t", .transport), ("zona azul", .transport),
        ("itv", .transport), ("taller mecanico", .transport), ("neumaticos", .transport), ("recarga coche", .transport),
        // Vivienda
        ("alquiler", .housing), ("comunidad de propietarios", .housing), ("comunidad", .housing),
        ("propietarios", .housing), ("hipoteca", .housing), ("administrador de fincas", .housing),
        ("fontanero", .housing), ("electricista", .housing), ("cerrajero", .housing), ("mudanza", .housing),
        ("porteria", .housing), ("derrama", .housing),
        // Suministros y telefonía
        ("iberdrola", .utilities), ("endesa", .utilities), ("naturgy", .utilities), ("holaluz", .utilities),
        ("totalenergies", .utilities), ("repsol luz", .utilities), ("electricidad", .utilities),
        ("suministros", .utilities), ("canal de isabel", .utilities), ("canal isabel", .utilities),
        ("aguas", .utilities), ("agua", .utilities), ("gas natural", .utilities), ("basura", .utilities),
        ("residuos", .utilities), ("movistar", .utilities), ("vodafone", .utilities), ("orange", .utilities),
        ("digi", .utilities), ("yoigo", .utilities), ("masmovil", .utilities), ("jazztel", .utilities),
        ("pepephone", .utilities), ("fibra", .utilities), ("internet", .utilities), ("telefonia", .utilities),
        ("telefono", .utilities), ("movil", .utilities),
        // Suscripciones y ocio digital
        ("netflix", .subscriptions), ("spotify", .subscriptions), ("disney", .subscriptions),
        ("disney plus", .subscriptions), ("hbo", .subscriptions), ("prime video", .subscriptions),
        ("amazon prime", .subscriptions), ("apple tv", .subscriptions), ("apple music", .subscriptions),
        ("icloud", .subscriptions), ("apple", .subscriptions), ("google one", .subscriptions),
        ("gemini", .ai),
        ("openai", .ai), ("chatgpt", .ai), ("claude", .ai), ("anthropic", .ai),
        ("perplexity", .ai), ("midjourney", .ai), ("cursor", .ai),
        ("dropbox", .subscriptions), ("filmin", .subscriptions), ("dazn", .subscriptions),
        ("basic fit", .subscriptions), ("gimnasio", .subscriptions), ("gym", .subscriptions),
        ("membresia", .subscriptions), ("suscripcion", .subscriptions), ("cuota mensual", .subscriptions),
        // Salud
        ("farmacia", .health), ("farmacias", .health), ("medico", .health), ("clinica", .health),
        ("hospital", .health), ("dentista", .health), ("dental", .health), ("optica", .health),
        ("fisioterapia", .health), ("fisioterapeuta", .health), ("psicologo", .health), ("podologo", .health),
        ("analisis clinicos", .health), ("sanidad", .health), ("urgencias", .health),
        // Compras
        ("el corte ingles", .shopping), ("corte ingles", .shopping), ("zara", .shopping),
        ("pull bear", .shopping), ("massimo dutti", .shopping), ("mango", .shopping), ("bershka", .shopping),
        ("decathlon", .shopping), ("ikea", .shopping), ("mediamarkt", .shopping), ("fnac", .shopping),
        ("pccomponentes", .shopping), ("sephora", .shopping), ("perfumeria", .shopping),
        ("zapateria", .shopping), ("libreria", .shopping), ("jugueteria", .shopping), ("amazon", .shopping),
        ("tienda", .shopping), ("compra online", .shopping),
        // Ocio
        ("cine", .leisure), ("cines", .leisure), ("cinesa", .leisure), ("yelmo", .leisure),
        ("teatro", .leisure), ("concierto", .leisure), ("entradas", .leisure), ("ticketmaster", .leisure),
        ("museo", .leisure), ("steam", .leisure), ("playstation", .leisure), ("xbox", .leisure),
        ("nintendo", .leisure), ("bolera", .leisure), ("parque de atracciones", .leisure), ("ocio", .leisure),
        // Educación
        ("universidad", .education), ("colegio", .education), ("escuela", .education),
        ("academia", .education), ("curso", .education), ("formacion", .education),
        ("matricula", .education), ("guarderia", .education), ("udemy", .education), ("coursera", .education),
        // Viajes
        ("hotel", .travel), ("airbnb", .travel), ("booking", .travel), ("vuelo", .travel),
        ("vuelos", .travel), ("iberia", .travel), ("vueling", .travel), ("ryanair", .travel),
        ("easyjet", .travel), ("renfe ave", .travel), ("alojamiento", .travel), ("viaje", .travel),
        ("crucero", .travel), ("turismo", .travel), ("apartamento turistico", .travel),
        // Seguros
        ("seguro", .insurance), ("seguros", .insurance), ("mapfre", .insurance), ("sanitas", .insurance),
        ("adeslas", .insurance), ("dkv", .insurance), ("axa", .insurance), ("allianz", .insurance),
        ("mutua", .insurance), ("linea directa", .insurance), ("poliza", .insurance), ("aseguradora", .insurance),
        // Ahorro e inversión
        ("ahorro", .savings), ("inversion", .savings), ("fondo indexado", .savings),
        ("plan de pensiones", .savings), ("deposito", .savings), ("trade republic", .savings),
        // Ingresos
        ("nomina", .income), ("salario", .income), ("paga extra", .income), ("devolucion", .income),
        ("reembolso", .income), ("prestacion", .income), ("subsidio", .income), ("intereses", .income),
        // Transferencias
        ("transferencia", .transfers), ("traspaso", .transfers), ("bizum", .transfers),
        // Comisiones
        ("comision", .fees), ("comisiones", .fees), ("mantenimiento cuenta", .fees),
        ("recargo", .fees), ("interes deudor", .fees),
        // Impuestos y multas
        ("agencia tributaria", .taxes), ("hacienda", .taxes), ("impuesto", .taxes), ("irpf", .taxes),
        ("ibi", .taxes), ("catastro", .taxes), ("tasa", .taxes), ("multa", .taxes), ("sancion", .taxes),
        ("dgt", .taxes), ("seguridad social", .taxes), ("autonomos", .taxes),
        // Efectivo
        ("cajero", .cash), ("reintegro", .cash), ("efectivo", .cash),
        // Deudas
        ("prestamo", .debt), ("amortizacion", .debt), ("financiacion", .debt), ("credito", .debt),
        ("klarna", .debt), ("aplazame", .debt), ("comprar a plazos", .debt)
    ]

    private static let sortedHeuristicKeywords: [(keyword: String, category: TransactionCategory)] =
        heuristicKeywordSeeds.sorted { lhs, rhs in
            if lhs.keyword.count != rhs.keyword.count { return lhs.keyword.count > rhs.keyword.count }
            return lhs.category.rawValue < rhs.category.rawValue
        }

    // MARK: - Recategorización en lote

    static func uncategorizedCount(in transactions: [Transaction]) -> Int {
        transactions.filter { !$0.isManualCategory && $0.category == .other }.count
    }

    /// Recategoriza los movimientos sin categoría (`.other`) que no tengan categoría manual.
    @discardableResult
    static func recategorizeUncategorized(
        transactions: [Transaction],
        rules: [CategoryRule],
        context: ModelContext,
        enableAI: Bool
    ) async throws -> Int {
        var changed = 0
        for transaction in transactions where !transaction.isManualCategory && transaction.category == .other {
            let result = await categorize(
                merchant: transaction.displayTitle,
                concept: transaction.remittance,
                amount: transaction.amount,
                rules: rules,
                enableAI: enableAI
            )
            guard result.category != .other else { continue }
            transaction.category = result.category
            changed += 1
        }
        if changed > 0 {
            try context.save()
        }
        return changed
    }
}
