import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home
    case movements
    case commitments
    case loans
}

/// Contenedor raíz: 4 pestañas nativas, Ajustes en hoja, bloqueo biométrico y arranque/sincronización.
struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedTab: AppTab = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-tab"), idx + 1 < args.count {
            switch args[idx + 1] {
            case "movements": return .movements
            case "commitments": return .commitments
            case "loans": return .loans
            default: return .home
            }
        }
        #endif
        return .home
    }()
    @State private var isShowingSettings = false
    @State private var didBootstrap = false

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                HomeView(selectedTab: $selectedTab, isShowingSettings: $isShowingSettings)
                    .tabItem { Label("Inicio", systemImage: "house.fill") }
                    .tag(AppTab.home)

                TransactionsView(isShowingSettings: $isShowingSettings)
                    .tabItem { Label("Movimientos", systemImage: "list.bullet.rectangle.portrait.fill") }
                    .tag(AppTab.movements)

                CommitmentsView(isShowingSettings: $isShowingSettings)
                    .tabItem { Label("Compromisos", systemImage: "chart.pie.fill") }
                    .tag(AppTab.commitments)

                LoansView(isShowingSettings: $isShowingSettings)
                    .tabItem { Label("Préstamos", systemImage: "building.columns.fill") }
                    .tag(AppTab.loans)
            }
            .tint(.huchaAccent)

            if appState.isLocked {
                LockScreenView()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
        }
        .onOpenURL { url in
            _ = appState.handleIncomingURL(url)
        }
        .task {
            await bootstrap()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                appState.lockIfNeeded()
                BackgroundRefreshScheduler.schedule()
            case .inactive:
                break
            case .active:
                break
            @unknown default:
                break
            }
        }
    }

    private func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true

        if appState.isLocked {
            _ = await appState.unlock()
        }

        do {
            try CategorizationEngine.ensureDefaultRules(in: modelContext)
        } catch {
            // Si falla la siembra de reglas, la app sigue funcionando con la heurística básica.
        }

        let connections = (try? modelContext.fetch(FetchDescriptor<BankConnection>())) ?? []
        let hasSyncableReal = connections.contains { !$0.isDemo && !$0.isRevoked && $0.canSync }

        if hasSyncableReal {
            await appState.syncCoordinator.syncAll(context: modelContext, reason: .launch)
        } else {
            // Sin red: asegura que el widget tenga el último resumen local (incluido el modo demo).
            appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
        }
    }
}

// MARK: - Botón de Ajustes reutilizable en la barra superior

private struct SettingsToolbarModifier: ViewModifier {
    @Binding var isShowingSettings: Bool

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                }
                .accessibilityLabel("Ajustes")
            }
        }
    }
}

extension View {
    func settingsToolbar(isShowingSettings: Binding<Bool>) -> some View {
        modifier(SettingsToolbarModifier(isShowingSettings: isShowingSettings))
    }
}
