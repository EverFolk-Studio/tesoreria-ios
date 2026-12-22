import SwiftUI

/// Capa de bloqueo a pantalla completa con Face ID / Touch ID y fallback al código del dispositivo.
struct LockScreenView: View {
    @Environment(AppState.self) private var appState
    @State private var isAuthenticating = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Color.huchaBackground.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color.huchaAccent)
                    .frame(width: 92, height: 92)
                    .background(Circle().fill(Color.huchaAccent.opacity(0.12)))

                VStack(spacing: 6) {
                    Text("Tesorería está bloqueada")
                        .font(.title2.weight(.bold))
                    Text("Usa \(appState.biometricService.biometryDisplayName) o el código de tu iPhone para ver tus finanzas.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                if let errorMessage {
                    MessageBanner(text: errorMessage, style: .error)
                }

                Button {
                    Task { await unlock() }
                } label: {
                    HStack(spacing: 8) {
                        if isAuthenticating {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: appState.biometricService.biometryDisplayName == "Face ID" ? "faceid" : "lock.open.fill")
                        }
                        Text(isAuthenticating ? "Comprobando…" : "Desbloquear con \(appState.biometricService.biometryDisplayName)")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isAuthenticating)
            }
            .padding(28)
            .frame(maxWidth: 420)
        }
        .task {
            await unlock()
        }
    }

    private func unlock() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        errorMessage = nil
        let success = await appState.unlock()
        isAuthenticating = false
        if !success {
            errorMessage = "No se pudo verificar tu identidad. Pulsa «Desbloquear» para intentarlo de nuevo."
        }
    }
}
