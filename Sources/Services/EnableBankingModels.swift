import Foundation

// MARK: - Catálogo de bancos

/// Banco soportado por Enable Banking (`GET /aspsps?country=ES`).
struct ASPSP: Codable, Sendable, Equatable, Hashable, Identifiable {
    let name: String
    let country: String
    let logo: String?
    let beta: Bool?

    var id: String { "\(country)-\(name)" }

    init(name: String, country: String = "ES", logo: String? = nil, beta: Bool? = nil) {
        self.name = name
        self.country = country
        self.logo = logo
        self.beta = beta
    }

    /// Iniciales para el avatar local cuando no hay logo o falla la carga remota.
    var initials: String {
        let words = name
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
            .prefix(2)
        let letters = words.compactMap { $0.first }.map(String.init).joined()
        return letters.isEmpty ? "B" : letters.uppercased()
    }
}

struct EnableBankingASPSPRef: Codable, Sendable, Equatable {
    let name: String
    let country: String

    init(name: String, country: String = "ES") {
        self.name = name
        self.country = country
    }
}

struct EnableBankingASPSPResponse: Codable, Sendable, Equatable {
    let aspsps: [ASPSP]
}

// MARK: - Auth y sesión

struct EnableBankingAccess: Codable, Sendable, Equatable {
    let validUntil: String

    enum CodingKeys: String, CodingKey {
        case validUntil = "valid_until"
    }

    init(validUntil: String) {
        self.validUntil = validUntil
    }

    var validUntilDate: Date? {
        EnableBankingDateParser.parse(validUntil)
    }
}

struct EnableBankingAuthRequest: Codable, Sendable, Equatable {
    let access: EnableBankingAccess
    let aspsp: EnableBankingASPSPRef
    let state: String
    let redirectURL: String
    let psuType: String

    enum CodingKeys: String, CodingKey {
        case access
        case aspsp
        case state
        case redirectURL = "redirect_url"
        case psuType = "psu_type"
    }
}

struct EnableBankingAuthResponse: Codable, Sendable, Equatable {
    let url: String
    let psuIdHash: String?

    enum CodingKeys: String, CodingKey {
        case url
        case psuIdHash = "psu_id_hash"
    }
}

struct EnableBankingSessionCodeRequest: Codable, Sendable, Equatable {
    let code: String
}

struct EnableBankingAccountIdentifier: Codable, Sendable, Equatable {
    let iban: String?
    let other: EnableBankingOtherIdentifier?
}

struct EnableBankingOtherIdentifier: Codable, Sendable, Equatable {
    let identification: String?
    let schemeName: String?
    let issuer: String?

    enum CodingKeys: String, CodingKey {
        case identification
        case schemeName = "scheme_name"
        case issuer
    }
}

/// Cuenta devuelta por `POST /sessions`.
struct EnableBankingSessionAccount: Codable, Sendable, Equatable, Identifiable {
    let uid: String
    let accountId: EnableBankingAccountIdentifier?
    let name: String?
    let currency: String?
    let cashAccountType: String?
    let product: String?
    let details: String?
    let usage: String?

    enum CodingKeys: String, CodingKey {
        case uid
        case accountId = "account_id"
        case name
        case currency
        case cashAccountType = "cash_account_type"
        case product
        case details
        case usage
    }

    var id: String { uid }

    var iban: String? {
        if let iban = accountId?.iban, !iban.isEmpty { return iban }
        if let details, !details.isEmpty { return details }
        return accountId?.other?.identification
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        uid = try container.decode(String.self, forKey: .uid)
        name = try? container.decodeIfPresent(String.self, forKey: .name)
        currency = try? container.decodeIfPresent(String.self, forKey: .currency)
        cashAccountType = try? container.decodeIfPresent(String.self, forKey: .cashAccountType)
        product = try? container.decodeIfPresent(String.self, forKey: .product)
        details = try? container.decodeIfPresent(String.self, forKey: .details)
        usage = try? container.decodeIfPresent(String.self, forKey: .usage)

        if let object = try? container.decodeIfPresent(EnableBankingAccountIdentifier.self, forKey: .accountId) {
            accountId = object
        } else if let iban = try? container.decodeIfPresent(String.self, forKey: .accountId) {
            accountId = EnableBankingAccountIdentifier(iban: iban, other: nil)
        } else {
            accountId = nil
        }
    }

