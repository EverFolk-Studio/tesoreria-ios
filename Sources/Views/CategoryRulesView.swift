import SwiftData
import SwiftUI

/// Lista de reglas locales de categorización (palabra clave + rango de importe opcional).
struct CategoryRulesView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var viewModel: SettingsViewModel

    @Query(sort: [
        SortDescriptor(\CategoryRule.priority, order: .reverse),
        SortDescriptor(\CategoryRule.keyword, order: .forward)
    ]) private var rules: [CategoryRule]

    var body: some View {
        List {
            if let error = viewModel.errorMessage {
                Section {
                    MessageBanner(text: error, style: .error)
                }
                .listRowBackground(Color.clear)
            }
            if let info = viewModel.infoMessage {
                Section {
                    MessageBanner(text: info, style: .info)
                }
                .listRowBackground(Color.clear)
            }

            Section {
                if rules.isEmpty {
                    EmptyStateView(
                        systemImage: "tag",
                        title: "Sin reglas",
                        message: "Añade una regla con una palabra clave (comercio o concepto) y su categoría."
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(rules, id: \.id) { rule in
                        Button {
                            viewModel.clearMessages()
                            viewModel.beginEditingRule(rule)
                        } label: {
                            ruleRow(rule)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                viewModel.deleteRule(rule, context: modelContext)
                            } label: {
                                Label("Eliminar", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("\(rules.count) \(rules.count == 1 ? "regla" : "reglas") · por prioridad")
            } footer: {
                Text("Las reglas se comparan por palabra clave (sin distinguir mayúsculas ni acentos) y rango de importe opcional en valor absoluto. Las creadas al usar «Aplicar siempre a este comercio» tienen prioridad 1000.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.huchaBackground)
        .navigationTitle("Reglas de categorización")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    viewModel.clearMessages()
                    viewModel.beginAddingRule()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Añadir regla")
            }
        }
        .sheet(isPresented: $viewModel.isPresentingRuleEditor) {
            RuleEditorView(viewModel: viewModel, rules: rules)
        }
    }

    private func ruleRow(_ rule: CategoryRule) -> some View {
        HStack(spacing: 12) {
            CategoryBadge(category: rule.category, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text("«\(rule.keyword)»")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(detailText(rule))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Text(rule.isUserCreated ? "Propia" : "Base")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(rule.isUserCreated ? Color.huchaAccent : Color.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill((rule.isUserCreated ? Color.huchaAccent : Color.secondary).opacity(0.12))
                )
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private func detailText(_ rule: CategoryRule) -> String {
        var text = "\(rule.category.displayName) · prioridad \(rule.priority)"
        switch (rule.minAmount, rule.maxAmount) {
        case let (min?, max?):
            text += " · entre \(HuchaFormat.currency(min)) y \(HuchaFormat.currency(max))"
        case let (min?, nil):
            text += " · desde \(HuchaFormat.currency(min))"
        case let (nil, max?):
            text += " · hasta \(HuchaFormat.currency(max))"
        case (nil, nil):
            break
        }
        return text
    }
}

// MARK: - Editor de regla

struct RuleEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var viewModel: SettingsViewModel
    let rules: [CategoryRule]

    private var isEditing: Bool { viewModel.editingRuleID != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Palabra clave o comercio (p. ej., mercadona)", text: $viewModel.ruleKeyword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Categoría", selection: $viewModel.ruleCategory) {
                        ForEach(TransactionCategory.allCases) { category in
                            Label(category.displayName, systemImage: category.systemImage).tag(category)
                        }
                    }
                    HStack {
                        Text("Prioridad")
                        Spacer()
                        TextField("150", text: $viewModel.rulePriorityText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 100)
                    }
                } header: {
                    Text("Condición")
                } footer: {
                    Text("La palabra clave se busca dentro del comercio, el concepto y el nombre del acreedor/deudor. A mayor prioridad, antes se evalúa la regla (0–10000).")
                }

                Section {
                    amountField(title: "Importe mínimo", placeholder: "Sin mínimo", text: $viewModel.ruleMinText)
                    amountField(title: "Importe máximo", placeholder: "Sin máximo", text: $viewModel.ruleMaxText)
                } header: {
                    Text("Rango de importe (opcional)")
                } footer: {
                    Text("El rango se compara con el importe en valor absoluto. Déjalo vacío para aplicar la regla a cualquier importe (por ejemplo, para separar suscripciones de compras del mismo comercio).")
                }

                if let error = viewModel.ruleErrorMessage {
                    Section {
                        MessageBanner(text: error, style: .error)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(isEditing ? "Editar regla" : "Nueva regla")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { viewModel.cancelRuleEditor() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        viewModel.saveRule(rules: rules, context: modelContext)
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func amountField(title: String, placeholder: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 130)
            Text("€")
                .foregroundStyle(.secondary)
        }
    }
}
