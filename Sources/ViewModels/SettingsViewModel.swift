import Foundation
import Observation
import SwiftData

/// Lógica de Ajustes: credenciales Enable Banking, alta de bancos, revocación, reglas y backups.
@MainActor
@Observable
final class SettingsViewModel {
    // MARK: - Enable Banking: credenciales

    var applicationIdInput = ""
    var privateKeyFileName: String?
    private var pendingPrivateKeyPEM: String?
    private(set) var hasSavedCredentials = false
    private(set) var hasSavedPrivateKey = false

    // MARK: - Catálogo de bancos y conexión

    var aspsps: [ASPSP] = []
    var aspspSearchText = ""
    var isLoadingASPSPs = false
    var isConnecting = false
    var connectingASPSPName: String?
    var consentDays = 90
    var useExternalSafariForAuth = false

    // MARK: - Mensajes

    var errorMessage: String?
    var infoMessage: String?

    // MARK: - Reglas

    var isPresentingRuleEditor = false
    var editingRuleID: UUID?
    var ruleKeyword = ""
    var ruleCategory: TransactionCategory = .other
    var ruleMinText = ""
    var ruleMaxText = ""
    var rulePriorityText = "150"
    var ruleErrorMessage: String?

    // MARK: - Credenciales

    func loadCredentials(keychain: KeychainService) {
        applicationIdInput = keychain.applicationId ?? ""
        hasSavedPrivateKey = keychain.privateKeyPEM != nil
        hasSavedCredentials = keychain.isEnableBankingConfigured
        pendingPrivateKeyPEM = nil
        privateKeyFileName = nil
    }

    var hasPendingPrivateKey: Bool {
        pendingPrivateKeyPEM != nil
    }

