import Foundation
import LocalAuthentication
import Observation

enum BiometricKind: String, Sendable {
    case faceID
    case touchID
    case opticID
    case none

    var displayName: String {
        switch self {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        case .none: return "Biometría"
        }
    }

    var systemImage: String {
        switch self {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        case .none: return "lock.fill"
        }
    }
}

/// Bloqueo biométrico opcional con fallback al código del dispositivo.
@MainActor
@Observable
final class BiometricAuthService {
    private(set) var availableKind: BiometricKind = .none

    var isBiometricAvailable: Bool {
        availableKind != .none
    }

    var biometryDisplayName: String {
        availableKind == .none ? "Face ID / Touch ID" : availableKind.displayName
    }

    init() {
        refreshAvailability()
    }

    func refreshAvailability() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            availableKind = .none
            return
        }
        switch context.biometryType {
        case .faceID:
            availableKind = .faceID
        case .touchID:
            availableKind = .touchID
        case .opticID:
            availableKind = .opticID
        case .none:
            availableKind = .none
        @unknown default:
            availableKind = .none
        }
    }

    /// Autenticación con biometría o código del dispositivo (fallback del sistema).
    func authenticate(reason: String = "Desbloquea Tesorería para ver tus finanzas") async -> Bool {
        await withCheckedContinuation { continuation in
            let context = LAContext()
            context.localizedCancelTitle = "Cancelar"
            context.localizedFallbackTitle = "Usar código"
            var error: NSError?
            let canUseDevicePasscode = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
            let policy: LAPolicy = canUseDevicePasscode ? .deviceOwnerAuthentication : .deviceOwnerAuthenticationWithBiometrics
            context.evaluatePolicy(policy, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
