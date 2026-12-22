import Foundation
import SwiftData

/// Carga datos realistas españoles para probar toda la app en Simulator sin credenciales bancarias.
/// Los datos son 100 % locales y se eliminan con "Borrar datos demo".
@MainActor
enum DemoDataSeeder {
    static let monthsOfHistory = 14

    private static func d(_ value: String) -> Decimal {
        Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) ?? .zero
    }

    static func hasDemoConnections(in context: ModelContext) -> Bool {
        let connections = (try? context.fetch(FetchDescriptor<BankConnection>())) ?? []
        return connections.contains { $0.isDemo }
    }

    // MARK: - Activación / limpieza

    /// Borra los datos existentes y carga el conjunto demo completo.
    static func activateDemo(context: ModelContext, now: Date = .now, calendar: Calendar = .current) throws {
        try wipeAllData(context: context)
        try CategorizationEngine.ensureDefaultRules(in: context)
        try seed(context: context, now: now, calendar: calendar)
    }

    /// Elimina solo los datos de demostración (conexiones, préstamos, presupuestos y suscripciones demo).
    static func clearDemoData(context: ModelContext) throws {
        let transactions = try context.fetch(FetchDescriptor<Transaction>())
        for transaction in transactions where transaction.account?.isDemo == true {
            context.delete(transaction)
        }
        let accounts = try context.fetch(FetchDescriptor<BankAccount>())
        for account in accounts where account.isDemo {
            context.delete(account)
        }
        let connections = try context.fetch(FetchDescriptor<BankConnection>())
        for connection in connections where connection.isDemo {
            context.delete(connection)
        }
        let loans = try context.fetch(FetchDescriptor<Loan>())
        for loan in loans where loan.isDemo {
            context.delete(loan)
        }
        let subscriptions = try context.fetch(FetchDescriptor<SubscriptionItem>())
        for item in subscriptions { context.delete(item) }
        let budgets = try context.fetch(FetchDescriptor<Budget>())
        for budget in budgets { context.delete(budget) }
        try context.save()
    }

    private static func wipeAllData(context: ModelContext) throws {
        for transaction in try context.fetch(FetchDescriptor<Transaction>()) {
            context.delete(transaction)
        }
        for account in try context.fetch(FetchDescriptor<BankAccount>()) {
            context.delete(account)
        }
        for connection in try context.fetch(FetchDescriptor<BankConnection>()) {
            context.delete(connection)
        }
        for loan in try context.fetch(FetchDescriptor<Loan>()) {
            context.delete(loan)
        }
        for item in try context.fetch(FetchDescriptor<SubscriptionItem>()) {
            context.delete(item)
        }
        for budget in try context.fetch(FetchDescriptor<Budget>()) {
            context.delete(budget)
        }
        try context.save()
    }

    // MARK: - Semilla

    private static func seed(context: ModelContext, now: Date, calendar: Calendar) throws {
        let rules = try context.fetch(FetchDescriptor<CategoryRule>())
        var allTransactions: [Transaction] = []
        var allAccounts: [BankAccount] = []

        // MARK: Conexiones (3 bancos españoles, consentimientos con distintas caducidades)

        let bbva = BankConnection(
            aspspName: "BBVA",
            sessionId: "demo-bbva",
            authorizedAt: calendar.date(byAdding: .day, value: -60, to: now) ?? now,
            consentValidUntil: calendar.date(byAdding: .day, value: 75, to: now) ?? now,
            lastSyncedAt: now,
            isDemo: true
        )
        let caixa = BankConnection(
            aspspName: "CaixaBank",
            sessionId: "demo-caixabank",
            authorizedAt: calendar.date(byAdding: .day, value: -40, to: now) ?? now,
            consentValidUntil: calendar.date(byAdding: .day, value: 140, to: now) ?? now,
            lastSyncedAt: now,
            isDemo: true
        )
        let ing = BankConnection(
            aspspName: "ING",
            sessionId: "demo-ing",
            authorizedAt: calendar.date(byAdding: .day, value: -82, to: now) ?? now,
            // Caduca pronto para mostrar el aviso visual de reautorización.
            consentValidUntil: calendar.date(byAdding: .day, value: 8, to: now) ?? now,
            lastSyncedAt: now,
            isDemo: true
        )
        context.insert(bbva)
        context.insert(caixa)
        context.insert(ing)

        func makeAccount(
            connection: BankConnection,
            name: String,
            product: String?,
            iban: String?,
            type: String,
            balance: String,
            available: String? = nil
        ) -> BankAccount {
            let account = BankAccount(
                externalUID: "demo-\(connection.aspspName.lowercased())-\(name.foldedForMatching.replacingOccurrences(of: " ", with: "-"))",
                iban: iban,
                name: name,
                product: product,
                currencyCode: "EUR",
                cashAccountTypeRaw: type,
                balance: d(balance),
                availableBalance: available.map(d),
                balanceUpdatedAt: now,
                isDemo: true,
                createdAt: calendar.date(byAdding: .month, value: -18, to: now) ?? now
            )
            context.insert(account)
            account.connection = connection
            allAccounts.append(account)
            return account
        }

        // BBVA
        let bbvaNomina = makeAccount(
            connection: bbva,
            name: "Cuenta Nómina BBVA",
            product: "Cuenta Nómina",
            iban: "ES66 0182 1234 5602 0123 4567",
            type: "CACC",
            balance: "3482.50",
            available: "3482.50"
        )
        let bbvaAhorro = makeAccount(
            connection: bbva,
            name: "Cuenta Ahorro BBVA",
            product: "Cuenta Ahorro",
            iban: "ES66 0182 5678 5602 0123 4568",
            type: "SVGS",
            balance: "8500.00"
        )

        // CaixaBank
        let caixaCorriente = makeAccount(
            connection: caixa,
            name: "Cuenta Corriente CaixaBank",
            product: "Cuenta Corriente",
            iban: "ES79 2100 0418 4502 0001 2345",
            type: "CACC",
            balance: "1240.30",
            available: "1240.30"
        )
        let caixaTarjeta = makeAccount(
            connection: caixa,
            name: "Tarjeta Visa Oro",
            product: "Visa Oro",
            iban: nil,
            type: "CARD",
            balance: "-640.20"
        )

        // ING
        _ = makeAccount(
            connection: ing,
            name: "Cuenta Nómina ING",
            product: "Cuenta Nómina",
            iban: "ES12 1465 0100 9100 0012 3456",
            type: "CACC",
            balance: "1875.45",
            available: "1875.45"
        )
        let ingNaranja = makeAccount(
            connection: ing,
            name: "Cuenta Naranja ING",
            product: "Cuenta Naranja",
            iban: "ES12 1465 0200 9300 0012 3457",
            type: "SVGS",
            balance: "2100.00"
        )
        let ingPrestamo = makeAccount(
            connection: ing,
            name: "Préstamo Personal ING",
            product: "Préstamo Personal",
            iban: nil,
            type: "LOAN",
            balance: "-4200.00"
        )

        // MARK: Movimientos

        func date(monthsAgo: Int, day: Int, hour: Int = 10) -> Date? {
            guard let base = calendar.date(byAdding: .month, value: -monthsAgo, to: now) else { return nil }
            var components = calendar.dateComponents([.year, .month], from: base)
            let maxDay = calendar.range(of: .day, in: .month, for: base)?.count ?? 28
            components.day = min(max(1, day), maxDay)
            components.hour = hour
            components.minute = 0
            components.second = 0
            return calendar.date(from: components)
        }

        @discardableResult
        func add(
            _ account: BankAccount,
            monthsAgo: Int,
            day: Int,
            amount: Decimal,
            merchant: String,
            concept: String,
            key: String,
            hour: Int = 10
        ) -> Transaction? {
            guard let bookingDate = date(monthsAgo: monthsAgo, day: day, hour: hour), bookingDate <= now else {
                return nil
            }
            let roundedAmount = amount.roundedMoney()
            let category = CategorizationEngine.categorize(
                merchant: merchant,
                concept: concept,
                amount: roundedAmount,
                rules: rules
            )
            let transaction = Transaction(
                externalId: "demo-\(key)-\(monthsAgo)",
                bookingDate: bookingDate,
                valueDate: bookingDate,
                amount: roundedAmount,
                currencyCode: "EUR",
                creditorName: roundedAmount < 0 ? merchant : nil,
                debtorName: roundedAmount > 0 ? merchant : nil,
                remittance: concept,
                merchantName: merchant,
                category: category,
                statusRaw: "BOOK",
                importedAt: now
            )
            context.insert(transaction)
            transaction.account = account
            allTransactions.append(transaction)
            return transaction
        }

        for monthsAgo in 0..<monthsOfHistory {
            let variation = Decimal(monthsAgo % 3)
            let variation4 = Decimal(monthsAgo % 4)
            let smallVariation = variation * d("1.20")

            // Ingresos
            add(bbvaNomina, monthsAgo: monthsAgo, day: 25, amount: d("2350.00"), merchant: "Nómina BBVA", concept: "Transferencia nómina mensual", key: "nomina")

            // Hipoteca y préstamo personal (cuotas bancarias)
            add(caixaCorriente, monthsAgo: monthsAgo, day: 1, amount: -d("812.45"), merchant: "CaixaBank", concept: "Recibo hipoteca vivienda CaixaBank", key: "hipoteca")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 5, amount: -d("245.60"), merchant: "BBVA", concept: "Recibo préstamo personal BBVA", key: "prestamo-coche")

            // Traspasos internos entre cuentas propias (se detectan y excluyen de ingresos/gastos)
            add(bbvaNomina, monthsAgo: monthsAgo, day: 1, amount: -d("500.00"), merchant: "Cuenta Ahorro BBVA", concept: "Transferencia a Cuenta Ahorro BBVA", key: "traspaso-ahorro-out", hour: 9)
            add(bbvaAhorro, monthsAgo: monthsAgo, day: 1, amount: d("500.00"), merchant: "Cuenta Nómina BBVA", concept: "Transferencia desde Cuenta Nómina BBVA", key: "traspaso-ahorro-in", hour: 9)
            add(bbvaNomina, monthsAgo: monthsAgo, day: 2, amount: -d("300.00"), merchant: "Cuenta Naranja ING", concept: "Traspaso a Cuenta Naranja ING", key: "traspaso-naranja-out", hour: 9)
            add(ingNaranja, monthsAgo: monthsAgo, day: 2, amount: d("300.00"), merchant: "BBVA", concept: "Traspaso desde BBVA", key: "traspaso-naranja-in", hour: 9)

            // Suscripciones mensuales y anual
            add(caixaCorriente, monthsAgo: monthsAgo, day: 5, amount: -d("12.99"), merchant: "Netflix", concept: "NETFLIX.COM", key: "netflix")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 12, amount: -d("10.99"), merchant: "Spotify", concept: "SPOTIFY AB", key: "spotify")
            add(caixaCorriente, monthsAgo: monthsAgo, day: 3, amount: -d("29.90"), merchant: "Basic Fit", concept: "CUOTA BASIC FIT", key: "basic-fit")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 18, amount: -d("2.99"), merchant: "Apple iCloud", concept: "APPLE.COM/BILL ICLOUD+", key: "icloud")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 21, amount: -d("9.99"), merchant: "HBO Max", concept: "HBO MAX SPAIN", key: "hbo-max")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 14, amount: -d("11.99"), merchant: "OVHcloud", concept: "OVHCLOUD VPS", key: "ovhcloud")
            if monthsAgo == 13 || monthsAgo == 1 {
                add(caixaCorriente, monthsAgo: monthsAgo, day: 8, amount: -d("49.90"), merchant: "Amazon Prime", concept: "AMAZON PRIME ANUAL", key: "amazon-prime")
            }

            // Suministros
            add(caixaCorriente, monthsAgo: monthsAgo, day: 6, amount: -(d("64.20") + smallVariation), merchant: "Iberdrola", concept: "Recibo luz Iberdrola", key: "iberdrola")
            add(caixaCorriente, monthsAgo: monthsAgo, day: 10, amount: -d("24.15"), merchant: "Canal de Isabel II", concept: "Recibo agua Canal de Isabel II", key: "agua")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 15, amount: -(d("49.90") + variation * d("0.45")), merchant: "Movistar", concept: "Fibra y móvil Movistar", key: "movistar")

            // Supermercado
            add(bbvaNomina, monthsAgo: monthsAgo, day: 4, amount: -(d("58.40") + smallVariation), merchant: "Mercadona", concept: "Compra semanal Mercadona", key: "mercadona-1")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 11, amount: -(d("41.75") + smallVariation), merchant: "Mercadona", concept: "Compra semanal Mercadona", key: "mercadona-2")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 19, amount: -(d("76.90") + smallVariation), merchant: "Mercadona", concept: "Compra semanal Mercadona", key: "mercadona-3")
            add(caixaCorriente, monthsAgo: monthsAgo, day: 8, amount: -(d("39.60") + smallVariation), merchant: "Carrefour", concept: "Compra Carrefour", key: "carrefour")
            add(caixaCorriente, monthsAgo: monthsAgo, day: 21, amount: -(d("76.90") + smallVariation), merchant: "Mercadona", concept: "Compra semanal Mercadona", key: "mercadona-4")

            // Restaurantes y ocio
            add(bbvaNomina, monthsAgo: monthsAgo, day: 7, amount: -(d("18.90") + variation * d("0.60")), merchant: "Glovo", concept: "Pedido Glovo", key: "glovo")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 14, amount: -(d("42.50") + smallVariation), merchant: "Restaurante El Puerto", concept: "Cena Restaurante El Puerto", key: "restaurante")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 21, amount: -d("4.20"), merchant: "Cafetería Central", concept: "Café con leche", key: "cafeteria")
            if monthsAgo % 3 == 0 {
                add(caixaCorriente, monthsAgo: monthsAgo, day: 27, amount: -d("9.50"), merchant: "Cinesa", concept: "Entrada de cine", key: "cine")
            }

            // Transporte
            add(bbvaNomina, monthsAgo: monthsAgo, day: 9, amount: -(d("52.30") + variation * d("2.10")), merchant: "Repsol", concept: "Gasolina Repsol", key: "repsol")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 16, amount: -d("31.70"), merchant: "Renfe", concept: "Billete Renfe Cercanías", key: "renfe")
            add(bbvaNomina, monthsAgo: monthsAgo, day: 20, amount: -(d("8.50") + variation * d("0.20")), merchant: "Metro de Madrid", concept: "Recarga abono transporte", key: "metro")

            // Compras (irregulares para no confundirlas con suscripciones)
            if monthsAgo % 2 == 0 {
                add(caixaCorriente, monthsAgo: monthsAgo, day: 17, amount: -(d("59.90") + variation4 * d("4.15")), merchant: "Zara", concept: "Compra Zara", key: "zara")
            }
            if monthsAgo % 3 == 1 {
                add(bbvaNomina, monthsAgo: monthsAgo, day: 23, amount: -(d("74.25") + variation4 * d("6.30")), merchant: "El Corte Inglés", concept: "Compra El Corte Inglés", key: "eci")
            }
            if monthsAgo % 4 == 2 {
                add(caixaCorriente, monthsAgo: monthsAgo, day: 26, amount: -(d("19.99") + variation4 * d("7.40")), merchant: "Amazon", concept: "Pedido Amazon", key: "amazon")
            }

            // Salud (importes muy variables)
            add(bbvaNomina, monthsAgo: monthsAgo, day: 13, amount: -(d("9.50") + variation4 * d("4.30")), merchant: "Farmacia", concept: "Farmacia del barrio", key: "farmacia")

            // Bizum a un amigo (gasto real, no traspaso interno)
            add(bbvaNomina, monthsAgo: monthsAgo, day: 24, amount: -d("25.00"), merchant: "Luis", concept: "Bizum a Luis", key: "bizum-luis")

            // Tarjeta de crédito: compras variadas + liquidación mensual (traspaso interno hacia la propia tarjeta)
            add(caixaTarjeta, monthsAgo: monthsAgo, day: 9, amount: -(d("32.50") + variation * d("3.75")), merchant: "Restaurante El Puerto", concept: "Cena con tarjeta", key: "tarjeta-restaurante")
            if monthsAgo % 2 == 0 {
                add(caixaTarjeta, monthsAgo: monthsAgo, day: 18, amount: -(d("45.90") + variation4 * d("5.40")), merchant: "Zara", concept: "Compra Zara tarjeta", key: "tarjeta-zara")
            }
            add(caixaCorriente, monthsAgo: monthsAgo, day: 28, amount: -d("640.20"), merchant: "CaixaBank", concept: "Recibo Tarjeta Visa Oro", key: "tarjeta-liquidacion-out")
            add(caixaTarjeta, monthsAgo: monthsAgo, day: 28, amount: d("640.20"), merchant: "CaixaBank", concept: "Abono liquidación tarjeta", key: "tarjeta-liquidacion-in")
        }

        // MARK: Presupuestos mensuales

        let budgetSeeds: [(TransactionCategory, String)] = [
            (.groceries, "450.00"),
            (.dining, "180.00"),
            (.transport, "150.00"),
            (.shopping, "200.00"),
            (.subscriptions, "60.00"),
            (.housing, "900.00"),
            (.leisure, "120.00")
        ]
        for (category, limit) in budgetSeeds {
            let budget = Budget(category: category, monthlyLimit: d(limit), createdAt: now, updatedAt: now)
            context.insert(budget)
        }

        // MARK: Préstamos manuales (vinculados a cuotas bancarias)

        let hipotecaStart = date(monthsAgo: 2, day: 1) ?? now
        let hipotecaEnd = calendar.date(from: DateComponents(year: 2049, month: 6, day: 1, hour: 10)) ?? now
        let hipoteca = Loan(
            name: "Hipoteca Vivienda",
            lender: "CaixaBank",
            initialPrincipal: d("185000.00"),
            outstandingPrincipal: d("143490.00"),
            monthlyPayment: d("812.45"),
            annualInterestRate: 2.15,
            startDate: hipotecaStart,
            endDate: hipotecaEnd,
            isAutoLinked: false,
            isDemo: true,
            createdAt: now,
            updatedAt: now
        )
        context.insert(hipoteca)

        let cocheStart = date(monthsAgo: 2, day: 5) ?? now
        let cocheEnd = calendar.date(byAdding: .month, value: 36, to: cocheStart) ?? now
        let coche = Loan(
            name: "Préstamo Coche",
            lender: "BBVA",
            initialPrincipal: d("9200.00"),
            outstandingPrincipal: d("8200.00"),
            monthlyPayment: d("245.60"),
            annualInterestRate: 7.5,
            startDate: cocheStart,
            endDate: cocheEnd,
            isAutoLinked: false,
            isDemo: true,
            createdAt: now,
            updatedAt: now
        )
        context.insert(coche)

        // Aseguramos que las cuentas con tipo LOAN/CARD tengan su préstamo automático.
        _ = ingPrestamo // cuenta de préstamo PSD2 (se convierte en Loan automático abajo)

        // MARK: Post-procesado demo

        InternalTransferDetector.recompute(transactions: allTransactions, calendar: calendar)

        LoanPaymentLinker.autoLink(for: hipoteca, among: allTransactions, now: now, calendar: calendar)
        LoanPaymentLinker.autoLink(for: coche, among: allTransactions, now: now, calendar: calendar)

        _ = LoanAutoSync.sync(
            accounts: allAccounts,
            existingLoans: [hipoteca, coche],
            context: context,
            referenceDate: now
        )

        try SubscriptionDetector.sync(
            transactions: allTransactions,
            existing: [],
            context: context,
            referenceDate: now,
            calendar: calendar
        )

        try context.save()
    }
}
