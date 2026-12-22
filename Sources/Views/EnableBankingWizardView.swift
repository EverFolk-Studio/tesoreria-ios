import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Asistente guiado de Enable Banking: credenciales en Keychain, duración del consentimiento,
/// catálogo de bancos españoles y conexión mediante `ASWebAuthenticationSession`.
struct EnableBankingWizardView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Bindable var viewModel: SettingsViewModel
    var initialSearch: String = ""

    @State private var isImportingPEM = false

    private var hasKeyLoaded: Bool {
        viewModel.hasPendingPrivateKey || viewModel.hasSavedPrivateKey
    }

    var body: some View {
        NavigationStack {
            Form {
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

                credentialsSection
                consentSection
                catalogSection
                if !viewModel.aspsps.isEmpty {
                    bankListSection
                }
                if viewModel.isConnecting {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Conectando con \(viewModel.connectingASPSPName ?? "el banco")… Autoriza el acceso y vuelve a Tesorería.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Cancelar") {
                                appState.authSessionManager.cancelPendingAuthorization()
                            }
                            .font(.caption.weight(.semibold))
                        }
                    }
                }
            }
            .navigationTitle("Enable Banking")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $viewModel.aspspSearchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Buscar banco (BBVA, Santander…)"
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $isImportingPEM,
                allowedContentTypes: [.data, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handlePEMImport(result)
            }
            .alert(
                "Error al conectar con el banco",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("Entendido", role: .cancel) {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .task {
                if !initialSearch.isEmpty {
                    viewModel.aspspSearchText = initialSearch
                }
                // Si ya hay credenciales, carga el catálogo automáticamente (p. ej. al reautorizar).
                if viewModel.aspsps.isEmpty, viewModel.hasSavedCredentials {
                    await viewModel.loadASPSPs(keychain: appState.keychain)
                }
            }
        }
    }

    // MARK: - 1. Credenciales

    private var credentialsSection: some View {
        Section {
            TextField("Application ID", text: $viewModel.applicationIdInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.footnote.monospaced())

            Button {
                isImportingPEM = true
            } label: {
                HStack(spacing: 10) {
                    Label(keyFileLabel, systemImage: hasKeyLoaded ? "checkmark.shield.fill" : "doc.badge.plus")
                        .foregroundStyle(hasKeyLoaded ? Color.huchaIncome : Color.huchaAccent)
                    Spacer()
                    if hasKeyLoaded {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.huchaIncome)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    viewModel.saveCredentials(keychain: appState.keychain)
                } label: {
                    Label("Guardar credenciales", systemImage: "lock.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Spacer()

                if viewModel.hasSavedCredentials {
                    Button(role: .destructive) {
                        viewModel.removeCredentials(keychain: appState.keychain)
                    } label: {
                        Label("Quitar", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        } header: {
            Text("1 · Credenciales de Enable Banking")
        } footer: {
            Text("Crea una aplicación en enablebanking.com, descarga su clave privada .pem y pega aquí el Application ID. Ambos se guardan cifrados en el Keychain de este iPhone y nunca se envían a ningún servidor propio.")
        }
    }

    private var keyFileLabel: String {
        if let name = viewModel.privateKeyFileName {
            return "\(name) (pendiente de guardar)"
        }
        if viewModel.hasSavedPrivateKey {
            return "Clave privada guardada en Keychain (.pem)"
        }
        return "Importar clave privada (.pem)"
    }

    private func handlePEMImport(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            viewModel.importPrivateKey(from: url)
        } catch {
            viewModel.errorMessage = "No se pudo abrir el archivo: \(error.localizedDescription)"
        }
    }

    // MARK: - 2. Consentimiento

    private var consentSection: some View {
        Section {
            Picker("Duración del consentimiento", selection: $viewModel.consentDays) {
                Text("90 días").tag(90)
                Text("180 días").tag(180)
            }
            Toggle("Abrir login en Safari externo", isOn: $viewModel.useExternalSafariForAuth)
            .pickerStyle(.segmented)
        } header: {
            Text("2 · Consentimiento PSD2")
        } footer: {
            Text("Los bancos españoles suelen permitir 90 días (algunos hasta 180). Tesorería vigila la caducidad y te avisa en Inicio y Ajustes para reautorizar en un toque.")
        }
    }

    // MARK: - 3. Catálogo de bancos

    private var catalogSection: some View {
        Section {
            HStack {
                Button {
                    Task {
                        if viewModel.saveCredentials(keychain: appState.keychain) {
                            await viewModel.loadASPSPs(keychain: appState.keychain)
                        }
                    }
                } label: {
                    Label(viewModel.aspsps.isEmpty ? "Cargar bancos españoles" : "Recargar bancos", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isLoadingASPSPs)

                Spacer()

                if viewModel.isLoadingASPSPs {
                    ProgressView()
                } else if !viewModel.aspsps.isEmpty {
                    Text("\(viewModel.filteredASPSPs.count) de \(viewModel.aspsps.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text("3 · Elige tu banco")
        } footer: {
            Text("Al cargar se guardan tus credenciales y se consulta el catálogo GET /aspsps?country=ES firmando un JWT RS256 en el dispositivo.")
        }
    }

    private var bankListSection: some View {
        Section {
            let searchTrimmed = viewModel.aspspSearchText.trimmingCharacters(in: .whitespacesAndNewlines)

            if !viewModel.aspsps.isEmpty {
                if searchTrimmed.isEmpty {
                    // MARK: - Modo búsqueda vacía: "Principales bancos" + DisclosureGroup colapsable

                    // 1. Sección "Principales bancos en España"
                    if !viewModel.mainASPSPs.isEmpty {
                        HStack {
                            Text("Principales bancos en España")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                        .padding(.vertical, 4)

                        ForEach(viewModel.mainASPSPs) { aspsp in
                            Button {
                                Task { await connect(aspsp) }
                            } label: {
                                bankRow(aspsp)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isConnecting)
                        }
                    }

                    // 2. DisclosureGroup "Todas las entidades" colapsado por defecto
                    DisclosureGroup("Todas las entidades (\(viewModel.otherASPSPs.count))") {
                        ForEach(viewModel.otherASPSPs) { aspsp in
                            Button {
                                Task { await connect(aspsp) }
                            } label: {
                                bankRow(aspsp)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isConnecting)
                        }
                    }
                    .disclosureGroupStyle(.automatic)
                } else {
                    // MARK: - Modo con texto de búsqueda: resultados filtrados directos
                    if viewModel.filteredASPSPs.isEmpty {
                        Text("Ningún banco coincide con «\(viewModel.aspspSearchText)».")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.filteredASPSPs) { aspsp in
                            Button {
                                Task { await connect(aspsp) }
                            } label: {
                                bankRow(aspsp)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isConnecting)
                        }
                    }
                }
            } else {
                // No hay bancos cargados aún
                if searchTrimmed.isEmpty {
                    Text("Carga el catálogo de bancos para ver la lista.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Ningún banco coincide con «\(viewModel.aspspSearchText)».")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Bancos disponibles en España")
        } footer: {
            Text("Al tocar un banco se abrirá su web de autorización segura (SCA). Tesorería solo pide permiso de lectura de cuentas, saldos y movimientos. El consentimiento se puede revocar en cualquier momento desde Ajustes.")
        }
    }

    // MARK: - Helper view para fila de banco

    @ViewBuilder
    private func bankRow(_ aspsp: ASPSP) -> some View {
        HStack(spacing: 12) {
            BankLogoView(bankName: aspsp.name, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(aspsp.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(aspsp.beta == true ? "\(aspsp.country) · Beta" : aspsp.country)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            if viewModel.isConnecting && viewModel.connectingASPSPName == aspsp.name {
                ProgressView()
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }

    private func connect(_ aspsp: ASPSP) async {
        let connected = await viewModel.connect(
            aspsp: aspsp,
            keychain: appState.keychain,
            appState: appState,
            context: modelContext
        )
        if connected {
            dismiss()
        }
    }
}