    init(
        uid: String,
        accountId: EnableBankingAccountIdentifier? = nil,
        name: String? = nil,
        currency: String? = nil,
        cashAccountType: String? = nil,
        product: String? = nil,
        details: String? = nil,
        usage: String? = nil
    ) {
        self.uid = uid
        self.accountId = accountId
        self.name = name
        self.currency = currency
        self.cashAccountType = cashAccountType
        self.product = product
        self.details = details
        self.usage = usage
    }
}

struct EnableBankingSessionResponse: Codable, Sendable, Equatable {
    let sessionId: String
    let accounts: [EnableBankingSessionAccount]
    let aspsp: EnableBankingASPSPRef?
    let access: EnableBankingAccess?
    let psuIdHash: String?
    let status: String?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case accounts
        case aspsp
        case access
        case psuIdHash = "psu_id_hash"
        case status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try container.decode(String.self, forKey: .sessionId)
        accounts = (try? container.decodeIfPresent([EnableBankingSessionAccount].self, forKey: .accounts)) ?? []
        aspsp = try? container.decodeIfPresent(EnableBankingASPSPRef.self, forKey: .aspsp)
        access = try? container.decodeIfPresent(EnableBankingAccess.self, forKey: .access)
        psuIdHash = try? container.decodeIfPresent(String.self, forKey: .psuIdHash)
        status = try? container.decodeIfPresent(String.self, forKey: .status)
    }

    init(
        sessionId: String,
        accounts: [EnableBankingSessionAccount],
        aspsp: EnableBankingASPSPRef? = nil,
        access: EnableBankingAccess? = nil,
        psuIdHash: String? = nil,
        status: String? = nil
    ) {
        self.sessionId = sessionId
        self.accounts = accounts
        self.aspsp = aspsp
        self.access = access
        self.psuIdHash = psuIdHash
        self.status = status
    }
}

// MARK: - Importes y saldos

/// Importe tal como lo devuelve Enable Banking (habitualmente String, a veces número).
struct EnableBankingAmount: Codable, Sendable, Equatable {
    let amount: String
    let currency: String

    enum CodingKeys: String, CodingKey {
        case amount
        case currency
    }

    init(amount: String, currency: String = "EUR") {
        self.amount = amount
        self.currency = currency
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let string = try? container.decode(String.self, forKey: .amount) {
            amount = string
        } else if let decimal = try? container.decode(Decimal.self, forKey: .amount) {
            amount = "\(decimal)"
        } else if let double = try? container.decode(Double.self, forKey: .amount) {
            amount = String(double)
        } else {
            throw DecodingError.dataCorruptedError(
                forKey: .amount,
                in: container,
                debugDescription: "Importe no válido"
            )
        }
        currency = (try? container.decodeIfPresent(String.self, forKey: .currency)) ?? "EUR"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(amount, forKey: .amount)
        try container.encode(currency, forKey: .currency)
    }

    var decimalValue: Decimal {
        EnableBankingAmount.parseDecimal(amount)
    }

    static func parseDecimal(_ raw: String) -> Decimal {
        // Elimina espacios (incluidos separadores de miles finos/NBSP).
        let compact = raw.filter { !$0.isWhitespace }
        guard !compact.isEmpty else { return .zero }
        let posix = Locale(identifier: "en_US_POSIX")
        let hasComma = compact.contains(",")
        let hasDot = compact.contains(".")

        var normalized = compact
        if hasComma && hasDot {
            // El último separador es el decimal; el otro es de miles.
            let lastComma = compact.lastIndex(of: ",")!
            let lastDot = compact.lastIndex(of: ".")!
            if lastComma > lastDot {
                // 1.234,56
                normalized = compact
                    .replacingOccurrences(of: ".", with: "")
                    .replacingOccurrences(of: ",", with: ".")
            } else {
                // 1,234.56
                normalized = compact.replacingOccurrences(of: ",", with: "")
            }
        } else if hasComma {
            if compact.filter({ $0 == "," }).count > 1 {
                // 1,234,567: separadores de miles.
                normalized = compact.replacingOccurrences(of: ",", with: "")
            } else {
                normalized = compact.replacingOccurrences(of: ",", with: ".")
            }
        } else if hasDot {
            if compact.filter({ $0 == "." }).count > 1 {
                // 1.234.567: separadores de miles.
                normalized = compact.replacingOccurrences(of: ".", with: "")
            }
        }
        return Decimal(string: normalized, locale: posix) ?? .zero
    }
}

