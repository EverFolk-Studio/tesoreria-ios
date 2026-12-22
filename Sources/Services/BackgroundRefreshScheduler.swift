import BackgroundTasks
import Foundation
import SwiftData

/// Caja `Sendable` con el contenedor SwiftData que comparte la app con la tarea en segundo plano.
private final class BackgroundContainerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var container: ModelContainer?

    func set(_ newContainer: ModelContainer) {
        lock.lock()
        container = newContainer
        lock.unlock()
    }

    func get() -> ModelContainer? {
        lock.lock()
        defer { lock.unlock() }
        return container
    }
}

private let sharedBackgroundContainer = BackgroundContainerBox()

/// `BGTask` no es `Sendable`; lo transportamos al MainActor con esta caja explícita.
private struct UncheckedTaskBox: @unchecked Sendable {
    let task: BGTask
}

/// Registro y planificación de la sincronización periódica (`BGAppRefreshTask`).
@MainActor
enum BackgroundRefreshScheduler {
    static let taskIdentifier = "es.everfolkstudio.Tesoreria.refresh"
    static let minimumInterval: TimeInterval = 30 * 60

    /// Debe llamarse una sola vez al arrancar la app, antes de terminar `application(_:didFinishLaunching:)`.
    static func register(container: ModelContainer) {
        sharedBackgroundContainer.set(container)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            let box = UncheckedTaskBox(task: task)
            Task { @MainActor in
                await handle(task: box.task)
            }
        }
    }

    /// Programa el próximo refresco. En Simulator o sin permiso el sistema puede rechazarlo: se ignora.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: minimumInterval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // El sistema decide cuándo ejecutar (o denegar) el refresco; no es un error fatal.
        }
    }

    static func cancelAll() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskIdentifier)
    }

    private static func handle(task: BGTask) async {
        schedule()
        guard let container = sharedBackgroundContainer.get() else {
            task.setTaskCompleted(success: false)
            return
        }

        let work = Task { @MainActor () -> Bool in
            let context = ModelContext(container)
            let coordinator = SyncCoordinator()
            let added = await coordinator.syncAll(context: context, reason: .background)
            return added >= 0 && coordinator.lastError == nil
        }
        task.expirationHandler = {
            work.cancel()
        }
        let success = await work.value
        task.setTaskCompleted(success: success)
    }
}
