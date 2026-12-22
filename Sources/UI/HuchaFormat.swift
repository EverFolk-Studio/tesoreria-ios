import Foundation

/// Entrada de importes escritos por el usuario: acepta `1.234,56`, `1234,56`, `1234.56` o `1,234.56`.
enum DecimalInput {
    static func parse(_ raw: String) -> Decimal? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        for noise in ["€", " ", "\u{00A0}", "\u{202F}", "+"] {
            text = text.replacingOccurrences(of: noise, with: "")
        }
        guard !text.isEmpty else { return nil }

        let allowed = CharacterSet(charactersIn: "0123456789.,-")
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }

        let hasComma = text.contains(",")
        let hasDot = text.contains(".")
        if hasComma && hasDot {
            if let lastComma = text.lastIndex(of: ","), let lastDot = text.lastIndex(of: "."), lastComma > lastDot {
                // Formato español: 1.234,56
                text = text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            } else {
                // Formato inglés: 1,234.56
                text = text.replacingOccurrences(of: ",", with: "")
            }
        } else if hasComma {
            text = text.replacingOccurrences(of: ",", with: ".")
        }

        guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value.isFinite else {
            return nil
        }
        return value
    }
}

/// Formato español consistente para importes, fechas y porcentajes. Todos los importes usan `.monospacedDigit()` en la UI.
@MainActor
enum HuchaFormat {
    static let locale = Locale(identifier: "es_ES")
    private static let posix = Locale(identifier: "en_US_POSIX")

    private static var dateFormatters: [String: DateFormatter] = [:]

    private static func dateFormatter(_ format: String) -> DateFormatter {
        if let cached = dateFormatters[format] { return cached }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        dateFormatters[format] = formatter
        return formatter
    }

    // MARK: - Importes

    static func currency(
        _ amount: Decimal,
        currencyCode: String = "EUR",
        showSign: Bool = false,
        masked: Bool = false
    ) -> String {
        if masked {
            return currencyCode.uppercased() == "EUR" ? "•••••• €" : "••••••"
        }
        let style = Decimal.FormatStyle.Currency(code: currencyCode, locale: locale)
        let base = amount.formatted(style)
        if showSign, amount > 0 {
            return "+" + base
        }
        return base
    }

    /// Importe de gasto en positivo (sin signo) para componentes que ya comunican el sentido con color/icono.
    static func expense(_ amount: Decimal, masked: Bool = false) -> String {
        currency(amount.absoluteValue, masked: masked)
    }

    static func percent(_ fraction: Double, decimals: Int = 0) -> String {
        let value = fraction * 100
        if decimals == 0 {
            return "\(Int(value.rounded())) %"
        }
        return String(format: "%.\(decimals)f %%", locale: posix, value)
    }

    /// Texto editable para campos de importe (sin agrupación de miles, coma decimal).
    static func plainDecimalString(_ amount: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        let rounded = amount.roundedMoney()
        let isWhole = rounded.doubleValue.truncatingRemainder(dividingBy: 1) == 0
        formatter.minimumFractionDigits = isWhole ? 0 : 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSDecimalNumber(decimal: rounded)) ?? NSDecimalNumber(decimal: rounded).stringValue
    }

    // MARK: - Fechas

    static func dayMonthYear(_ date: Date) -> String {
        dateFormatter("d MMM yyyy").string(from: date)
    }

    static func dayMonth(_ date: Date) -> String {
        dateFormatter("d MMM").string(from: date)
    }

    static func fullDate(_ date: Date) -> String {
        dateFormatter("d 'de' MMMM 'de' yyyy").string(from: date)
    }

    static func monthYear(_ date: Date) -> String {
        let raw = dateFormatter("MMMM yyyy").string(from: date)
        guard let first = raw.first else { return raw }
        return first.uppercased() + raw.dropFirst()
    }

    static func monthShort(_ date: Date) -> String {
        let raw = dateFormatter("MMM").string(from: date).replacingOccurrences(of: ".", with: "")
        guard let first = raw.first else { return raw }
        return first.uppercased() + raw.dropFirst()
    }

    static func monthInitial(_ date: Date) -> String {
        let raw = dateFormatter("MMMM").string(from: date)
        return String(raw.prefix(1)).uppercased()
    }

    static func time(_ date: Date) -> String {
        dateFormatter("HH:mm").string(from: date)
    }

    static func isoDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = posix
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Etiqueta corta de última sincronización: "Ahora", "Hace 5 min", "Hace 2 h", "Ayer" o fecha.
    static func syncLabel(_ date: Date?, now: Date = .now, calendar: Calendar = .current) -> String {
        guard let date else { return "Sin sincronizar" }
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "Ahora mismo" }
        if seconds < 3600 { return "Hace \(Int(seconds / 60)) min" }
        if calendar.isDate(date, inSameDayAs: now) {
            return "Hoy, \(time(date))"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Ayer, \(time(date))"
        }
        return dayMonthYear(date)
    }

    /// "en 3 días", "hoy", "mañana" o fecha si falta más de una semana.
    static func upcomingLabel(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: today, to: target).day ?? 0
        switch days {
        case ..<0: return "Venció el \(dayMonth(date))"
        case 0: return "Hoy"
        case 1: return "Mañana"
        case 2...14: return "En \(days) días"
        default: return dayMonthYear(date)
        }
    }
}