struct EnableBankingBalance: Codable, Sendable, Equatable {
    let balanceAmount: EnableBankingAmount
    let balanceType: String?
    let referenceDate: String?

    enum CodingKeys: String, CodingKey {
        case balanceAmount = "balance_amount"
        case balanceType = "balance_type"
        case referenceDate = "reference_date"
    }

    var decimalValue: Decimal {
        balanceAmount.decimalValue
    }

    var currencyCode: String {
        balanceAmount.currency
    }

    var referenceDateValue: Date? {
        EnableBankingDateParser.parse(referenceDate)
    }
}

struct EnableBankingBalancesResponse: Codable, Sendable, Equatable {
    let balances: [EnableBankingBalance]

    /// Elige el saldo más representativo: disponible primero, luego contable.
    func preferredBalance() -> EnableBankingBalance? {
        let priority = ["ITAV", "CLAV", "ITBD", "CLBD", "OPAV", "FWAV"]
        for type in priority {
            if let match = balances.first(where: { ($0.balanceType ?? "").uppercased() == type }) {
                return match
            }
        }
        return balances.first
    }
}

// MARK: - Movimientos

struct EnableBankingParty: Codable, Sendable, Equatable {
    let name: String?
}

struct EnableBankingTransaction: Decodable, Sendable, Equatable {
    let transactionId: String?
    let entryReference: String?
    let bookingDate: String?
    let valueDate: String?
    let transactionAmount: EnableBankingAmount?
    let creditorName: String?
    let debtorName: String?
    let remittanceInformation: [String]?
    let remittanceInformationUnstructured: String?
    let creditDebitIndicator: String?
    let status: String?

    enum CodingKeys: String, CodingKey {
        case transactionId = "transaction_id"
        case entryReference = "entry_reference"
        case bookingDate = "booking_date"
        case valueDate = "value_date"
        case transactionAmount = "transaction_amount"
        case creditorName = "creditor_name"
        case debtorName = "debtor_name"
        case creditor
        case debtor
        case remittanceInformation = "remittance_information"
        case remittanceInformationUnstructured = "remittance_information_unstructured"
        case creditDebitIndicator = "credit_debit_indicator"
        case status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        transactionId = Self.flexibleString(in: container, forKey: .transactionId)
        entryReference = Self.flexibleString(in: container, forKey: .entryReference)
        bookingDate = Self.flexibleString(in: container, forKey: .bookingDate)
        valueDate = Self.flexibleString(in: container, forKey: .valueDate)
        transactionAmount = try? container.decodeIfPresent(EnableBankingAmount.self, forKey: .transactionAmount)
        remittanceInformationUnstructured = Self.flexibleString(in: container, forKey: .remittanceInformationUnstructured)
        creditDebitIndicator = Self.flexibleString(in: container, forKey: .creditDebitIndicator)
        status = Self.flexibleString(in: container, forKey: .status)

        let directCreditor = Self.flexibleString(in: container, forKey: .creditorName)
        let partyCreditor = (try? container.decodeIfPresent(EnableBankingParty.self, forKey: .creditor))?.name
        creditorName = directCreditor ?? partyCreditor

        let directDebtor = Self.flexibleString(in: container, forKey: .debtorName)
        let partyDebtor = (try? container.decodeIfPresent(EnableBankingParty.self, forKey: .debtor))?.name
        debtorName = directDebtor ?? partyDebtor

        if let array = try? container.decodeIfPresent([String].self, forKey: .remittanceInformation) {
            remittanceInformation = array
        } else if let single = Self.flexibleString(in: container, forKey: .remittanceInformation) {
            remittanceInformation = [single]
        } else {
            remittanceInformation = nil
        }
    }

    init(
        transactionId: String? = nil,
        entryReference: String? = nil,
        bookingDate: String? = nil,
        valueDate: String? = nil,
        transactionAmount: EnableBankingAmount? = nil,
        creditorName: String? = nil,
        debtorName: String? = nil,
        remittanceInformation: [String]? = nil,
        remittanceInformationUnstructured: String? = nil,
        creditDebitIndicator: String? = nil,
        status: String? = nil
    ) {
        self.transactionId = transactionId
        self.entryReference = entryReference
        self.bookingDate = bookingDate
        self.valueDate = valueDate
        self.transactionAmount = transactionAmount
        self.creditorName = creditorName
        self.debtorName = debtorName
        self.remittanceInformation = remittanceInformation
        self.remittanceInformationUnstructured = remittanceInformationUnstructured
        self.creditDebitIndicator = creditDebitIndicator
        self.status = status
    }

