import SwiftData
import SwiftUI

/// Inicio: liquidez total con ojo discreto, balance del mes, avisos, mazo Wallet de bancos,
/// pills de filtro por banco y movimientos recientes.
struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \BankConnection.aspspName) private var connections: [BankConnection]
    @Query private var transactions: [Transaction]
    @Query private var subscriptions: [SubscriptionItem]
    @Query private var loans: [Loan]

    @Binding var selectedTab: AppTab
    @Binding var isShowingSettings: Bool

    @State private var viewModel = HomeViewModel()
    @State private var actionErrorMessage: String?
    @State private var showCustomAliasEditor = false
    @State private var aliasEditorAccount: BankAccount?
    @State private var aliasEditorCustomAlias: String = ""

    private var isDiscreet: Bool { appState.isDiscreetMode }
    private var activeConnections: [BankConnection] { viewModel.activeConnections(connections) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    liquidityHeader

                    if let actionErrorMessage {
                        MessageBanner(text: actionErrorMessage, style: .error)
                    }

                    if activeConnections.isEmpty {
                        emptyStateCard
                    } else {
                        monthBalanceCard
                        alertsSection
                        upcomingBillsSection
                        walletSection
                        bankPills
                        recentSection
                    }

                    loansQuickSummary
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
            .background(Color.huchaBackground)
            .navigationTitle("Inicio")
            .settingsToolbar(isShowingSettings: $isShowingSettings)
            .refreshable {
                await syncNow()
            }
            .onAppear {
                viewModel.reconcileSelection(with: connections)
            }
            .onChange(of: connections.map(\.id)) { _, _ in
                viewModel.reconcileSelection(with: connections)
            }
            .sheet(isPresented: $showCustomAliasEditor, content: {
                customAliasEditor
            })
        }
    }

    // MARK: - Cabecera de liquidez

    private var liquidityHeader: some View {
        let accounts = activeConnections.flatMap(\.accounts)
        let liquidity = FinancialAnalytics.liquidity(of: accounts)
        let liabilities = FinancialAnalytics.liabilities(of: accounts)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text("Liquidez total disponible")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        appState.isDiscreetMode.toggle()
                    }
                } label: {
                    Image(systemName: isDiscreet ? "eye.slash.fill" : "eye.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.huchaAccent)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.huchaAccent.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isDiscreet ? "Mostrar cifras" : "Ocultar cifras")
                .accessibilityValue(isDiscreet ? "Cifras ocultas" : "Cifras visibles")
            }

            Text(HuchaFormat.currency(liquidity, masked: isDiscreet))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .accessibilityLabel(isDiscreet ? "Liquidez oculta" : "Liquidez total disponible: \(HuchaFormat.currency(liquidity))")

            HStack(spacing: 14) {
                Label("\(activeConnections.count) \(activeConnections.count == 1 ? "banco" : "bancos")", systemImage: "building.columns.fill")
                if liabilities > 0 {
                    Label("Deudas aparte: \(HuchaFormat.currency(liabilities, masked: isDiscreet))", systemImage: "creditcard.fill")
                        .monospacedDigit()
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .huchaCard(padding: 18)
    }

    // MARK: - Balance del mes

    private var monthBalanceCard: some View {
        let summary = FinancialAnalytics.monthSummary(transactions: transactions, month: .now)
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Balance de \(HuchaFormat.monthYear(.now))",
                subtitle: "Sin contar traspasos internos entre tus propias cuentas"
            )
            HStack(spacing: 8) {
                monthMetric(
                    title: "Ingresos",
                    symbol: "arrow.down.left.circle.fill",
                    tint: .huchaIncome,
                    amount: summary.income,
                    masked: isDiscreet
                )
                monthMetric(
                    title: "Gastos",
                    symbol: "arrow.up.right.circle.fill",
                    tint: .huchaExpense,
                    amount: summary.expenses,
                    masked: isDiscreet
                )
                monthMetric(
                    title: "Ahorro neto",
                    symbol: summary.net >= 0 ? "plus.circle.fill" : "minus.circle.fill",
                    tint: summary.net >= 0 ? .huchaAccent : .huchaWarning,
                    amount: summary.net,
                    masked: isDiscreet,
                    showSign: true
                )
            }
            if summary.income > 0 && !isDiscreet {
                HStack(spacing: 6) {
                    Image(systemName: "chart.bar.fill")
                        .foregroundStyle(Color.huchaAccent)
                    Text("Este mes ahorras el \(HuchaFormat.percent(summary.savingsRate)) de tus ingresos.")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
        }
        .huchaCard()
    }

    private func monthMetric(
        title: String,
        symbol: String,
        tint: Color,
        amount: Decimal,
        masked: Bool,
        showSign: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(HuchaFormat.currency(amount, showSign: showSign, masked: masked))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.huchaTertiarySurface)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - Avisos

    @ViewBuilder
    private var alertsSection: some View {
        let alerts = viewModel.alerts(connections: connections, subscriptions: subscriptions)
        if !alerts.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Avisos", subtitle: "Consentimientos PSD2 y próximos cobros")
                ForEach(alerts) { alert in
                    if alert.kind == .subscriptionSoon {
                        alertRow(alert)
                    } else {
                        Button {
                            isShowingSettings = true
                        } label: {
                            alertRow(alert)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Abre Ajustes para reautorizar el banco")
                    }
                }
            }
            .huchaCard()
        }
    }

    private func alertRow(_ alert: HomeAlert) -> some View {
        let tint: Color = {
            switch alert.kind {
            case .consentExpired: return .huchaExpense
            case .consentExpiring, .subscriptionSoon: return .huchaWarning
            }
        }()
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: alert.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(Circle().fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(alert.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if alert.kind != .subscriptionSoon {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 8)
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: - Próximos recibos

    @ViewBuilder
    private var upcomingBillsSection: some View {
        let bills = viewModel.upcomingBills(from: transactions)
        if !bills.isEmpty {
            let total = viewModel.upcomingBillsTotal(from: transactions)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    SectionHeader(
                        title: "Próximos recibos",
                        subtitle: "\(bills.count) más cercanos · \(HuchaFormat.currency(total, masked: isDiscreet)) previstos en 30 días"
                    )
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(Color.huchaAccent)
                }

                VStack(spacing: 0) {
                    ForEach(Array(bills.enumerated()), id: \.element.id) { index, bill in
                        Button {
                            selectedTab = .commitments
                        } label: {
                            upcomingBillRow(bill)
                        }
                        .buttonStyle(.plain)
                        if index < bills.count - 1 {
                            Divider().padding(.leading, 44)
                        }
                    }
                }
            }
            .huchaCard()
        }
    }

    private func upcomingBillRow(_ bill: UpcomingBill) -> some View {
        HStack(alignment: .center, spacing: 12) {
            BrandLogoView(merchant: bill.merchantName, category: bill.category, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(bill.merchantName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(HuchaFormat.dayMonthYear(bill.expectedDate)) · \(HuchaFormat.upcomingLabel(bill.expectedDate)) · \(bill.cadence.displayName.lowercased())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Text(HuchaFormat.currency(bill.estimatedAmount, masked: isDiscreet))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: - Estado vacío

    private var emptyStateCard: some View {
        VStack(spacing: 16) {
            EmptyStateView(
                systemImage: "building.columns",
                title: "Aún no hay bancos conectados",
                message: "Conecta tu banco en modo solo lectura con Enable Banking o explora Tesorería con datos de ejemplo españoles."
            )
            VStack(spacing: 10) {
                Button {
                    activateDemo()
                } label: {
                    Label("Probar con datos demo", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    isShowingSettings = true
                } label: {
                    Label("Configurar Enable Banking", systemImage: "key.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .huchaCard(padding: 18)
    }

    // MARK: - Mazo Wallet
    
    private var walletSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Tus bancos", subtitle: "Toca una tarjeta para ver sus cuentas")
            VStack(spacing: activeConnections.count > 1 ? -96 : 0) {
                ForEach(Array(activeConnections.enumerated()), id: \.element.id) { index, connection in
                    let expanded = viewModel.isExpanded(connection.id)
                    let isLast = index == activeConnections.count - 1
                    WalletBankCard(
                        connection: connection,
                        isExpanded: expanded,
                        isDiscreet: isDiscreet,
                        onToggle: {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                                viewModel.toggleExpanded(connection.id)
                            }
                        },
                        onShowCustomAlias: { account in
                            aliasEditorAccount = account
                            aliasEditorCustomAlias = account.customAlias ?? ""
                            showCustomAliasEditor = true
                        }
                    )
                    .shadow(color: .black.opacity(index == 0 ? 0.12 : 0.22), radius: 10, x: 0, y: -3)
                    .padding(.bottom, expanded && !isLast ? 108 : 0)
                    .zIndex(Double(index))
                }
            }
        }
    }

    // MARK: - Pills de banco

    private var bankPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                bankPill(title: "Todos", isSelected: viewModel.selectedConnectionID == nil) {
                    withAnimation(.snappy(duration: 0.2)) { viewModel.selectConnection(nil) }
                }
                ForEach(activeConnections) { connection in
                    bankPill(
                        title: connection.aspspName,
                        bankName: connection.aspspName,
                        isSelected: viewModel.selectedConnectionID == connection.id
                    ) {
                        withAnimation(.snappy(duration: 0.2)) { viewModel.selectConnection(connection.id) }
                    }
                }
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 2)
        }
        .scrollClipDisabled()
        .accessibilityLabel("Filtrar movimientos por banco")
    }

    private func bankPill(
        title: String,
        bankName: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let bankName {
                    BankLogoView(bankName: bankName, size: 20)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .lineLimit(1)
            }
            .padding(.leading, bankName == nil ? 14 : 8)
            .padding(.trailing, 14)
            .padding(.vertical, bankName == nil ? 8 : 6)
            .background(
                Capsule().fill(isSelected ? Color.huchaAccent : Color.huchaSurface)
            )
            .overlay(
                Capsule().strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.08), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Movimientos recientes

    private var recentSection: some View {
        let allRecent = viewModel.recentTransactions(
            transactions,
            connections: connections,
            selectedBankID: viewModel.selectedConnectionID
        )
        let visible = viewModel.visibleRecentTransactions(allRecent, selectedBankID: viewModel.selectedConnectionID)
        let selectedName = activeConnections.first(where: { $0.id == viewModel.selectedConnectionID })?.aspspName

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                SectionHeader(
                    title: "Movimientos recientes",
                    subtitle: selectedName.map { "Filtrando por \($0)" } ?? "De todos tus bancos"
                )
                if allRecent.count > HomeViewModel.recentLimit {
                    Button(viewModel.showsAllRecent ? "Ver menos" : "Ver todos") {
                        withAnimation(.snappy(duration: 0.2)) {
                            viewModel.showsAllRecent.toggle()
                        }
                    }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
                }
            }

            if visible.isEmpty {
                EmptyStateView(
                    systemImage: "list.bullet",
                    title: "Sin movimientos",
                    message: selectedName == nil
                        ? "Desliza hacia abajo para sincronizar tus bancos."
                        : "No hay movimientos recientes de \(selectedName ?? "este banco"). Prueba con «Todos»."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, transaction in
                        Button {
                            selectedTab = .movements
                        } label: {
                            TransactionRow(transaction: transaction, isDiscreet: isDiscreet)
                        }
                        .buttonStyle(.plain)
                        if index < visible.count - 1 {
                            Divider().padding(.leading, 50)
                        }
                    }
                    Button {
                        selectedTab = .movements
                    } label: {
                        HStack {
                            Text("Abrir todos los movimientos")
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.huchaAccent)
                        .padding(.top, 10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .huchaCard()
    }

    // MARK: - Resumen de préstamos

    @ViewBuilder
    private var loansQuickSummary: some View {
        let sorted = viewModel.sortedLoans(loans)
        if !sorted.isEmpty {
            let total = viewModel.totalDebt(sorted)
            let activeCount = sorted.filter { !$0.summary.isPaidOff }.count
            let next = viewModel.nextLoanPayment(sorted)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    SectionHeader(title: "Préstamos y deudas", subtitle: "Aparte de tu liquidez diaria")
                    Image(systemName: "building.columns.fill")
                        .foregroundStyle(Color.huchaAccent)
                }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Deuda pendiente")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(HuchaFormat.currency(total, masked: isDiscreet))
                            .font(.title2.weight(.bold))
                            .monospacedDigit()
                    }
                    Spacer()
                    Text("\(activeCount) \(activeCount == 1 ? "activo" : "activos")")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if let next {
                    HStack(alignment: .center, spacing: 8) {
                        if next.loan.lender.isEmpty {
                            Image(systemName: "calendar.badge.clock")
                                .foregroundStyle(Color.huchaWarning)
                        } else {
                            BankLogoView(bankName: next.loan.lender, size: 24)
                        }
                        Text("Próxima cuota: \(next.loan.name) · \(HuchaFormat.upcomingLabel(next.date)) · \(HuchaFormat.currency(next.amount, masked: isDiscreet))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button {
                    selectedTab = .loans
                } label: {
                    HStack {
                        Text("Ver préstamos")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.huchaAccent)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .huchaCard()
        }
    }

    // MARK: - Acciones

    private func syncNow() async {
        actionErrorMessage = nil
        await appState.syncCoordinator.syncAll(context: modelContext, reason: .manual)
        appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
        if let error = appState.syncCoordinator.lastError {
            actionErrorMessage = error
        }
    }

    private func activateDemo() {
        actionErrorMessage = nil
        do {
            try appState.activateDemo(context: modelContext)
        } catch {
            actionErrorMessage = "No se pudieron cargar los datos demo: \(error.localizedDescription)"
        }
    }

    // MARK: - Editor de alias personalizado

    private var customAliasEditor: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Alias personalizado para \(aliasEditorAccount?.displayName ?? "")")
                    .font(.headline)
                Spacer()
            }
            TextField("Ej. Cuenta Nómina, Ahorro", text: $aliasEditorCustomAlias)
                .textFieldStyle(.roundedBorder)
                .frame(height: 44)
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Button("Cancelar") {
                    showCustomAliasEditor = false
                    aliasEditorAccount = nil
                    aliasEditorCustomAlias = ""
                }
                .buttonStyle(.bordered)
                .keyboardType(.default)
                Button("Guardar") {
                    if !aliasEditorCustomAlias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        aliasEditorAccount?.customAlias = aliasEditorCustomAlias
                    } else {
                        aliasEditorAccount?.customAlias = nil
                    }
                    showCustomAliasEditor = false
                    aliasEditorAccount = nil
                    aliasEditorCustomAlias = ""
                    // Force refresh to show the new alias
                    viewModel.reconcileSelection(with: connections)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .background(Color.huchaBackground)
        .cornerRadius(16)
        .padding(32)
    }

}
