import Foundation
import Testing
@testable import Hucha

@Suite("Enable Banking: DTOs, parseo y callbacks")
@MainActor
struct EnableBankingParsingTests {

    private func decode<T: Decodable>(_ type: T.Type, from json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    // MARK: - ASPSPs

    @Test("Decodifica el catálogo de bancos y calcula iniciales e identificador")
    func decodesASPSPs() throws {
        let json = """
        {
          "aspsps": [
            { "name": "Banco Santander", "country": "ES", "logo": "https://example.com/santander.png", "beta": false },
            { "name": "CaixaBank", "country": "ES" },
            { "name": "BBVA", "country": "ES", "beta": true }
          ]
        }
        """
        let response = try decode(EnableBankingASPSPResponse.self, from: json)
        #expect(response.aspsps.count == 3)

        let santander = response.aspsps[0]
        #expect(santander.name == "Banco Santander")
        #expect(santander.country == "ES")
        #expect(santander.logo == "https://example.com/santander.png")
        #expect(santander.beta == false)
        #expect(santander.initials == "BS")
        #expect(santander.id == "ES-Banco Santander")

        let caixa = response.aspsps[1]
        #expect(caixa.beta == nil)
        #expect(caixa.initials == "C")

        let bbva = response.aspsps[2]
        #expect(bbva.beta == true)
        #expect(bbva.initials == "B")

        // El catálogo se vuelve a codificar sin perder campos.
        let roundTrip = try JSONDecoder().decode(
            EnableBankingASPSPResponse.self,
            from: try JSONEncoder().encode(response)
        )
        #expect(roundTrip == response)
    }

    // MARK: - Sesión

    @Test("Decodifica la sesión con account_id como objeto o cadena y access.valid_until")
    func decodesSession() throws {
        let json = """
        {
          "session_id": "session-123",
          "status": "AUTHORIZED",
          "psu_id_hash": "hash-abc",
          "aspsp": { "name": "BBVA", "country": "ES" },
          "access": { "valid_until": "2026-06-01T00:00:00Z" },
          "accounts": [
            {
              "uid": "acc-1",
              "account_id": { "iban": "ES9121000418450200051332" },
              "name": "Cuenta Nómina",
              "currency": "EUR",
              "cash_account_type": "CACC",
              "product": "Cuenta Online",
              "details": "ES9121000418450200051332",
              "usage": "PRIV"
            },
            {
              "uid": "acc-2",
              "account_id": "ES7620770024003102575766",
              "name": "Cuenta Ahorro",
              "currency": "EUR",
              "cash_account_type": "SVGS"
            },
            {
              "uid": "acc-3",
              "account_id": { "other": { "identification": "CARD-9999", "scheme_name": "CARD" } },
              "details": "ES0000000000000000000001",
              "name": "Tarjeta"
            },
            { "uid": "acc-4" }
          ]
        }
        """
        let session = try decode(EnableBankingSessionResponse.self, from: json)
        #expect(session.sessionId == "session-123")
        #expect(session.status == "AUTHORIZED")
        #expect(session.psuIdHash == "hash-abc")
        #expect(session.aspsp == EnableBankingASPSPRef(name: "BBVA", country: "ES"))
        #expect(session.accounts.count == 4)

        #expect(session.access?.validUntilDate == TestCalendar.date(2026, 6, 1, hour: 0))
        #expect(EnableBankingAccess(validUntil: "no-es-fecha").validUntilDate == nil)

        let first = session.accounts[0]
        #expect(first.id == "acc-1")
        #expect(first.iban == "ES9121000418450200051332")
        #expect(first.name == "Cuenta Nómina")
        #expect(first.currency == "EUR")
        #expect(first.cashAccountType == "CACC")
        #expect(first.product == "Cuenta Online")
        #expect(first.usage == "PRIV")

        let second = session.accounts[1]
        #expect(second.accountId?.iban == "ES7620770024003102575766")
        #expect(second.iban == "ES7620770024003102575766")
        #expect(second.cashAccountType == "SVGS")

        // Si hay details, tiene prioridad sobre other.identification.
        let third = session.accounts[2]
        #expect(third.accountId?.other?.identification == "CARD-9999")
        #expect(third.iban == "ES0000000000000000000001")
        #expect(third.currency == nil)

        let fourth = session.accounts[3]
        #expect(fourth.iban == nil)
        #expect(fourth.name == nil)
    }

    @Test("Sesión sin cuentas o sin campos opcionales no falla")
    func decodesMinimalSession() throws {
        let session = try decode(EnableBankingSessionResponse.self, from: #"{ "session_id": "s-min" }"#)
        #expect(session.sessionId == "s-min")
        #expect(session.accounts.isEmpty)
        #expect(session.access == nil)
        #expect(session.aspsp == nil)
        #expect(session.psuIdHash == nil)
        #expect(session.status == nil)
    }

    // MARK: - Saldos

    @Test("Elige el saldo preferido (ITAV > CLAV > …) y decodifica importes")
    func decodesBalances() throws {
        let json = """
        {
          "balances": [
            {
              "balance_amount": { "amount": "1500.00", "currency": "EUR" },
              "balance_type": "CLAV",
              "reference_date": "2026-03-19"
            },
            {
              "balance_amount": { "amount": "1600.50", "currency": "EUR" },
              "balance_type": "ITAV",
              "reference_date": "2026-03-20"
            },
            {
              "balance_amount": { "amount": "1490.10", "currency": "GBP" },
              "balance_type": "CLBD"
            }
          ]
        }
        """
        let response = try decode(EnableBankingBalancesResponse.self, from: json)
        #expect(response.balances.count == 3)

        let preferred = try #require(response.preferredBalance())
        #expect(preferred.balanceType == "ITAV")
        #expect(preferred.decimalValue == TestCalendar.decimal("1600.50"))
        #expect(preferred.currencyCode == "EUR")
        #expect(preferred.referenceDateValue == TestCalendar.date(2026, 3, 20, hour: 0))

        // Sin ITAV/CLAV conocidos, gana el contable (CLBD) sobre un tipo desconocido.
        let fallbackJSON = """
        {
          "balances": [
            { "balance_amount": { "amount": "10.00", "currency": "EUR" }, "balance_type": "XXXX" },
            { "balance_amount": { "amount": "20.00", "currency": "EUR" }, "balance_type": "CLBD" }
          ]
        }
        """
        let fallback = try decode(EnableBankingBalancesResponse.self, from: fallbackJSON)
        #expect(fallback.preferredBalance()?.balanceType == "CLBD")
        #expect(fallback.preferredBalance()?.decimalValue == 20)

        // Si no hay tipos reconocidos, se usa el primero; si está vacío, nil.
        let unknown = try decode(EnableBankingBalancesResponse.self, from: #"{ "balances": [ { "balance_amount": { "amount": "7.77" } } ] }"#)
        #expect(unknown.preferredBalance()?.balanceType == nil)
        #expect(unknown.preferredBalance()?.currencyCode == "EUR")
        #expect(unknown.preferredBalance()?.decimalValue == TestCalendar.decimal("7.77"))
        #expect(EnableBankingBalancesResponse(balances: []).preferredBalance() == nil)
    }

    @Test("EnableBankingAmount acepta importe como cadena o número y coma decimal")
    func decodesAmounts() throws {
        let stringJSON = #"{ "amount": "12.50", "currency": "EUR" }"#
        let numberJSON = #"{ "amount": 2350.75, "currency": "EUR" }"#
        let decimalJSON = #"{ "amount": 10 }"#

        #expect(try decode(EnableBankingAmount.self, from: stringJSON).decimalValue == TestCalendar.decimal("12.50"))
        #expect(try decode(EnableBankingAmount.self, from: numberJSON).decimalValue == TestCalendar.decimal("2350.75"))
        #expect(try decode(EnableBankingAmount.self, from: decimalJSON).decimalValue == 10)
        #expect(try decode(EnableBankingAmount.self, from: decimalJSON).currency == "EUR")

        #expect(EnableBankingAmount.parseDecimal("12,50") == TestCalendar.decimal("12.50"))
        #expect(EnableBankingAmount.parseDecimal("  1 234.56 ") == TestCalendar.decimal("1234.56"))
    }

    // MARK: - Movimientos

    @Test("Decodifica movimientos con importes, indicadores, contrapartes y remittance flexibles")
    func decodesTransactions() throws {
        let json = """
        {
          "transactions": [
            {
              "transaction_id": "tx-1",
              "booking_date": "2026-03-05",
              "transaction_amount": { "amount": "12.50", "currency": "EUR" },
              "credit_debit_indicator": "DBIT",
              "creditor": { "name": "Netflix" },
              "remittance_information": ["Cuota mensual", "Marzo"],
              "status": "BOOK"
            },
            {
              "entry_reference": 12345,
              "booking_date": "2026-03-01",
              "transaction_amount": { "amount": 2350.00, "currency": "EUR" },
              "credit_debit_indicator": "CRDT",
              "debtor": { "name": "Empresa SL" },
              "remittance_information": "Nómina marzo"
            },
            {
              "transaction_id": "tx-3",
              "value_date": "2026-02-10",
              "transaction_amount": { "amount": "49.90" },
              "credit_debit_indicator": "DBIT",
              "creditor_name": "Amazon Prime",
              "remittance_information_unstructured": "Suscripción anual",
              "status": "PDNG"
            },
            {
              "transaction_id": "tx-4",
              "booking_date": "2026-03-07T08:30:00Z",
              "transaction_amount": { "amount": 10, "currency": "USD" }
            }
          ],
          "continuation_key": "page-2"
        }
        """
        let response = try decode(EnableBankingTransactionsResponse.self, from: json)
        #expect(response.transactions.count == 4)
        #expect(response.continuationKey == "page-2")

        // 1. Cargo con tarjeta/transferencia: DBIT → negativo.
        let first = response.transactions[0]
        #expect(first.signedAmount == TestCalendar.decimal("-12.50"))
        #expect(first.primaryPartyName == "Netflix")
        #expect(first.creditorName == "Netflix")
        #expect(first.remittanceText == "Cuota mensual · Marzo")
        #expect(first.externalIdentifier == "tx-1")
        #expect(first.currencyCode == "EUR")
        #expect(first.resolvedBookingDate == TestCalendar.date(2026, 3, 5, hour: 0))
        #expect(!first.isPending)
        #expect(!first.transactionIdIsMissing)

        // 2. Abono: CRDT → positivo; entry_reference numérico se convierte en cadena.
        let second = response.transactions[1]
        #expect(second.signedAmount == TestCalendar.decimal("2350.00"))
        #expect(second.primaryPartyName == "Empresa SL")
        #expect(second.remittanceInformation == ["Nómina marzo"])
        #expect(second.remittanceText == "Nómina marzo")
        #expect(second.externalIdentifier == "12345")
        #expect(second.transactionId == nil)

        // 3. Sin fecha contable usa la fecha valor; estado pendiente; remittance unstructured.
        let third = response.transactions[2]
        #expect(third.bookingDate == nil)
        #expect(third.resolvedBookingDate == TestCalendar.date(2026, 2, 10, hour: 0))
        #expect(third.signedAmount == TestCalendar.decimal("-49.90"))
        #expect(third.primaryPartyName == "Amazon Prime")
        #expect(third.remittanceText == "Suscripción anual")
        #expect(third.isPending)
        #expect(third.currencyCode == "EUR")

        // 4. Sin indicador: se respeta el signo del importe; fecha ISO 8601 completa.
        let fourth = response.transactions[3]
        #expect(fourth.creditDebitIndicator == nil)
        #expect(fourth.signedAmount == 10)
        #expect(fourth.currencyCode == "USD")
        #expect(fourth.primaryPartyName == nil)
        #expect(fourth.resolvedBookingDate == TestCalendar.date(2026, 3, 7, hour: 8).addingTimeInterval(30 * 60))
        #expect(fourth.remittanceText == "")

        // DBIT con importe ya negativo no se convierte en positivo.
        let negativeRaw = EnableBankingTransaction(
            transactionAmount: EnableBankingAmount(amount: "-25.00"),
            creditDebitIndicator: "DBIT"
        )
        #expect(negativeRaw.signedAmount == TestCalendar.decimal("-25.00"))
        let creditWithNegativeRaw = EnableBankingTransaction(
            transactionAmount: EnableBankingAmount(amount: "-25.00"),
            creditDebitIndicator: "CRDT"
        )
        #expect(creditWithNegativeRaw.signedAmount == TestCalendar.decimal("25.00"))
    }

    @Test("Respuesta de movimientos vacía o sin transactions no falla")
    func decodesEmptyTransactions() throws {
        let empty = try decode(EnableBankingTransactionsResponse.self, from: #"{ "continuation_key": null }"#)
        #expect(empty.transactions.isEmpty)
        #expect(empty.continuationKey == nil)

        let blank = try decode(EnableBankingTransactionsResponse.self, from: "{}")
        #expect(blank.transactions.isEmpty)
        #expect(blank.continuationKey == nil)
    }

    @Test("Payload de error: elige el mensaje más descriptivo disponible")
    func decodesErrorPayload() throws {
        let full = try decode(
            EnableBankingErrorPayload.self,
            from: #"{ "error": "invalid_grant", "message": "Authorization code expired", "detail": "detalle" }"#
        )
        #expect(full.bestMessage == "Authorization code expired")

        let onlyError = try decode(EnableBankingErrorPayload.self, from: #"{ "error": "access_denied" }"#)
        #expect(onlyError.bestMessage == "access_denied")

        let empty = try decode(EnableBankingErrorPayload.self, from: #"{ "error": "  " }"#)
        #expect(empty.bestMessage == nil)
    }

    // MARK: - Fechas

    @Test("Parser de fechas: yyyy-MM-dd, ISO 8601 con zona, fracciones y sin zona")
    func parsesDates() {
        #expect(EnableBankingDateParser.parse(nil) == nil)
        #expect(EnableBankingDateParser.parse("") == nil)
        #expect(EnableBankingDateParser.parse("   ") == nil)
        #expect(EnableBankingDateParser.parse("05/03/2026") == nil)

        let day = EnableBankingDateParser.parse("2026-03-05")
        #expect(day == TestCalendar.date(2026, 3, 5, hour: 0))
        #expect(EnableBankingDateParser.isoDay(day!) == "2026-03-05")

        let zulu = EnableBankingDateParser.parse("2026-03-05T10:15:30Z")
        #expect(zulu == TestCalendar.date(2026, 3, 5, hour: 10).addingTimeInterval(15 * 60 + 30))
        #expect(EnableBankingDateParser.isoDateTime(zulu!) == "2026-03-05T10:15:30Z")
        #expect(EnableBankingDateParser.isoDay(zulu!) == "2026-03-05")

        let fractional = EnableBankingDateParser.parse("2026-03-05T10:15:30.250Z")
        #expect(fractional != nil)
        #expect(EnableBankingDateParser.isoDay(fractional!) == "2026-03-05")

        let noZone = EnableBankingDateParser.parse("2026-03-05T10:15:30")
        #expect(noZone == zulu)

        let offset = EnableBankingDateParser.parse("2026-03-05T11:15:30+01:00")
        #expect(offset == zulu)
    }

    // MARK: - Callback OAuth / SCA

    @Test("Parsea el callback tesoreria://callback válido con y sin state")
    func parsesValidCallback() throws {
        let full = try #require(URL(string: "tesoreria://callback?code=abc123&state=state-xyz"))
        #expect(BankAuthSessionManager.isValidCallbackURL(full))
        let parsed = try BankAuthSessionManager.parseCallback(from: full)
        #expect(parsed == AuthCallback(code: "abc123", state: "state-xyz"))

        let minimal = try #require(URL(string: "tesoreria://callback?code=only-code"))
        let parsedMinimal = try BankAuthSessionManager.parseCallback(from: minimal)
        #expect(parsedMinimal == AuthCallback(code: "only-code", state: nil))

        // Esquema y host en mayúsculas siguen siendo válidos.
        let uppercase = try #require(URL(string: "TESORERIA://CALLBACK?code=ABC"))
        #expect(BankAuthSessionManager.isValidCallbackURL(uppercase))
        let parsedUppercase = try BankAuthSessionManager.parseCallback(from: uppercase)
        #expect(parsedUppercase == AuthCallback(code: "ABC", state: nil))
    }

    @Test("Rechaza URLs que no son el callback de Hucha")
    func rejectsInvalidCallbackURL() {
        let https = URL(string: "https://callback?code=abc")!
        let otherHost = URL(string: "tesoreria://other?code=abc")!
        let noHost = URL(string: "tesoreria:///callback?code=abc")!

        #expect(!BankAuthSessionManager.isValidCallbackURL(https))
        #expect(!BankAuthSessionManager.isValidCallbackURL(otherHost))
        #expect(!BankAuthSessionManager.isValidCallbackURL(noHost))

        #expect(throws: BankAuthError.invalidCallback) {
            try BankAuthSessionManager.parseCallback(from: https)
        }
        #expect(throws: BankAuthError.invalidCallback) {
            try BankAuthSessionManager.parseCallback(from: otherHost)
        }
        #expect(throws: BankAuthError.invalidCallback) {
            try BankAuthSessionManager.parseCallback(from: noHost)
        }
    }

    @Test("Detecta errores del proveedor y código ausente")
    func detectsProviderErrorsAndMissingCode() throws {
        let providerError = URL(string: "tesoreria://callback?error=access_denied&error_description=User%20denied")!
        #expect(throws: BankAuthError.providerError("User denied")) {
            try BankAuthSessionManager.parseCallback(from: providerError)
        }

        let providerErrorNoDescription = URL(string: "tesoreria://callback?error=access_denied")!
        #expect(throws: BankAuthError.providerError("access_denied")) {
            try BankAuthSessionManager.parseCallback(from: providerErrorNoDescription)
        }

        let missingCode = URL(string: "tesoreria://callback?state=state-xyz")!
        #expect(throws: BankAuthError.missingCode) {
            try BankAuthSessionManager.parseCallback(from: missingCode)
        }

        let emptyCode = URL(string: "tesoreria://callback?code=&state=state-xyz")!
        #expect(throws: BankAuthError.missingCode) {
            try BankAuthSessionManager.parseCallback(from: emptyCode)
        }
    }

    @Test("validateState compara el state recibido con el esperado")
    func validatesState() throws {
        let manager = BankAuthSessionManager()

        #expect(throws: Never.self) {
            try manager.validateState(AuthCallback(code: "abc", state: "same"), expectedState: "same")
        }
        // Si el banco no devuelve state, no se bloquea el flujo.
        #expect(throws: Never.self) {
            try manager.validateState(AuthCallback(code: "abc", state: nil), expectedState: "expected")
        }
        #expect(throws: BankAuthError.invalidState) {
            try manager.validateState(AuthCallback(code: "abc", state: "other"), expectedState: "expected")
        }
    }

    @Test("AuthCallbackRouter enruta callbacks, ignora otras URLs y consume el resultado")
    func callbackRouter() throws {
        let router = AuthCallbackRouter()

        // Otras URLs de la app (widget, etc.) no se consumen como callback.
        #expect(!router.handle(URL(string: "tesoreria://inicio")!))
        #expect(router.lastCallback == nil)
        #expect(router.handle(URL(string: "https://example.com")!) == false)

        let successURL = try #require(URL(string: "tesoreria://callback?code=ok-code&state=s1"))
        #expect(router.handle(successURL))
        #expect(router.lastCallback == AuthCallback(code: "ok-code", state: "s1"))
        #expect(router.lastError == nil)
        #expect(router.lastURL == successURL)

        let consumed = router.consume()
        #expect(consumed == AuthCallback(code: "ok-code", state: "s1"))
        #expect(router.consume() == nil)
        #expect(router.lastURL == nil)

        // Callback con error del banco: se enruta, sin callback y con mensaje de error.
        let errorURL = try #require(URL(string: "tesoreria://callback?error=access_denied"))
        #expect(router.handle(errorURL))
        #expect(router.lastCallback == nil)
        #expect(router.lastError == BankAuthError.providerError("access_denied").errorDescription)

        // Un callback válido posterior limpia el error.
        #expect(router.handle(successURL))
        #expect(router.lastError == nil)
        #expect(router.consume()?.code == "ok-code")
    }
}

private extension EnableBankingTransaction {
    /// `transactionId` es opcional en el DTO; el helper evita comparar contra `nil` ambiguo.
    var transactionIdIsMissing: Bool { transactionId == nil }
}
