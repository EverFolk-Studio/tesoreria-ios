import SwiftUI

// MARK: - Icono de categoría

struct CategoryBadge: View {
    let category: TransactionCategory
    var isTransfer: Bool = false
    var size: CGFloat = 38

    private var tint: Color {
        isTransfer ? .secondary : CategoryPalette.color(for: category)
    }

    private var symbol: String {
        isTransfer ? "arrow.left.arrow.right" : category.systemImage
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.16))
            Image(systemName: symbol)
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Fila de movimiento

struct TransactionRow: View {
    let transaction: Transaction
    var isDiscreet: Bool = false
    var showsContext: Bool = true

    private var amountText: String {
        HuchaFormat.currency(transaction.amount, currencyCode: transaction.currencyCode, showSign: true, masked: isDiscreet)
    }

    private var amountColor: Color {
        if transaction.isInternalTransfer { return .secondary }
        return transaction.amount > 0 ? .huchaIncome : .primary
    }

    private var subtitle: String {
        var parts: [String] = [transaction.category.displayName]
        if let account = transaction.account {
            let bank = account.connection?.aspspName
            if let bank, !bank.isEmpty {
                parts.append("\(bank) · \(account.displayName)")
            } else {
                parts.append(account.displayName)
            }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let brand = BrandLogoCatalog.brand(for: transaction) {
                BrandLogoView(brand: brand, size: 38)
            } else {
                CategoryBadge(category: transaction.category, isTransfer: transaction.isInternalTransfer)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(transaction.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if showsContext {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if !transaction.concept.isEmpty, transaction.concept != transaction.displayTitle {
                    Text(transaction.concept)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if transaction.isInternalTransfer {
                    Label("Traspaso interno", systemImage: "arrow.left.arrow.right")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(amountText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(amountColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(HuchaFormat.dayMonth(transaction.bookingDate))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Estado vacío

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.huchaAccent)
                .frame(width: 64, height: 64)
                .background(Circle().fill(Color.huchaAccent.opacity(0.12)))
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

// MARK: - Estado del consentimiento PSD2

struct ConsentBadge: View {
    let status: ConsentStatus

    private var tint: Color {
        switch status {
        case .active: return .huchaIncome
        case .expiringSoon: return .huchaWarning
        case .expired: return .huchaExpense
        }
    }

    private var symbol: String {
        switch status {
        case .active: return "checkmark.shield.fill"
        case .expiringSoon: return "clock.badge.exclamationmark.fill"
        case .expired: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        Label(status.badgeText, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(tint.opacity(0.16)))
            .accessibilityLabel("Consentimiento: \(status.badgeText)")
    }
}

// MARK: - Banner de mensajes

struct MessageBanner: View {
    enum Style {
        case error
        case info

        var tint: Color {
            switch self {
            case .error: return .huchaExpense
            case .info: return .huchaAccent
            }
        }

        var symbol: String {
            switch self {
            case .error: return "exclamationmark.triangle.fill"
            case .info: return "checkmark.circle.fill"
            }
        }
    }

    let text: String
    let style: Style

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: style.symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(style.tint)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(style.tint.opacity(0.12))
        )
    }
}

// MARK: - Cabecera de sección

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
