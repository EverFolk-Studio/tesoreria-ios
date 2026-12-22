import Charts
import SwiftData
import SwiftUI

/// Compromisos: suscripciones detectadas automáticamente + presupuestos mensuales y gráficos Swift Charts.
struct CommitmentsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \SubscriptionItem.nextChargeDate) private var subscriptions: [SubscriptionItem]
    @Query private var budgets: [Budget]
    @Query(sort: [SortDescriptor(\Transaction.bookingDate, order: .reverse)]) private var transactions: [Transaction]

    @Binding var isShowingSettings: Bool

    @State private var viewModel = CommitmentsViewModel()
    @State private var selectedSubscription: SubscriptionItem?

    private var isDiscreet: Bool { appState.isDiscreetMode }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Sección", selection: $viewModel.selectedSegment.animation(.snappy(duration: 0.2))) {
                        ForEach(CommitmentsViewModel.Segment.allCases) { segment in
                            Label(segment.title, systemImage: segment.systemImage).tag(segment)
                        }
                    }
                    .pickerStyle(.segmented)

                    if let error = viewModel.errorMessage {
                        MessageBanner(text: error, style: .error)
                    }

                    switch viewModel.selectedSegment {
                    case .subscriptions:
                        subscriptionsContent
                    case .bills:
                        billsContent
                    case .budgets:
                        budgetsContent
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
            .background(Color.huchaBackground)
            .navigationTitle("Compromisos")
            .settingsToolbar(isShowingSettings: $isShowingSettings)
            .refreshable {
                await appState.syncCoordinator.syncAll(context: modelContext, reason: .manual)
                appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
            }
            .sheet(isPresented: $viewModel.isPresentingBudgetEditor) {
                BudgetEditorView(viewModel: viewModel, budgets: budgets)
            }
            .sheet(item: $selectedSubscription) { item in
                SubscriptionDetailView(
                    item: item,
                    transactions: transactions,
                    viewModel: viewModel
                )
            }
        }
    }

    // MARK: - Suscripciones

    @ViewBuilder
    private var subscriptionsContent: some View {
        let active = viewModel.activeSubscriptions(subscriptions)
        let dismissed = viewModel.dismissedSubscriptions(subscriptions)
        let monthly = viewModel.monthlyTotal(subscriptions)
        let annual = viewModel.annualTotal(subscriptions)
        let upcomingCount = viewModel.upcomingCount(subscriptions)

        subscriptionsSummaryCard(active: active, monthly: monthly, annual: annual, upcomingCount: upcomingCount)

        if active.isEmpty {
            VStack(spacing: 14) {
                EmptyStateView(
                    systemImage: "arrow.triangle.2.circlepath",
                    title: "Sin suscripciones detectadas",
                    message: "Tesorería detecta cobros recurrentes del mismo comercio: 3 o más cobros mensuales (cada 26–35 días) o 2 anuales (cada 350–380 días) con importes similares. Los recibos de luz, hipoteca o seguros no cuentan."
                )
                Button {
                    rescanSubscriptions()
                } label: {
                    Label("Analizar de nuevo", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
            }
            .huchaCard(padding: 18)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(title: "Tus suscripciones", subtitle: "\(active.count) activas · ordenadas por próximo cobro")
                    Button {
                        rescanSubscriptions()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Analizar suscripciones de nuevo")
                }

                ForEach(active) { item in
                    subscriptionCard(item, isDismissed: false)
                }
            }

            if !dismissed.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            viewModel.showDismissed.toggle()
                        }
                    } label: {
                        HStack {
                            SectionHeader(title: "Descartadas", subtitle: "\(dismissed.count) ocultas")
                            Image(systemName: viewModel.showDismissed ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if viewModel.showDismissed {
                        ForEach(dismissed) { item in
                            subscriptionCard(item, isDismissed: true)
                        }
                    }
                }
                .huchaCard()
            }
        }
    }

    private func subscriptionsSummaryCard(active: [SubscriptionItem], monthly: Decimal, annual: Decimal, upcomingCount: Int) -> some View {
        let next = active.first
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Coste mensual equivalente")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(HuchaFormat.currency(monthly, masked: isDiscreet))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Total anual")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(HuchaFormat.currency(annual, masked: isDiscreet))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                }
            }

            HStack(spacing: 8) {
                statPill(title: "Activas", value: "\(active.count)", symbol: "checkmark.circle.fill", tint: .huchaIncome)
                statPill(
                    title: "Cobros en 7 días",
                    value: "\(upcomingCount)",
                    symbol: "calendar.badge.clock",
                    tint: upcomingCount > 0 ? .huchaWarning : .secondary
                )
            }

            if let next {
                Divider()
                HStack(alignment: .top, spacing: 10) {
                    BrandLogoView(merchant: next.merchantName, category: next.category, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Próximo cobro: \(next.merchantName)")
                            .font(.footnote.weight(.semibold))
                        Text("\(HuchaFormat.upcomingLabel(next.nextChargeDate)) · \(HuchaFormat.currency(next.amount, masked: isDiscreet)) · \(next.cadence.displayName.lowercased())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .huchaCard(padding: 18)
    }

    private func statPill(title: String, value: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.huchaTertiarySurface)
        )
    }

    private func subscriptionCard(_ item: SubscriptionItem, isDismissed: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            BrandLogoView(merchant: item.merchantName, category: item.category, size: 40)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.merchantName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(item.cadence.displayName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.huchaAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.huchaAccent.opacity(0.12)))
                }
                Text("Próximo cobro estimado: \(HuchaFormat.dayMonthYear(item.nextChargeDate)) (\(HuchaFormat.upcomingLabel(item.nextChargeDate).lowercased()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subscriptionSubtitle(item))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                Text(HuchaFormat.currency(item.amount, masked: isDiscreet))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(isDismissed ? .secondary : .primary)
                    .lineLimit(1)
                Text(item.cadence == .monthly
                     ? "\(HuchaFormat.currency(item.amount * 12, masked: isDiscreet)) / año"
                     : "\(HuchaFormat.currency(item.monthlyEquivalent, masked: isDiscreet)) / mes")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Menu {
                    if isDismissed {
                        Button {
                            viewModel.setDismissed(item, dismissed: false, context: modelContext)
                        } label: {
                            Label("Restaurar suscripción", systemImage: "arrow.uturn.backward")
                        }
                    } else {
                        Button(role: .destructive) {
                            viewModel.setDismissed(item, dismissed: true, context: modelContext)
                        } label: {
                            Label("Descartar (no es una suscripción)", systemImage: "eye.slash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 24)
                }
                .accessibilityLabel("Opciones de \(item.merchantName)")
            }
        }
        .padding(.vertical, 4)
        .opacity(isDismissed ? 0.65 : 1)
        .contentShape(Rectangle())
        .onTapGesture { selectedSubscription = item }
        .accessibilityElement(children: .contain)
        .accessibilityHint("Abre el detalle de la suscripción")
    }

    private func subscriptionSubtitle(_ item: SubscriptionItem) -> String {
        var parts: [String] = []
        if item.cadence == .annual {
            parts.append("Anual")
        }
        if let account = item.accountName, !account.isEmpty {
            parts.append(account)
        }
        let last = HuchaFormat.dayMonthYear(item.lastChargeDate)
        parts.append("Último cobro: \(last)")
        return parts.joined(separator: " · ")
    }

    private func rescanSubscriptions() {
        viewModel.refreshSubscriptions(transactions: transactions, existing: subscriptions, context: modelContext)
        appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
    }

    // MARK: - Recibos

    @ViewBuilder
    private var billsContent: some View {
        let bills = viewModel.upcomingBills(from: transactions)
        let total = viewModel.upcomingBillsTotal(bills)
        let dueSoonCount = viewModel.billsDueSoonCount(bills)

        billsSummaryCard(bills: bills, total: total, dueSoonCount: dueSoonCount)

        if bills.isEmpty {
            VStack(spacing: 14) {
                EmptyStateView(
                    systemImage: "calendar.badge.clock",
                    title: "Sin recibos recurrentes detectados",
                    message: "Tesorería detecta recibos de suministros, vivienda, seguros, impuestos o telefonía con 2 o más pagos periódicos: mensuales (25–36 días), bimestrales (55–68 días), trimestrales (82–100 días) o anuales (350–380 días), tolerando variaciones de importe de hasta ±40 %."
                )
            }
            .huchaCard(padding: 18)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(
                    title: "Próximos vencimientos",
                    subtitle: "\(bills.count) \(bills.count == 1 ? "recibo" : "recibos") · ordenados por fecha prevista"
                )
                ForEach(bills) { bill in
                    billCard(bill)
                    if bill.id != bills.last?.id {
                        Divider()
                    }
                }
            }
            .huchaCard()
        }
    }

    private func billsSummaryCard(bills: [UpcomingBill], total: Decimal, dueSoonCount: Int) -> some View {
        let next = bills.first
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Total previsto · próximos 30 días")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(HuchaFormat.currency(total, masked: isDiscreet))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Detectados")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(bills.count)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                }
            }

            HStack(spacing: 8) {
                statPill(title: "Vencen en 30 días", value: "\(dueSoonCount)", symbol: "calendar.badge.clock", tint: dueSoonCount > 0 ? .huchaWarning : .secondary)
                statPill(title: "Recibos activos", value: "\(bills.count)", symbol: "doc.text.fill", tint: .huchaAccent)
            }

            if let next {
                Divider()
                HStack(alignment: .top, spacing: 10) {
                    BrandLogoView(merchant: next.merchantName, category: next.category, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Próximo recibo: \(next.merchantName)")
                            .font(.footnote.weight(.semibold))
                        Text("\(HuchaFormat.dayMonthYear(next.expectedDate)) (\(HuchaFormat.upcomingLabel(next.expectedDate).lowercased())) · \(HuchaFormat.currency(next.estimatedAmount, masked: isDiscreet)) · \(next.cadence.displayName.lowercased())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .huchaCard(padding: 18)
    }

    private func billCard(_ bill: UpcomingBill) -> some View {
        HStack(alignment: .top, spacing: 12) {
            BrandLogoView(merchant: bill.merchantName, category: bill.category, size: 40)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(bill.merchantName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(bill.cadence.displayName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.huchaAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.huchaAccent.opacity(0.12)))
                }
                Text("Próximo vencimiento: \(HuchaFormat.dayMonthYear(bill.expectedDate)) (\(HuchaFormat.upcomingLabel(bill.expectedDate).lowercased()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(billSubtitle(bill))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                Text(HuchaFormat.currency(bill.estimatedAmount, masked: isDiscreet))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                Text("Importe estimado")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func billSubtitle(_ bill: UpcomingBill) -> String {
        var parts: [String] = []
        parts.append("Último pago: \(HuchaFormat.dayMonthYear(bill.lastPaidDate)) · \(HuchaFormat.currency(bill.lastPaidAmount, masked: isDiscreet))")
        if let account = bill.accountName, !account.isEmpty {
            parts.append(account)
        }
        if bill.occurrences > 2 {
            parts.append("\(bill.occurrences) pagos")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Presupuestos

    @ViewBuilder
    private var budgetsContent: some View {
        let progress = viewModel.budgetProgress(budgets: budgets, transactions: transactions)
        let spending = viewModel.spendingByCategory(transactions: transactions)
        let totals = viewModel.monthlyTotals(transactions: transactions, months: 6)

        budgetsSummaryCard(progress: progress)

        budgetListSection(progress: progress)
        categoryChartCard(spending: spending)
        monthlyEvolutionCard(totals: totals)
    }

    private func budgetsSummaryCard(progress: [BudgetProgress]) -> some View {
        let totalBudgeted = viewModel.totalBudgeted(progress)
        let totalSpent = viewModel.totalSpentAgainstBudgets(progress)
        let ratio = totalBudgeted > 0 ? totalSpent.doubleValue / totalBudgeted.doubleValue : 0
        let exceeded = progress.filter { $0.status == .exceeded }.count
        let warning = progress.filter { $0.status == .warning }.count
        let tint: Color = exceeded > 0 ? .huchaExpense : (warning > 0 ? .huchaWarning : .huchaAccent)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                SectionHeader(title: "Presupuestos de \(HuchaFormat.monthYear(.now))", subtitle: "Límites mensuales por categoría")
                Button {
                    viewModel.beginAddingBudget(existingBudgets: budgets)
                } label: {
                    Label("Añadir", systemImage: "plus.circle.fill")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Añadir presupuesto")
            }

            if progress.isEmpty {
                EmptyStateView(
                    systemImage: "chart.pie",
                    title: "Sin presupuestos todavía",
                    message: "Define un límite mensual por categoría (supermercado, restaurantes, ocio…) y Tesorería te avisará al superar el 80 % y el 100 %."
                )
                Button {
                    viewModel.beginAddingBudget(existingBudgets: budgets)
                } label: {
                    Label("Crear mi primer presupuesto", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(HuchaFormat.currency(totalSpent, masked: isDiscreet))
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("de \(HuchaFormat.currency(totalBudgeted, masked: isDiscreet))")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 4)
                        Text(HuchaFormat.percent(ratio))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(tint)
                    }
                    ProgressView(value: min(1, max(0, ratio)))
                        .tint(tint)
                        .scaleEffect(x: 1, y: 1.8, anchor: .center)
                        .padding(.vertical, 4)
                    Text(budgetStatusLine(exceeded: exceeded, warning: warning, remaining: (totalBudgeted - totalSpent).roundedMoney()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .huchaCard(padding: 18)
    }

    private func budgetStatusLine(exceeded: Int, warning: Int, remaining: Decimal) -> String {
        if exceeded > 0 {
            return "\(exceeded) \(exceeded == 1 ? "presupuesto superado" : "presupuestos superados"). Revisa las categorías en rojo."
        }
        if warning > 0 {
            return "\(warning) \(warning == 1 ? "categoría cerca del límite" : "categorías cerca del límite"). Te quedan \(HuchaFormat.currency(remaining, masked: isDiscreet)) por gastar."
        }
        return "Vas bien: te quedan \(HuchaFormat.currency(remaining, masked: isDiscreet)) de presupuesto este mes."
    }

    @ViewBuilder
    private func budgetListSection(progress: [BudgetProgress]) -> some View {
        if !progress.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Detalle por categoría", subtitle: "Aviso al superar el 80 % y el 100 % del límite")
                ForEach(progress) { item in
                    budgetRow(item)
                }
            }
            .huchaCard()
        }
    }

    private func budgetRow(_ item: BudgetProgress) -> some View {
        let tint = statusColor(item.status)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                CategoryBadge(category: item.category, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.category.displayName)
                        .font(.subheadline.weight(.semibold))
                    Text("\(HuchaFormat.currency(item.spent, masked: isDiscreet)) de \(HuchaFormat.currency(item.limit, masked: isDiscreet))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(item.percent) %")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                    if item.status == .exceeded || item.status == .warning {
                        Label(item.status.label, systemImage: item.status == .exceeded ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(tint)
                            .labelStyle(.iconOnly)
                            .help(item.status.label)
                    }
                }
                Menu {
                    Button {
                        viewModel.beginEditingBudget(budget(for: item))
                    } label: {
                        Label("Editar presupuesto", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        viewModel.deleteBudget(budget(for: item), context: modelContext)
                    } label: {
                        Label("Eliminar presupuesto", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 30)
                }
                .accessibilityLabel("Opciones de \(item.category.displayName)")
            }

            ProgressView(value: item.clampedRatio)
                .tint(tint)
                .scaleEffect(x: 1, y: 1.5, anchor: .center)

            if let alert = item.alertText(excessText: HuchaFormat.currency(item.remaining.absoluteValue, masked: isDiscreet)) {
                Label(alert, systemImage: item.status == .exceeded ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(tint)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Te quedan \(HuchaFormat.currency(item.remaining, masked: isDiscreet)) disponibles.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.beginEditingBudget(budget(for: item))
        }
    }

    private func budget(for progress: BudgetProgress) -> Budget {
        budgets.first(where: { $0.id == progress.id })
            ?? Budget(category: progress.category, monthlyLimit: progress.limit)
    }

    private func statusColor(_ status: BudgetStatus) -> Color {
        switch status {
        case .ok: return .huchaIncome
        case .warning: return .huchaWarning
        case .exceeded: return .huchaExpense
        }
    }

    // MARK: - Gráficos

    private func categoryChartCard(spending: [CategorySpend]) -> some View {
        let top = Array(spending.prefix(6))
        let maxValue = top.map { $0.amount.doubleValue }.max() ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Gasto por categoría", subtitle: "Este mes · top \(max(1, top.count)) categorías")
            if isDiscreet {
                chartHiddenPlaceholder(height: 190)
            } else if top.isEmpty {
                chartEmptyPlaceholder(text: "Todavía no hay gastos este mes.")
            } else {
                Chart(top) { item in
                    BarMark(
                        x: .value("Gasto", item.amount.doubleValue),
                        y: .value("Categoría", item.category.displayName)
                    )
                    .foregroundStyle(CategoryPalette.color(for: item.category))
                    .cornerRadius(6)
                    .annotation(position: .trailing, alignment: .leading, spacing: 6) {
                        Text(HuchaFormat.currency(item.amount))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .chartXScale(domain: 0...(max(maxValue * 1.32, 1)))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisValueLabel {
                            if let name = value.as(String.self) {
                                Text(name)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
                .frame(height: CGFloat(top.count) * 34 + 24)
            }
        }
        .huchaCard()
    }

    private func monthlyEvolutionCard(totals: [MonthlyTotal]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Evolución mensual", subtitle: "Ingresos vs. gastos · últimos 6 meses")
            if isDiscreet {
                chartHiddenPlaceholder(height: 220)
            } else if totals.allSatisfy({ $0.income == 0 && $0.expenses == 0 }) {
                chartEmptyPlaceholder(text: "Aún no hay suficientes movimientos para dibujar la evolución.")
            } else {
                Chart {
                    ForEach(totals) { total in
                        BarMark(
                            x: .value("Mes", total.monthStart, unit: .month),
                            y: .value("Importe", total.income.doubleValue)
                        )
                        .foregroundStyle(by: .value("Serie", "Ingresos"))
                        .position(by: .value("Serie", "Ingresos"))
                        .cornerRadius(4)

                        BarMark(
                            x: .value("Mes", total.monthStart, unit: .month),
                            y: .value("Importe", total.expenses.doubleValue)
                        )
                        .foregroundStyle(by: .value("Serie", "Gastos"))
                        .position(by: .value("Serie", "Gastos"))
                        .cornerRadius(4)
                    }
                }
                .chartForegroundStyleScale([
                    "Ingresos": Color.huchaIncome,
                    "Gastos": Color.huchaExpense
                ])
                .chartLegend(position: .bottom, alignment: .leading, spacing: 8)
                .chartXAxis {
                    AxisMarks(values: totals.map(\.monthStart)) { value in
                        AxisValueLabel {
                            if let date = value.as(Date.self) {
                                Text(HuchaFormat.monthShort(date))
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Color.secondary.opacity(0.25))
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(compactEuros(amount))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .frame(height: 220)
            }
        }
        .huchaCard()
    }

    private func chartHiddenPlaceholder(height: CGFloat) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "eye.slash.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.huchaAccent)
            Text("Gráficos ocultos en modo discreto")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text("Toca el ojo en Inicio para mostrar las cifras.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: height)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.huchaTertiarySurface)
        )
    }

    private func chartEmptyPlaceholder(text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 120)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.huchaTertiarySurface)
            )
    }

    private func compactEuros(_ value: Double) -> String {
        if abs(value) >= 1000 {
            let thousands = value / 1000
            let text = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), thousands)
            let trimmed = text.hasSuffix(".0") ? String(text.dropLast(2)) : text
            return "\(trimmed.replacingOccurrences(of: ".", with: ",")) mil €"
        }
        return "\(Int(value.rounded())) €"
    }
}

// MARK: - Detalle de suscripción

/// Sheet de detalle al pulsar una suscripción: cabecera con logo grande de la marca,
/// costes mensual/anual, próximo cobro, cuenta asociada, historial de cobros y acciones.
struct SubscriptionDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let item: SubscriptionItem
    let transactions: [Transaction]
    let viewModel: CommitmentsViewModel

    private var isDiscreet: Bool { appState.isDiscreetMode }
    private var brand: BrandLogoCatalog.Brand? { BrandLogoCatalog.brand(for: item.merchantName) }
    private var displayName: String { brand?.displayName ?? item.merchantName }

    private var tint: Color {
        if let brand { return Color(hex: brand.primaryHex) }
        return CategoryPalette.color(for: item.category)
    }

    /// Cobros del mismo comercio: por clave de comercio de la suscripción o por marca reconocida.
    private var chargeHistory: [Transaction] {
        let merchantKey = item.key.components(separatedBy: "|").first ?? ""
        let itemBrand = brand
        return transactions
            .filter { transaction in
                guard transaction.amount < 0, !transaction.isInternalTransfer else { return false }
                if !merchantKey.isEmpty, CategorizationEngine.merchantKey(for: transaction) == merchantKey {
                    return true
                }
                if let itemBrand, BrandLogoCatalog.brand(for: transaction) == itemBrand {
                    return true
                }
                return false
            }
            .sorted { $0.bookingDate > $1.bookingDate }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    metricsRow
                    detailsCard

                    if let error = viewModel.errorMessage {
                        MessageBanner(text: error, style: .error)
                    }

                    historyCard
                    actionsCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color.huchaBackground)
            .navigationTitle("Detalle de suscripción")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    // MARK: Cabecera

    private var headerCard: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.14))
                    .frame(width: 128, height: 128)
                Circle()
                    .strokeBorder(tint.opacity(0.22), lineWidth: 1)
                    .frame(width: 128, height: 128)
                Group {
                    if let brand {
                        BrandLogoView(brand: brand, size: 92)
                    } else {
                        BrandLogoView(merchant: item.merchantName, category: item.category, size: 92)
                    }
                }
                .shadow(color: tint.opacity(0.30), radius: 14, x: 0, y: 8)
            }
            .padding(.top, 4)

            VStack(spacing: 4) {
                Text(displayName)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                if brand != nil, item.merchantName != displayName {
                    Text(item.merchantName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 6) {
                chip(item.cadence.displayName, tint: .huchaAccent)
                chip(item.category.displayName, tint: CategoryPalette.color(for: item.category))
                if item.isDismissed {
                    chip("Descartada", tint: .huchaWarning)
                } else {
                    chip("Activa", tint: .huchaIncome)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.24), tint.opacity(0.06), Color.huchaSurface],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(tint.opacity(0.18), lineWidth: 0.5)
        )
    }

    private func chip(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(tint.opacity(0.14)))
    }

    // MARK: Costes

    private var metricsRow: some View {
        HStack(spacing: 10) {
            metricTile(
                title: "Coste mensual",
                value: HuchaFormat.currency(item.monthlyEquivalent, masked: isDiscreet),
                caption: item.cadence == .monthly
                    ? "Cobro mensual"
                    : "Equivalente de \(HuchaFormat.currency(item.amount, masked: isDiscreet))/año"
            )
            metricTile(
                title: "Coste anual",
                value: HuchaFormat.currency(item.annualCost, masked: isDiscreet),
                caption: item.cadence == .annual
                    ? "Cobro anual"
                    : "12 × \(HuchaFormat.currency(item.amount, masked: isDiscreet))"
            )
        }
    }

    private func metricTile(title: String, value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.huchaSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.5)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: Datos

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Resumen", subtitle: "Datos detectados automáticamente")
                .padding(.bottom, 10)
            detailRow(label: "Próximo cobro", value: "\(HuchaFormat.dayMonthYear(item.nextChargeDate)) · \(HuchaFormat.upcomingLabel(item.nextChargeDate))")
            Divider().padding(.vertical, 8)
            detailRow(label: "Último cobro", value: HuchaFormat.dayMonthYear(item.lastChargeDate))
            Divider().padding(.vertical, 8)
            detailRow(label: "Importe", value: HuchaFormat.currency(item.amount, masked: isDiscreet))
            Divider().padding(.vertical, 8)
            detailRow(label: "Cadencia", value: item.cadence.displayName)
            Divider().padding(.vertical, 8)
            detailRow(label: "Cuenta asociada", value: accountLabel)
            Divider().padding(.vertical, 8)
            detailRow(label: "Categoría", value: item.category.displayName)
            Divider().padding(.vertical, 8)
            detailRow(label: "Estado", value: item.isDismissed ? "Descartada · no cuenta en los totales" : "Activa · cuenta en los totales")
        }
        .huchaCard()
    }

    private var accountLabel: String {
        guard let account = item.accountName?.trimmingCharacters(in: .whitespacesAndNewlines), !account.isEmpty else {
            return "Sin cuenta asociada"
        }
        return account
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: 118, alignment: .leading)
            Text(value)
                .font(.footnote.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
                .monospacedDigit()
        }
    }

    // MARK: Historial

    private var historyCard: some View {
        let charges = chargeHistory
        let total = charges.reduce(Decimal.zero) { $0 + $1.amount.absoluteValue }.roundedMoney()
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: "Cobros detectados",
                subtitle: charges.isEmpty
                    ? "Sin cobros localizados de este comercio"
                    : "\(charges.count) \(charges.count == 1 ? "cobro" : "cobros") · \(HuchaFormat.currency(total, masked: isDiscreet)) acumulado"
            )

            if charges.isEmpty {
                Text("No hay movimientos de \(displayName) en tus cuentas actuales.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(charges.enumerated()), id: \.element.id) { index, transaction in
                        TransactionRow(transaction: transaction, isDiscreet: isDiscreet)
                        if index < charges.count - 1 {
                            Divider().padding(.leading, 50)
                        }
                    }
                }
            }
        }
        .huchaCard()
    }

    // MARK: Acciones

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: item.isDismissed ? "Suscripción descartada" : "¿No es una suscripción?",
                subtitle: item.isDismissed
                    ? "Reactívala para que vuelva a contar en tus totales."
                    : "Descártala para ocultarla y excluirla de los totales."
            )

            if item.isDismissed {
                Button {
                    viewModel.setDismissed(item, dismissed: false, context: modelContext)
                    appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
                } label: {
                    Label("Reactivar suscripción", systemImage: "arrow.uturn.backward.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Button(role: .destructive) {
                    viewModel.setDismissed(item, dismissed: true, context: modelContext)
                    appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
                } label: {
                    Label("Descartar suscripción", systemImage: "eye.slash.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .huchaCard()
    }
}

// MARK: - Editor de presupuesto

struct BudgetEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var viewModel: CommitmentsViewModel
    let budgets: [Budget]

    private var isEditing: Bool { viewModel.editingBudgetID != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isEditing {
                        LabeledContent("Categoría", value: viewModel.budgetCategory.displayName)
                    } else {
                        Picker("Categoría", selection: $viewModel.budgetCategory) {
                            ForEach(viewModel.categoriesAvailableForNewBudget) { category in
                                Label(category.displayName, systemImage: category.systemImage).tag(category)
                            }
                        }
                    }
                    HStack {
                        Text("Límite mensual")
                        Spacer()
                        TextField("0,00", text: $viewModel.budgetLimitText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 140)
                        Text("€")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(isEditing ? "Editar presupuesto" : "Nuevo presupuesto")
                } footer: {
                    Text("Se compara con el gasto del mes natural en curso (sin traspasos internos). Recibirás un aviso visual al superar el 80 % y el 100 %.")
                }

                if let error = viewModel.errorMessage {
                    Section {
                        MessageBanner(text: error, style: .error)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(isEditing ? "Editar presupuesto" : "Añadir presupuesto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { viewModel.cancelBudgetEditor() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        viewModel.saveBudget(budgets: budgets, context: modelContext)
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
