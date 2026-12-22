import SwiftUI

/// Tarjeta estilo Apple Wallet por banco conectado. Al tocar, se despliegan sus cuentas.
struct WalletBankCard: View {
    let connection: BankConnection
    let isExpanded: Bool
    let isDiscreet: Bool
    let onToggle: () -> Void
    let onShowCustomAlias: (BankAccount) -> Void

    private var cardColor: Color {
        BankPalette.color(for: connection.aspspName)
    }

    private var showsLiquidity: Bool {
        connection.liquidBalance != 0 || connection.liabilityBalance == 0
    }

    private var headlineAmount: Decimal {
        showsLiquidity ? connection.liquidBalance : connection.liabilityBalance
    }

    private var headlineCaption: String {
        showsLiquidity ? "Liquidez del banco" : "Deuda del banco"
    }

    private var consentTint: Color {
        switch connection.consentStatus {
        case .active: return Color(hex: 0x86EFAC)
        case .expiringSoon: return Color(hex: 0xFDE68A)
        case .expired: return Color(hex: 0xFCA5A5)
        }
    }

    private var consentSymbol: String {
        switch connection.consentStatus {
        case .active: return "checkmark.shield.fill"
        case .expiringSoon: return "clock.badge.exclamationmark.fill"
        case .expired: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 12) {
                        BankLogoView(bankName: connection.aspspName, size: 46)
                            .overlay(
                                RoundedRectangle(cornerRadius: 46 * 0.28, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(connection.aspspName)
                                .font(.title3.weight(.bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(accountCountText)
                                .font(.caption)
                                .opacity(0.82)
                        }
                        Spacer(minLength: 8)
                        Text(HuchaFormat.currency(headlineAmount, masked: isDiscreet))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .foregroundStyle(showsLiquidity ? Color.white.opacity(0.95) : Color(hex: 0xFECACA))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(headlineCaption)
                            .font(.caption)
                            .opacity(0.78)
                        Text(HuchaFormat.currency(headlineAmount, masked: isDiscreet))
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(showsLiquidity ? Color.white : Color(hex: 0xFECACA))
                    }

                    HStack(spacing: 8) {
                        Label(connection.consentStatus.badgeText, systemImage: consentSymbol)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(consentTint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.black.opacity(0.22)))
                        Spacer(minLength: 4)
                        Label(HuchaFormat.syncLabel(connection.lastSyncedAt), systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption2.weight(.medium))
                            .opacity(0.82)
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(.white)
                .padding(18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(connection.aspspName), \(headlineCaption): \(HuchaFormat.currency(headlineAmount, masked: isDiscreet)). \(isExpanded ? "Toca para ocultar cuentas" : "Toca para ver cuentas")")
            .accessibilityHint(isExpanded ? "Contrae las cuentas del banco" : "Despliega las cuentas del banco")

            HStack {
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.trailing, 18)
                    .padding(.bottom, 10)
            }
            .allowsHitTesting(false)

            if isExpanded {
                VStack(spacing: 0) {
                    Divider().overlay(Color.white.opacity(0.22))
                    VStack(spacing: 12) {
                        ForEach(connection.sortedAccounts) { account in
                            accountRow(account)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(cardColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 10, x: 0, y: 5)
    }

    private var accountCountText: String {
        let count = connection.accounts.count
        let base = "\(count) \(count == 1 ? "cuenta" : "cuentas")"
        return connection.isDemo ? "Modo demo · \(base)" : base
    }

    private func accountRow(_ account: BankAccount) -> some View {
        HStack(spacing: 10) {
            Image(systemName: account.kind.systemImage)
                .font(.caption.weight(.semibold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.white.opacity(0.16)))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(account.displayName)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    if account.customAlias != nil {
                        Button {
                            // Borrar alias personalizado
                            account.customAlias = nil
                        } label: {
                            Image(systemName: "clear.fill")
                                .font(.caption2)
                                .foregroundStyle(.red)
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: { onShowCustomAlias(account) }) {
                        Image(systemName: "pencil")
                            .font(.caption2)
                            .foregroundStyle(.primary)
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                }
                Text(accountSubtitle(account))
                    .font(.caption2)
                    .opacity(0.78)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(HuchaFormat.currency(account.balance, currencyCode: account.currencyCode, masked: isDiscreet))
                .font(.footnote.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(account.isLiability ? Color(hex: 0xFECACA) : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .contentShape(Rectangle())
    }

    private func accountSubtitle(_ account: BankAccount) -> String {
        var parts: [String] = []
        parts.append(account.isLiability ? "Deuda · \(account.kind.displayName)" : account.kind.displayName)
        if let masked = account.maskedIBAN {
            parts.append(masked)
        }
        return parts.joined(separator: " · ")
    }
}
