import SwiftData
import SwiftUI

@main
@MainActor
struct HuchaApp: App {
    @State private var appState = AppState()
    private let container: ModelContainer

    init() {
        let schema = Schema([
            BankConnection.self,
            BankAccount.self,
            Transaction.self,
            CategoryRule.self,
            Budget.self,
            SubscriptionItem.self,
            Loan.self
        ])
        let configuration = ModelConfiguration("Tesoreria", schema: schema)
        do {
            container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("No se pudo crear el contenedor de SwiftData: \(error)")
        }
        BackgroundRefreshScheduler.register(container: container)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo-screenshots"),
           !DemoDataSeeder.hasDemoConnections(in: container.mainContext) {
            try? DemoDataSeeder.activateDemo(context: container.mainContext)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .tint(.huchaAccent)
        }
        .modelContainer(container)
    }
}
