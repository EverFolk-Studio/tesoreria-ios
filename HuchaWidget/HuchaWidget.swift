import SwiftUI
import UIKit
import WidgetKit

// MARK: - Bundle

@main
struct HuchaWidgetBundle: WidgetBundle {
    var body: some Widget {
        HuchaSummaryWidget()
    }
}

// MARK: - Timeline

struct HuchaWidgetEntry: TimelineEntry {
    let date: Date
    let summary: SharedWidgetSummary?
    let isPlaceholder: Bool
}

struct HuchaWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> HuchaWidgetEntry {
        HuchaWidgetEntry(date: .now, summary: .placeholder, isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (HuchaWidgetEntry) -> Void) {
        if context.isPreview {
            completion(HuchaWidgetEntry(date: .now, summary: .placeholder, isPlaceholder: true))
        } else {
            completion(HuchaWidgetEntry(date: .now, summary: SharedWidgetStore.load(), isPlaceholder: false))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HuchaWidgetEntry>) -> Void) {
        let entry = HuchaWidgetEntry(date: .now, summary: SharedWidgetStore.load(), isPlaceholder: false)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

// MARK: - Widget

struct HuchaSummaryWidget: Widget {
    let kind = SharedWidgetStore.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HuchaWidgetProvider()) { entry in
            HuchaWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Tesorería · Resumen")
        .description("Liquidez total, balance del mes y próximo cobro. Solo lee un resumen agregado del App Group.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Vistas

struct HuchaWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HuchaWidgetEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                SmallWidgetView(entry: entry)
            default:
                MediumWidgetView(entry: entry)
            }
        }
        .containerBackground(for: .widget) {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
        .widgetURL(URL(string: "tesoreria://inicio"))
    }
}

private enum WidgetPalette {
    static let accent = color(light: 0x1D4ED8, dark: 0x3B82F6)
    static let income = color(light: 0x16A34A, dark: 0x22C55E)
    static let expense = color(light: 0xDC2626, dark: 0xEF4444)
    static let warning = color(light: 0xD97706, dark: 0xF59E0B)

    static func color(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

private enum WidgetFormat {
    static let locale = Locale(identifier: "es_ES")

    static func currency(_ amount: Decimal, masked: Bool, showSign: Bool = false) -> String {
        if masked { return "•••••• €" }
        let style = Decimal.FormatStyle.Currency(code: "EUR", locale: locale)
        let base = amount.formatted(style)
        if showSign, amount > 0 { return "+" + base }
        return base
    }

    static func dayMonth(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }
}

private struct WidgetBrandHeader: View {
    let isDiscreet: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "banknote.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(WidgetPalette.accent)
            Text("Tesorería")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 2)
            if isDiscreet {
                Image(systemName: "eye.slash.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct SmallWidgetView: View {
    let entry: HuchaWidgetEntry

    var body: some View {
        if let summary = entry.summary {
            let masked = summary.isDiscreet
            VStack(alignment: .leading, spacing: 4) {
                WidgetBrandHeader(isDiscreet: masked)

                Text("Liquidez total")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)

                Text(WidgetFormat.currency(summary.totalLiquidity, masked: masked))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(.primary)

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Image(systemName: summary.monthNet >= 0 ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                        .font(.caption2.weight(.semibold))
                    Text(masked ? "•••••• €" : "\(WidgetFormat.currency(summary.monthNet, masked: false, showSign: true)) este mes")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(summary.monthNet >= 0 ? WidgetPalette.income : WidgetPalette.warning)

                Text(summary.bankCount > 0 ? "\(summary.bankCount) \(summary.bankCount == 1 ? "banco" : "bancos") · \(WidgetFormat.dayMonth(summary.updatedAt))" : "Abre Tesorería para empezar")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        } else {
            EmptyWidgetView(compact: true)
        }
    }
}

private struct MediumWidgetView: View {
    let entry: HuchaWidgetEntry

    var body: some View {
        if let summary = entry.summary {
            let masked = summary.isDiscreet
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    WidgetBrandHeader(isDiscreet: masked)

                    Text("Liquidez total")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)

                    Text(WidgetFormat.currency(summary.totalLiquidity, masked: masked))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.55)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    Text("Balance del mes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        Image(systemName: summary.monthNet >= 0 ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                            .font(.caption2.weight(.semibold))
                        Text(WidgetFormat.currency(summary.monthNet, masked: masked, showSign: true))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(summary.monthNet >= 0 ? WidgetPalette.income : WidgetPalette.warning)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(width: 0.5)
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Ingresos vs. gastos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    monthRow(
                        title: "Ingresos",
                        symbol: "arrow.down.left",
                        amount: summary.monthIncome,
                        tint: WidgetPalette.income,
                        masked: masked
                    )
                    monthRow(
                        title: "Gastos",
                        symbol: "arrow.up.right",
                        amount: summary.monthExpenses,
                        tint: WidgetPalette.expense,
                        masked: masked
                    )

                    Spacer(minLength: 2)

                    if let name = summary.nextSubscriptionName, !name.isEmpty {
                        Text("Próximo cobro")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(WidgetPalette.warning)
                            .textCase(.uppercase)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(WidgetFormat.currency(summary.nextSubscriptionAmount ?? 0, masked: masked))
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                        if let date = summary.nextSubscriptionDate {
                            Text("\(WidgetFormat.dayMonth(date)) · \(summary.bankCount) \(summary.bankCount == 1 ? "banco" : "bancos")")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } else {
                        Text(summary.bankCount > 0 ? "Sin suscripciones próximas" : "Abre Tesorería para empezar")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            EmptyWidgetView(compact: false)
        }
    }

    private func monthRow(title: String, symbol: String, amount: Decimal, tint: Color, masked: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 20, height: 20)
                .background(Circle().fill(tint.opacity(0.14)))
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer(minLength: 3)
            Text(WidgetFormat.currency(amount, masked: masked))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }
}

private struct EmptyWidgetView: View {
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetBrandHeader(isDiscreet: false)
            Spacer(minLength: 0)
            Image(systemName: "building.columns")
                .font(.title3.weight(.semibold))
                .foregroundStyle(WidgetPalette.accent)
            Text("Abre Tesorería")
                .font(.subheadline.weight(.bold))
            Text("Conecta un banco o activa el Modo Demo para ver aquí tu liquidez y tu balance del mes.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(compact ? 4 : 3)
            Spacer(minLength: 0)
        }
    }
}
