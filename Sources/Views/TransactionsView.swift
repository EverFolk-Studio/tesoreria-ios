import SwiftData
import SwiftUI

/// Movimientos: lista unificada con búsqueda, filtros combinables, agrupación por día y detalle con recategorización.
struct TransactionsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\Transaction.bookingDate, order: .reverse)]) private var transactions: [Transaction]
    @Query(sort: \BankAccount.name) private var accounts: [BankAccount]
    @Query(sort: \CategoryRule.priority, order: .reverse) private var rules: [CategoryRule]

    @Binding var isShowingSettings: Bool

    @State private var viewModel = TransactionsViewModel()
    @State private var isShowingFilters = false
    @State private var isRecategorizingUncategorized = false

    private var isDiscreet: Bool { appState.isDiscreetMode }
    private var filtered: [Transaction] { viewModel.filteredTransactions(transactions) }
    private var sections: [TransactionDaySection] { viewModel.groupedByDay(filtered) }
    private var summary: MonthSummary { viewModel.resultSummary(filtered) }

    private var isDetailPresented: Binding<Bool> {
        Binding(
            get: { viewModel.selectedTransaction != nil },
            set: { newValue in
                if !newValue { viewModel.selectedTransaction = nil }
            }
        )
    }

    var body: some View {
        NavigationStack {
            List {
                summarySection

                if sections.isEmpty {
                    emptySection
                } else {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.transactions) { transaction in
                                Button {
                                    viewModel.selectedTransaction = transaction
                                } label: {
                                    TransactionRow(transaction: transaction, isDiscreet: isDiscreet)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Abre el detalle para cambiar la categoría")
                            }
                        } header: {
                            HStack {
                                Text(TransactionsViewModel.dayTitle(for: section.day))
                                Spacer()
                                Text(HuchaFormat.currency(section.total, showSign: true, masked: isDiscreet))
                                    .monospacedDigit()
                            }
                            .font(.footnote.weight(.semibold))
                            .textCase(nil)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.huchaBackground)
            .navigationTitle("Movimientos")
            .searchable(
                text: $viewModel.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Buscar comercio o concepto"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingFilters = true
                    } label: {
                        filterIcon
                    }
                    .accessibilityLabel(viewModel.activeFilterCount > 0 ? "Filtros, \(viewModel.activeFilterCount) activos" : "Filtros")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("Ajustes")
                }
            }
            .sheet(isPresented: $isShowingFilters) {
                TransactionFiltersView(viewModel: viewModel, accounts: accounts)
            }
            .sheet(isPresented: isDetailPresented) {
                if let transaction = viewModel.selectedTransaction {
                    TransactionDetailView(
                        transaction: transaction,
                        viewModel: viewModel,
                        allTransactions: transactions,
                        rules: rules
                    )
                }
            }
            .refreshable {
                await appState.syncCoordinator.syncAll(context: modelContext, reason: .manual)
                appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
            }
        }
    }

    private var filterIcon: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: viewModel.activeFilterCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            if viewModel.activeFilterCount > 0 {
                Text("\(viewModel.activeFilterCount)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(minWidth: 15, minHeight: 15)
                    .background(Circle().fill(Color.huchaAccent))
                    .offset(x: 7, y: -6)
            }
        }
    }

    // MARK: - Resumen del filtro

    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(filtered.count) \(filtered.count == 1 ? "movimiento" : "movimientos")")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if viewModel.hasActiveFilters {
                        Button("Limpiar filtros") {
                            withAnimation { viewModel.resetFilters() }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                    }
                }
                HStack(spacing: 8) {
                    summaryChip(title: "Ingresos", amount: summary.income, tint: .huchaIncome)
                    summaryChip(title: "Gastos", amount: summary.expenses, tint: .huchaExpense)
                }
                if viewModel.activeFilterCount > 0 {
                    Text("Filtros activos: \(viewModel.activeFilterCount). Los traspasos internos no suman en ingresos ni gastos.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Los traspasos internos entre tus cuentas se detectan y no inflan ingresos ni gastos.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                let pending = viewModel.uncategorizedCount(in: transactions)
                Button {
                    Task {
                        isRecategorizingUncategorized = true
                        defer { isRecategorizingUncategorized = false }
                        await viewModel.recategorizeUncategorized(
                            transactions: transactions,
                            rules: rules,
                            context: modelContext,
                            enableAI: appState.enableAICategorization
                        )
                    }
                } label: {
                    Label(
                        isRecategorizingUncategorized
                            ? "Recategorizando…"
                            : "Recategorizar sin categoría" + (pending > 0 ? " (\(pending))" : ""),
                        systemImage: "wand.and.stars"
                    )
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isRecategorizingUncategorized || pending == 0)

                if let error = viewModel.lastErrorMessage {
                    MessageBanner(text: error, style: .error)
                }
                if let info = viewModel.lastInfoMessage {
                    MessageBanner(text: info, style: .info)
                }
            }
            .padding(.vertical, 2)
        }
        .listRowBackground(Color.huchaSurface)
    }

    private func summaryChip(title: String, amount: Decimal, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)
            Text(title)
                .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(HuchaFormat.currency(amount, masked: isDiscreet))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.huchaTertiarySurface)
        )
    }

    // MARK: - Vacío

    private var emptySection: some View {
        Section {
            VStack(spacing: 12) {
                EmptyStateView(
                    systemImage: viewModel.searchText.isEmpty ? "magnifyingglass" : "line.3.horizontal.decrease.circle",
                    title: transactions.isEmpty ? "Todavía no hay movimientos" : "Sin resultados",
                    message: transactions.isEmpty
                        ? "Conecta un banco o activa el Modo Demo desde Ajustes para ver tus movimientos aquí."
                        : "Prueba a cambiar la búsqueda o a quitar algún filtro."
                )
                if viewModel.hasActiveFilters {
                    Button("Quitar todos los filtros") {
                        withAnimation { viewModel.resetFilters() }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
    }
}

// MARK: - Filtros

struct TransactionFiltersView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: TransactionsViewModel
    let accounts: [BankAccount]

    var body: some View {
        NavigationStack {
            Form {
                Section("Tipo de movimiento") {
                    Picker("Tipo", selection: $viewModel.selectedType) {
                        ForEach(TransactionTypeFilter.allCases) { filter in
                            Label(filter.displayName, systemImage: filter.systemImage).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Cuenta") {
                    Picker("Cuenta", selection: $viewModel.selectedAccountID) {
                        Text("Todas las cuentas").tag(UUID?.none)
                        ForEach(accounts) { account in
                            Text(accountLabel(account)).tag(Optional(account.id))
                        }
                    }
                }

                Section("Categoría") {
                    Picker("Categoría", selection: $viewModel.selectedCategory) {
                        Text("Todas las categorías").tag(TransactionCategory?.none)
                        ForEach(TransactionCategory.allCases) { category in
                            Label(category.displayName, systemImage: category.systemImage).tag(Optional(category))
                        }
                    }
                }

                Section {
                    Toggle("Filtrar por rango de fechas", isOn: $viewModel.isDateFilterEnabled.animation())
                    if viewModel.isDateFilterEnabled {
                        DatePicker(
                            "Desde",
                            selection: $viewModel.dateFrom,
                            displayedComponents: .date
                        )
                        DatePicker(
                            "Hasta",
                            selection: $viewModel.dateTo,
                            in: viewModel.dateFrom...,
                            displayedComponents: .date
                        )
                    }
                } header: {
                    Text("Fechas")
                } footer: {
                    Text("El rango incluye el día «Desde» y el día «Hasta» completos.")
                }
                .onChange(of: viewModel.dateFrom) { _, newValue in
                    if viewModel.dateTo < newValue {
                        viewModel.dateTo = newValue
                    }
                }

                Section {
                    Button(role: .destructive) {
                        viewModel.resetFilters()
                    } label: {
                        Label("Limpiar todos los filtros", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(!viewModel.hasActiveFilters)
                }
            }
            .navigationTitle("Filtros")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }

    private func accountLabel(_ account: BankAccount) -> String {
        if let bank = account.connection?.aspspName, !bank.isEmpty {
            return "\(bank) · \(account.displayName)"
        }
        return account.displayName
    }
}

// MARK: - Detalle y recategorización

struct TransactionDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let transaction: Transaction
    let viewModel: TransactionsViewModel
    let allTransactions: [Transaction]
    let rules: [CategoryRule]

    @State private var selectedCategory: TransactionCategory
    @State private var applyToMerchant = false
    @State private var successMessage: String?
    @State private var errorMessage: String?

    // MARK: - Marca / Comercio visible
    @State private var showBrandSheet = false
    @State private var selectedBrand: BrandLogoCatalog.Brand?
    @State private var customAlias: String = ""
    @State private var lastSelectedCategory: TransactionCategory?

    init(
        transaction: Transaction,
        viewModel: TransactionsViewModel,
        allTransactions: [Transaction],
        rules: [CategoryRule]
    ) {
        self.transaction = transaction
        self.viewModel = viewModel
        self.allTransactions = allTransactions
        self.rules = rules
        _selectedCategory = State(initialValue: transaction.category)
        _lastSelectedCategory = State(initialValue: transaction.category)
    }

    private var isDiscreet: Bool { appState.isDiscreetMode }
    private var categoryChanged: Bool { selectedCategory != transaction.category }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    detailsCard
                    categoryEditorCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color.huchaBackground)
            .navigationTitle("Detalle del movimiento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .onChange(of: selectedCategory) { _, newCategory in
                // Si la marca seleccionada no pertenece a la nueva categoría, resetearla
                if let brand = selectedBrand,
                   brand.categoryGroup != newCategory {
                    selectedBrand = nil
                    customAlias = ""
                }
                lastSelectedCategory = newCategory
            }
        }
    }

    // MARK: Cabecera

    private var headerCard: some View {
        VStack(spacing: 10) {
            CategoryBadge(category: transaction.category, isTransfer: transaction.isInternalTransfer, size: 56)
            Text(transaction.displayTitle)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
            Text(HuchaFormat.currency(transaction.amount, currencyCode: transaction.currencyCode, showSign: true, masked: isDiscreet))
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(amountColor)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(HuchaFormat.fullDate(transaction.bookingDate))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .huchaCard(padding: 18)
    }

    private var amountColor: Color {
        if transaction.isInternalTransfer { return .secondary }
        return transaction.amount > 0 ? .huchaIncome : .primary
    }

    // MARK: Datos

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            detailRow(label: "Comercio", value: transaction.merchantName ?? transaction.displayTitle)
            Divider().padding(.vertical, 8)
            detailRow(label: "Concepto", value: transaction.concept)
            Divider().padding(.vertical, 8)
            detailRow(label: "Fecha contable", value: HuchaFormat.fullDate(transaction.bookingDate))
            if let valueDate = transaction.valueDate {
                Divider().padding(.vertical, 8)
                detailRow(label: "Fecha valor", value: HuchaFormat.fullDate(valueDate))
            }
            Divider().padding(.vertical, 8)
            detailRow(label: "Cuenta", value: transaction.account?.displayName ?? "Sin cuenta")
            Divider().padding(.vertical, 8)
            detailRow(label: "Banco", value: transaction.account?.connection?.aspspName ?? "—")
            if let iban = transaction.account?.maskedIBAN {
                Divider().padding(.vertical, 8)
                detailRow(label: "IBAN", value: iban)
            }
            Divider().padding(.vertical, 8)
            detailRow(label: "Categoría actual", value: transaction.category.displayName)
            if transaction.isInternalTransfer {
                Divider().padding(.vertical, 8)
                detailRow(label: "Traspaso interno", value: "Sí · excluido de ingresos y gastos")
            }
            if let loan = transaction.loan {
                Divider().padding(.vertical, 8)
                detailRow(label: "Préstamo vinculado", value: loan.name)
            }
            if let status = transaction.statusRaw, !status.isEmpty {
                Divider().padding(.vertical, 8)
                detailRow(label: "Estado bancario", value: status)
            }
        }
        .huchaCard()
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: 120, alignment: .leading)
            Text(value)
                .font(.footnote.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
        }
    }

    // MARK: Recategorización

    private var categoryEditorCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Categoría", subtitle: "Cambia cómo se clasifica este movimiento")

            HStack(spacing: 12) {
                CategoryBadge(category: selectedCategory, size: 34)
                Picker("Categoría", selection: $selectedCategory) {
                    ForEach(TransactionCategory.allCases) { category in
                        Label(category.displayName, systemImage: category.systemImage).tag(category)
                    }
                }
                .pickerStyle(.menu)
                .tint(.primary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.huchaTertiarySurface)
            )

            Toggle(isOn: $applyToMerchant) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Aplicar siempre a este comercio")
                        .font(.subheadline.weight(.medium))
                    Text("Crea una regla local con «\(CategorizationEngine.merchantKey(for: transaction))» y recategoriza los movimientos pasados de este comercio.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!categoryChanged)
            .opacity(categoryChanged ? 1 : 0.55)

            // MARK: - Marca / Comercio visible
            Section("Marca / Comercio visible") {
                HStack(spacing: 12) {
                    if let brand = selectedBrand {
                        HStack(spacing: 8) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 10))
                                .foregroundColor(.primary)
                            Text(brand.displayName)
                                .font(.subheadline.weight(.medium))
                        }
                        .frame(width: 80, height: 30)
                        .background(Color.secondary.opacity(0.15))
                        .cornerRadius(6)
                    } else {
                        Text("Ninguna marca")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 80, height: 30, alignment: .leading)
                    }
                    Menu("Mostrar") {
                        Button("Personalizado…)") {
                            selectedBrand = nil
                            customAlias = ""
                        }
                        Divider()
                        ForEach(BrandLogoCatalog.brands(for: selectedCategory)) { brand in
                            Button(brand.displayName) {
                                selectedBrand = brand
                                customAlias = ""
                            }
                        }
                        Divider()
                        TextField("Alias personalizado", text: $customAlias)
                            .textFieldStyle(.roundedBorder)
                            .frame(minWidth: 100)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 4)

                Toggle("Aplicar siempre a este TPV / comercio", isOn: $applyToMerchant)
                    .font(.subheadline.weight(.medium))
                Text("Guarda el alias y recategoriza automáticamente todos los movimientos pasados y futuros de este comercio.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)

            if let errorMessage {
                MessageBanner(text: errorMessage, style: .error)
            }
            if let successMessage {
                MessageBanner(text: successMessage, style: .info)
            }

            Button {
                saveCategory()
            } label: {
                Label("Guardar categoría", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!categoryChanged && transaction.isManualCategory && selectedBrand == nil && customAlias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if transaction.isManualCategory {
                Label("Este movimiento tiene categoría manual: las reglas automáticas no lo sobrescriben.", systemImage: "hand.tap.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .huchaCard()
    }

    func saveCategory() {
        errorMessage = nil
        successMessage = nil
        
        let trimmedCustom = customAlias.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedAlias = trimmedCustom.isEmpty ? selectedBrand?.displayName : trimmedCustom

        if let alias = resolvedAlias, !alias.isEmpty {
            var mutableRules = rules
            let success = viewModel.recategorizeMerchantAlias(
                transaction: transaction,
                alias: alias,
                category: selectedCategory,
                allTransactions: allTransactions,
                rules: &mutableRules,
                context: modelContext
            )
            if success {
                successMessage = viewModel.lastInfoMessage ?? "Marca \(alias) guardada."
                selectedBrand = nil
                customAlias = ""
                applyToMerchant = false
            } else {
                errorMessage = viewModel.lastErrorMessage ?? "No se pudo guardar la marca."
            }
        } else {
            let shouldApplyToMerchant = applyToMerchant && categoryChanged
            let success = viewModel.recategorize(
                transaction: transaction,
                category: selectedCategory,
                applyToMerchant: shouldApplyToMerchant,
                allTransactions: allTransactions,
                rules: rules,
                context: modelContext
            )
            if success {
                successMessage = viewModel.lastInfoMessage ?? "Categoría guardada."
                applyToMerchant = false
            } else {
                errorMessage = viewModel.lastErrorMessage ?? "No se pudo guardar la categoría."
            }
        }
    }
}
