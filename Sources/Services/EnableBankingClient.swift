import Foundation

enum EnableBankingError: LocalizedError, Equatable {
    case invalidURL
    case invalidResponse
    case network(String)
    case http(status: Int, message: String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL de Enable Banking no válida."
        case .invalidResponse:
            return "Respuesta no válida del servidor."
        case .network(let message):
            return "Sin conexión con Enable Banking: \(message)"
        case .http(let status, let message):
            if status == 401 || status == 403 {
                return "Credenciales de Enable Banking rechazadas (\(status)). Revisa el Application ID y la clave .pem. \(message)"
            }
            return "Enable Banking respondió \(status): \(message)"
        case .decoding(let message):
            return "No se pudo interpretar la respuesta de Enable Banking: \(message)"
        }
    }
}

/// Cliente REST de Enable Banking (AISP, solo lectura).
/// Cada petición se autentica con un JWT RS256 firmado localmente.
struct EnableBankingClient: Sendable {
    static let defaultBaseURL = URL(string: "https://api.enablebanking.com")!
    static let defaultRedirectURL = URL(string: "https://everfolkstudio.es/tesoreria/callback/")!

    let baseURL: URL
    let applicationId: String
    let privateKeyPEM: String
    let urlSession: URLSession

    init(
        baseURL: URL = EnableBankingClient.defaultBaseURL,
        applicationId: String,
        privateKeyPEM: String,
        urlSession: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.applicationId = applicationId
        self.privateKeyPEM = privateKeyPEM
        self.urlSession = urlSession
    }

    // MARK: - Endpoints

    /// `GET /aspsps?country=ES`
    func fetchASPSPs(country: String = "ES") async throws -> [ASPSP] {
        let response: EnableBankingASPSPResponse = try await get(
            path: "/aspsps",
            query: [URLQueryItem(name: "country", value: country)]
        )
        return response.aspsps
    }

    /// `POST /auth` — inicia el flujo SCA y devuelve la URL del banco.
    func startAuthorization(
        aspsp: EnableBankingASPSPRef,
        redirectURL: URL = EnableBankingClient.defaultRedirectURL,
        state: String,
        validUntil: Date,
        psuType: String = "personal"
    ) async throws -> EnableBankingAuthResponse {
        let body = EnableBankingAuthRequest(
            access: EnableBankingAccess(validUntil: EnableBankingDateParser.isoDateTime(validUntil)),
            aspsp: aspsp,
            state: state,
            redirectURL: redirectURL.absoluteString,
            psuType: psuType
        )
        return try await post(path: "/auth", body: body)
    }

    /// `POST /sessions` — canjea el `code` del callback por una sesión con sus cuentas.
    func createSession(code: String) async throws -> EnableBankingSessionResponse {
        try await post(path: "/sessions", body: EnableBankingSessionCodeRequest(code: code))
    }

    /// `GET /accounts/{id}/balances`
    func fetchBalances(accountUID: String) async throws -> [EnableBankingBalance] {
        let response: EnableBankingBalancesResponse = try await get(
            path: "/accounts/\(accountUID)/balances"
        )
        return response.balances
    }

    /// `GET /accounts/{id}/transactions?date_from=...&date_to=...`
    func fetchTransactions(
        accountUID: String,
        dateFrom: Date,
        dateTo: Date,
        continuationKey: String? = nil
    ) async throws -> EnableBankingTransactionsResponse {
        var query = [
            URLQueryItem(name: "date_from", value: EnableBankingDateParser.isoDay(dateFrom)),
            URLQueryItem(name: "date_to", value: EnableBankingDateParser.isoDay(dateTo))
        ]
        if let continuationKey, !continuationKey.isEmpty {
            query.append(URLQueryItem(name: "continuation_key", value: continuationKey))
        }
        return try await get(path: "/accounts/\(accountUID)/transactions", query: query)
    }

    /// Descarga todas las páginas de movimientos de una cuenta.
    func fetchAllTransactions(
        accountUID: String,
        dateFrom: Date,
        dateTo: Date,
        maxPages: Int = 20
    ) async throws -> [EnableBankingTransaction] {
        var all: [EnableBankingTransaction] = []
        var continuationKey: String?
        var page = 0
        repeat {
            let response = try await fetchTransactions(
                accountUID: accountUID,
                dateFrom: dateFrom,
                dateTo: dateTo,
                continuationKey: continuationKey
            )
            all.append(contentsOf: response.transactions)
            continuationKey = response.continuationKey
            page += 1
        } while (continuationKey?.isEmpty == false) && page < maxPages
        return all
    }

    // MARK: - Transporte

    private func get<Response: Decodable>(path: String, query: [URLQueryItem] = []) async throws -> Response {
        let request = try makeRequest(path: path, query: query, method: "GET", body: nil)
        return try await send(request)
    }

    private func post<Body: Encodable, Response: Decodable>(path: String, body: Body) async throws -> Response {
        let encoder = JSONEncoder()
        let data: Data
        do {
            data = try encoder.encode(body)
        } catch {
            throw EnableBankingError.decoding(error.localizedDescription)
        }
        let request = try makeRequest(path: path, query: [], method: "POST", body: data)
        return try await send(request)
    }

    private func makeRequest(path: String, query: [URLQueryItem], method: String, body: Data?) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw EnableBankingError.invalidURL
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw EnableBankingError.invalidURL }

        let jwt = try JWTGenerator.generateJWT(applicationId: applicationId, privateKeyPEM: privateKeyPEM)

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func send<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw EnableBankingError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw EnableBankingError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let payload = try? JSONDecoder().decode(EnableBankingErrorPayload.self, from: data)
            let message = payload?.bestMessage ?? String(data: data, encoding: .utf8) ?? "Error HTTP \(http.statusCode)"
            throw EnableBankingError.http(status: http.statusCode, message: message)
        }

        do {
            let decoder = JSONDecoder()
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw EnableBankingError.decoding(error.localizedDescription)
        }
    }
}