    /// Importa el archivo `.pem` elegido con `fileImporter`. Acepta PKCS#8 o PKCS#1 sin cifrar.
    @discardableResult
    func importPrivateKey(from url: URL) -> Bool {
        errorMessage = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) else {
                errorMessage = "El archivo .pem no está en texto UTF-8 válido."
                return false
            }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.contains("-----BEGIN") && trimmed.contains("PRIVATE KEY-----") else {
                errorMessage = "El archivo no parece una clave privada PEM. Debe empezar por «-----BEGIN " + "PRIVATE KEY-----»."
                return false
            }
            guard !trimmed.contains("ENCRYPTED") else {
                errorMessage = "La clave está cifrada. Descarga la clave privada .pem sin contraseña desde Enable Banking."
                return false
            }
            pendingPrivateKeyPEM = trimmed
            privateKeyFileName = url.lastPathComponent
            infoMessage = "Clave «\(url.lastPathComponent)» lista. Pulsa «Guardar credenciales» para almacenarla en el Keychain."
            return true
        } catch {
            errorMessage = "No se pudo leer el archivo: \(error.localizedDescription)"
            return false
        }
    }

    /// Valida y guarda Application ID + clave privada en el Keychain.
    @discardableResult
    func saveCredentials(keychain: KeychainService) -> Bool {
        errorMessage = nil
        let appId = applicationIdInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !appId.isEmpty else {
            errorMessage = "Introduce tu Application ID de Enable Banking."
            return false
        }
        let pem = pendingPrivateKeyPEM ?? keychain.privateKeyPEM
        guard let pem, !pem.isEmpty else {
            errorMessage = "Importa tu archivo de clave privada .pem."
            return false
        }
        do {
            try keychain.saveEnableBankingConfiguration(applicationId: appId, privateKeyPEM: pem)
            pendingPrivateKeyPEM = nil
            privateKeyFileName = nil
            loadCredentials(keychain: keychain)
            infoMessage = "Credenciales guardadas de forma segura en el Keychain de este iPhone."
            return true
        } catch {
            errorMessage = "No se pudieron guardar las credenciales: \(error.localizedDescription)"
            return false
        }
    }

    /// Elimina las credenciales guardadas del Keychain.
    func removeCredentials(keychain: KeychainService) {
        do {
            try keychain.removeEnableBankingConfiguration()
            pendingPrivateKeyPEM = nil
            applicationIdInput = ""
            loadCredentials(keychain: keychain)
            aspsps = []
            infoMessage = "Credenciales eliminadas del Keychain."
            errorMessage = nil
        } catch {
            errorMessage = "No se pudieron eliminar las credenciales: \(error.localizedDescription)"
        }
    }

    private func resolvedCredentials(keychain: KeychainService) -> (applicationId: String, privateKeyPEM: String)? {
        let typedId = applicationIdInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let appId = typedId.isEmpty ? (keychain.applicationId ?? "") : typedId
        let pem = pendingPrivateKeyPEM ?? keychain.privateKeyPEM
        guard !appId.isEmpty, let pem, !pem.isEmpty else { return nil }
        return (appId, pem)
    }

    /// Carga el catálogo de bancos españoles (`GET /aspsps?country=ES`).
    @discardableResult
    func loadASPSPs(keychain: KeychainService) async -> Bool {
        guard !isLoadingASPSPs else { return false }
        errorMessage = nil
        guard let credentials = resolvedCredentials(keychain: keychain) else {
            errorMessage = "Guardes primero tu Application ID y tu clave privada .pem para consultar los bancos."
            return false
        }
        isLoadingASPSPs = true
        defer { isLoadingASPSPs = false }
        do {
            let client = EnableBankingClient(
                applicationId: credentials.applicationId,
                privateKeyPEM: credentials.privateKeyPEM
            )
            let fetched = try await client.fetchASPSPs(country: "ES")
            aspsps = fetched.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            if aspsps.isEmpty {
                infoMessage = "Enable Banking no devolvió bancos para España en este momento."
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    var filteredASPSPs: [ASPSP] {
        let query = aspspSearchText.foldedForMatching
        guard !query.isEmpty else { return aspsps }
        return aspsps.filter { $0.name.foldedForMatching.contains(query) }
    }

    /// Bancos del catálogo BankLogoCatalog (con logo reconocible): BBVA, CaixaBank, imagin, Santander, Openbank, Sabadell, ING, Bankinter, Abanca, Cajamar, Caja Rural, MyInvestor, Revolut, N26, etc.
    var mainASPSPs: [ASPSP] {
        aspsps.filter { BankLogoCatalog.bank(for: $0.name) != nil }
    }

    /// Resto de entidades ASPSP que no tienen logo en el catálogo local
    var otherASPSPs: [ASPSP] {
        aspsps.filter { BankLogoCatalog.bank(for: $0.name) == nil }
    }

    /// Flujo completo: `/auth` → `ASWebAuthenticationSession` → callback `tesoreria://callback` → `/sessions`.
    @discardableResult
    func connect(
        aspsp: ASPSP,
        keychain: KeychainService,
        appState: AppState,
        context: ModelContext
    ) async -> Bool {
        guard !isConnecting else { return false }
        errorMessage = nil
        infoMessage = nil

        guard let credentials = resolvedCredentials(keychain: keychain) else {
            errorMessage = "Introduce y guarda tu Application ID y tu clave privada .pem antes de conectar un banco."
            return false
        }

        // Si el usuario escribió credenciales nuevas, se guardan para las próximas sync.
        if credentials.applicationId != keychain.applicationId || credentials.privateKeyPEM != keychain.privateKeyPEM {
            do {
                try keychain.saveEnableBankingConfiguration(
                    applicationId: credentials.applicationId,
                    privateKeyPEM: credentials.privateKeyPEM
                )
                pendingPrivateKeyPEM = nil
                privateKeyFileName = nil
                loadCredentials(keychain: keychain)
            } catch {
                errorMessage = "No se pudieron guardar las credenciales: \(error.localizedDescription)"
                return false
            }
        }

        isConnecting = true
        connectingASPSPName = aspsp.name
        defer {
            isConnecting = false
            connectingASPSPName = nil
        }

        do {
            let client = EnableBankingClient(
                applicationId: credentials.applicationId,
                privateKeyPEM: credentials.privateKeyPEM
            )
            let now = Date()
            let state = UUID().uuidString
            let clampedDays = min(180, max(90, consentDays))
            let validUntil = Calendar.current.date(byAdding: .day, value: clampedDays, to: now)
                ?? now.addingTimeInterval(TimeInterval(clampedDays) * 86_400)

            let auth = try await client.startAuthorization(
                aspsp: EnableBankingASPSPRef(name: aspsp.name, country: aspsp.country),
                redirectURL: EnableBankingClient.defaultRedirectURL,
                state: state,
                validUntil: validUntil
            )
            guard let authURL = URL(string: auth.url) else { throw EnableBankingError.invalidURL }

            let callbackURL: URL
            if useExternalSafariForAuth {
                callbackURL = try await appState.authSessionManager.authorizeInExternalSafari(url: authURL)
            } else {
                callbackURL = try await appState.authSessionManager.authorize(url: authURL)
            }
            let callback = try BankAuthSessionManager.parseCallback(from: callbackURL)
            try appState.authSessionManager.validateState(callback, expectedState: state)
            _ = appState.callbackRouter.consume()

            let session = try await client.createSession(code: callback.code)
            try persist(connectionFrom: aspsp, session: session, authPSUHash: auth.psuIdHash, validUntil: validUntil, now: now, keychain: keychain, context: context)

            let added = await appState.syncCoordinator.syncAll(context: context, reason: .manual)
            if let syncError = appState.syncCoordinator.lastError {
                infoMessage = "\(aspsp.name) conectado, pero la primera sincronización tuvo avisos: \(syncError)"
            } else {
                let accountCount = session.accounts.count
                infoMessage = "\(aspsp.name) conectado con \(accountCount) \(accountCount == 1 ? "cuenta" : "cuentas") y \(added) \(added == 1 ? "movimiento nuevo" : "movimientos nuevos")."
            }
            aspspSearchText = ""
            return true
        } catch let authError as BankAuthError where authError == .cancelled {
            errorMessage = "Autorización cancelada. No se ha conectado ningún banco."
            return false
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func persist(
        connectionFrom aspsp: ASPSP,
        session: EnableBankingSessionResponse,
        authPSUHash: String?,
        validUntil: Date,
        now: Date,
        keychain: KeychainService,
        context: ModelContext
    ) throws {
        // Si ya existía una conexión previa de la misma entidad, se reemplaza (reautorización).
        let existing = try context.fetch(FetchDescriptor<BankConnection>())
        for old in existing where !old.isDemo && old.aspspName.caseInsensitiveCompare(aspsp.name) == .orderedSame {
            try? keychain.deleteSessionId(for: old.id)
            context.delete(old)
        }

        let connection = BankConnection(
            aspspName: aspsp.name,
            aspspCountry: aspsp.country,
            logoURLString: aspsp.logo,
            sessionId: session.sessionId,
            psuIdHash: session.psuIdHash ?? authPSUHash,
            authorizedAt: now,
            consentValidUntil: session.access?.validUntilDate ?? validUntil,
            lastSyncedAt: nil,
            isDemo: false
        )
        context.insert(connection)

        for remote in session.accounts {
            let trimmedName = remote.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let trimmedProduct = remote.product?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let resolvedName: String
            if !trimmedName.isEmpty {
                resolvedName = trimmedName
            } else if !trimmedProduct.isEmpty {
                resolvedName = trimmedProduct
            } else {
                resolvedName = "\(aspsp.name) · \(AccountKind.from(cashAccountType: remote.cashAccountType, product: remote.product, name: remote.name).displayName)"
            }
            let account = BankAccount(
                externalUID: remote.uid,
                iban: remote.iban,
                name: resolvedName,
                product: trimmedProduct.isEmpty ? nil : trimmedProduct,
                currencyCode: remote.currency ?? "EUR",
                cashAccountTypeRaw: remote.cashAccountType,
                balance: .zero,
                availableBalance: nil,
                balanceUpdatedAt: nil,
                isDemo: false,
                createdAt: now
            )
            context.insert(account)
            account.connection = connection
        }

        try keychain.saveSessionId(session.sessionId, for: connection.id)
        try context.save()
    }

    /// Revoca/desconecta un banco: borra su token del Keychain, sus cuentas y movimientos locales.
    func disconnect(
        connection: BankConnection,
        keychain: KeychainService,
        appState: AppState,
        context: ModelContext
    ) {
        errorMessage = nil
        let name = connection.aspspName
        let wasDemo = connection.isDemo
        if !wasDemo {
            try? keychain.deleteSessionId(for: connection.id)
        }
        context.delete(connection)
        do {
            try context.save()
            try? appState.syncCoordinator.postProcess(context: context)
            let remaining = try context.fetch(FetchDescriptor<BankConnection>())
            if wasDemo {
                appState.isDemoModeEnabled = remaining.contains { $0.isDemo && !$0.isRevoked }
            }
            appState.syncCoordinator.refreshWidgetSummary(context: context, isDiscreet: appState.isWidgetDiscreet)
            infoMessage = wasDemo
                ? "Datos demo de \(name) eliminados."
                : "\(name) desconectado. Se eliminaron sus cuentas y movimientos locales."
        } catch {
            errorMessage = "No se pudo desconectar \(name): \(error.localizedDescription)"
        }
    }

    // MARK: - Modo demo

    func activateDemo(appState: AppState, context: ModelContext) {
        errorMessage = nil
        do {
            try appState.activateDemo(context: context)
            infoMessage = "Modo Demo activado: 3 bancos, cuentas, 14 meses de movimientos, suscripciones, presupuestos y préstamos."
        } catch {
            errorMessage = "No se pudieron cargar los datos demo: \(error.localizedDescription)"
        }
    }

    func removeDemoData(appState: AppState, context: ModelContext) {
        errorMessage = nil
        do {
            try appState.removeDemoData(context: context)
            infoMessage = "Datos demo eliminados."
        } catch {
            errorMessage = "No se pudieron eliminar los datos demo: \(error.localizedDescription)"
        }
    }

    // MARK: - Categorización con IA local (Apple Intelligence)

    var aiAvailabilityStatus: AppleIntelligenceStatus {
        SmartCategorizer.appleIntelligenceStatus
    }

    var isAppleIntelligenceAvailable: Bool {
        aiAvailabilityStatus.isAvailable
    }

    var aiAvailabilityLabel: String {
        aiAvailabilityStatus.label
    }

    var aiAvailabilitySystemImage: String {
        aiAvailabilityStatus.systemImage
    }

    func isAICategorizationEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: AppStorageKeys.enableAICategorization) as? Bool
            ?? SmartCategorizer.defaultAIEnabled
    }

    func setAICategorizationEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: AppStorageKeys.enableAICategorization)
    }

    /// Recategoriza todos los movimientos sin categoría (`.other`) que no tengan categoría manual.
    @discardableResult
    func recategorizeUncategorized(context: ModelContext, enableAI: Bool) async -> Int {
        errorMessage = nil
        do {
            let rules = try context.fetch(FetchDescriptor<CategoryRule>())
            let transactions = try context.fetch(FetchDescriptor<Transaction>())
            let pending = SmartCategorizer.uncategorizedCount(in: transactions)
            guard pending > 0 else {
                infoMessage = "No hay movimientos sin categoría."
                return 0
            }
            let changed = try await SmartCategorizer.recategorizeUncategorized(
                transactions: transactions,
                rules: rules,
                context: context,
                enableAI: enableAI
            )
            infoMessage = changed == 0
                ? "No se pudo asignar categoría a los \(pending) movimientos sin categoría."
                : "Se recategorizaron \(changed) de \(pending) movimientos sin categoría."
            return changed
        } catch {
            errorMessage = "No se pudieron recategorizar los movimientos: \(error.localizedDescription)"
            return 0
        }
    }

    // MARK: - Reglas de categorización

    func beginAddingRule() {
        editingRuleID = nil
        ruleKeyword = ""
        ruleCategory = .other
        ruleMinText = ""
        ruleMaxText = ""
        rulePriorityText = "150"
        ruleErrorMessage = nil
        isPresentingRuleEditor = true
    }

    func beginEditingRule(_ rule: CategoryRule) {
        editingRuleID = rule.id
        ruleKeyword = rule.keyword
        ruleCategory = rule.category
        ruleMinText = rule.minAmount.map(HuchaFormat.plainDecimalString) ?? ""
        ruleMaxText = rule.maxAmount.map(HuchaFormat.plainDecimalString) ?? ""
        rulePriorityText = String(rule.priority)
        ruleErrorMessage = nil
        isPresentingRuleEditor = true
    }

    func cancelRuleEditor() {
        isPresentingRuleEditor = false
        editingRuleID = nil
        ruleErrorMessage = nil
    }

    @discardableResult
    func saveRule(rules: [CategoryRule], context: ModelContext, now: Date = .now) -> Bool {
        ruleErrorMessage = nil
        let keyword = ruleKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard keyword.count >= 2 else {
            ruleErrorMessage = "La palabra clave debe tener al menos 2 caracteres."
            return false
        }
        let normalized = keyword.foldedForMatching
        guard !normalized.isEmpty else {
            ruleErrorMessage = "La palabra clave no es válida."
            return false
        }
        if let duplicate = rules.first(where: { $0.normalizedKeyword == normalized && $0.id != editingRuleID }) {
            ruleErrorMessage = "Ya existe una regla con «\(duplicate.keyword)»."
            return false
        }

        let minAmount: Decimal?
        if ruleMinText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            minAmount = nil
        } else if let parsed = DecimalInput.parse(ruleMinText), parsed >= 0 {
            minAmount = parsed.roundedMoney()
        } else {
            ruleErrorMessage = "El importe mínimo no es válido."
            return false
        }

        let maxAmount: Decimal?
        if ruleMaxText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            maxAmount = nil
        } else if let parsed = DecimalInput.parse(ruleMaxText), parsed >= 0 {
            maxAmount = parsed.roundedMoney()
        } else {
            ruleErrorMessage = "El importe máximo no es válido."
            return false
        }

        if let minAmount, let maxAmount, minAmount > maxAmount {
            ruleErrorMessage = "El importe mínimo no puede superar al máximo."
            return false
        }

        let priority = min(10_000, max(0, Int(rulePriorityText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 150))

        if let editingRuleID, let existing = rules.first(where: { $0.id == editingRuleID }) {
            existing.keyword = keyword
            existing.category = ruleCategory
            existing.minAmount = minAmount
            existing.maxAmount = maxAmount
            existing.priority = priority
            existing.isUserCreated = true
        } else {
            context.insert(
                CategoryRule(
                    keyword: keyword,
                    category: ruleCategory,
                    priority: priority,
                    isUserCreated: true,
                    minAmount: minAmount,
                    maxAmount: maxAmount,
                    createdAt: now
                )
            )
        }

        do {
            try context.save()
            isPresentingRuleEditor = false
            editingRuleID = nil
            ruleErrorMessage = nil
            return true
        } catch {
            ruleErrorMessage = "No se pudo guardar la regla: \(error.localizedDescription)"
            return false
        }
    }

    func deleteRule(_ rule: CategoryRule, context: ModelContext) {
        context.delete(rule)
        do {
            try context.save()
        } catch {
            errorMessage = "No se pudo eliminar la regla: \(error.localizedDescription)"
        }
    }

    /// Borra todas las reglas y vuelve a insertar las predeterminadas.
    func restoreDefaultRules(context: ModelContext) {
        errorMessage = nil
        do {
            for rule in try context.fetch(FetchDescriptor<CategoryRule>()) {
                context.delete(rule)
            }
            try context.save()
            try CategorizationEngine.ensureDefaultRules(in: context)
            infoMessage = "Reglas predeterminadas restauradas. Los movimientos con categoría manual se mantienen."
        } catch {
            errorMessage = "No se pudieron restaurar las reglas: \(error.localizedDescription)"
        }
    }

    /// Reaplica las reglas actuales a los movimientos sin categoría manual.
    @discardableResult
    func reapplyRules(context: ModelContext) -> Int {
        errorMessage = nil
        do {
            let rules = try context.fetch(FetchDescriptor<CategoryRule>())
            let transactions = try context.fetch(FetchDescriptor<Transaction>())
            var changed = 0
            for transaction in transactions where !transaction.isManualCategory {
                if CategorizationEngine.apply(to: transaction, rules: rules) {
                    changed += 1
                }
            }
            try context.save()
            infoMessage = changed == 0
                ? "Las reglas ya estaban aplicadas."
                : "Se recategorizaron \(changed) \(changed == 1 ? "movimiento" : "movimientos")."
            return changed
        } catch {
            errorMessage = "No se pudieron aplicar las reglas: \(error.localizedDescription)"
            return 0
        }
    }

    func clearMessages() {
        errorMessage = nil
        infoMessage = nil
    }
}