    private static func flexibleString(
        in container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> String? {
        if let value = try? container.decodeIfPresent(String.self, forKey: key) {
            return value
        }
        if let intValue = try? container.decodeIfPresent(Int.self, forKey: key) {
            return String(intValue)
        }
        return nil
    }

    /// Importe firmado: `DBIT` negativo, `CRDT` positivo.
    var signedAmount: Decimal {
        guard let raw = transactionAmount?.decimalValue else { return .zero }
        switch creditDebitIndicator?.uppercased() {
        case "DBIT":
            return -raw.absoluteValue
        case "CRDT":
            return raw.absoluteValue
        default:
            return raw
        }
    }

    var currencyCode: String {
        transactionAmount?.currency ?? "EUR"
    }

    /// Fecha contable; si falta, fecha valor; si falta, hoy.
    var resolvedBookingDate: Date {
        EnableBankingDateParser.parse(bookingDate)
            ?? EnableBankingDateParser.parse(valueDate)
            ?? Date()
    }

    var isPending: Bool {
        let normalized = (status ?? "").uppercased()
        return normalized == "PDNG" || normalized == "PENDING"
    }

    /// Comercio/contraparte principal según el signo del movimiento.
    var primaryPartyName: String? {
        let isDebit = creditDebitIndicator?.uppercased() == "DBIT" || signedAmount < 0
        let candidates = isDebit ? [creditorName, debtorName] : [debtorName, creditorName]
        for candidate in candidates {
            let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    /// Concepto legible a partir de los campos de remittance.
    var remittanceText: String {
        if let parts = remittanceInformation {
            let joined = parts
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !joined.isEmpty { return joined }
        }
        if let unstructured = remittanceInformationUnstructured?.trimmingCharacters(in: .whitespacesAndNewlines), !unstructured.isEmpty {
            return unstructured
        }
        return primaryPartyName ?? ""
    }

    /// Identificador estable para deduplicar en sincronizaciones sucesivas.
    var externalIdentifier: String? {
        if let transactionId = transactionId?.trimmingCharacters(in: .whitespacesAndNewlines), !transactionId.isEmpty {
            return transactionId
        }
        if let entryReference = entryReference?.trimmingCharacters(in: .whitespacesAndNewlines), !entryReference.isEmpty {
            return entryReference
        }
        return nil
    }
}

struct EnableBankingTransactionsResponse: Decodable, Sendable, Equatable {
    let transactions: [EnableBankingTransaction]
    let continuationKey: String?

    enum CodingKeys: String, CodingKey {
        case transactions
        case continuationKey = "continuation_key"
    }

    init(transactions: [EnableBankingTransaction], continuationKey: String? = nil) {
        self.transactions = transactions
        self.continuationKey = continuationKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        transactions = (try? container.decodeIfPresent([EnableBankingTransaction].self, forKey: .transactions)) ?? []
        continuationKey = try? container.decodeIfPresent(String.self, forKey: .continuationKey)
    }
}

/// Payload de error de la API de Enable Banking.
struct EnableBankingErrorPayload: Decodable, Sendable {
    let error: String?
    let message: String?
    let detail: String?
    let errorDescription: String?

    enum CodingKeys: String, CodingKey {
        case error
        case message
        case detail
        case errorDescription = "error_description"
    }

    var bestMessage: String? {
        [message, detail, errorDescription, error]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }
}

// MARK: - Fechas

/// Parseo flexible de fechas de Enable Banking (`YYYY-MM-DD`, ISO 8601 con o sin fracciones).
enum EnableBankingDateParser {
    static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: raw) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: raw) { return date }

        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.calendar = Calendar(identifier: .gregorian)
        dayFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dayFormatter.dateFormat = "yyyy-MM-dd"
        if let date = dayFormatter.date(from: raw) { return date }

        let dateTimeFormatter = DateFormatter()
        dateTimeFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateTimeFormatter.calendar = Calendar(identifier: .gregorian)
        dateTimeFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dateTimeFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return dateTimeFormatter.date(from: raw)
    }

    static func isoDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func isoDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        return formatter.string(from: date)
    }
}
