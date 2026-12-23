import SwiftUI
import UIKit

// MARK: - Paleta semántica adaptativa

extension Color {
    /// Azul cobalto `#1D4ED8` (claro) / `#3B82F6` (oscuro).
    static let huchaAccent = Color(light: 0x1D4ED8, dark: 0x3B82F6)
    /// Ingreso / positivo `#16A34A` (claro) / `#22C55E` (oscuro).
    static let huchaIncome = Color(light: 0x16A34A, dark: 0x22C55E)
    /// Gasto / alerta `#DC2626` (claro) / `#EF4444` (oscuro).
    static let huchaExpense = Color(light: 0xDC2626, dark: 0xEF4444)
    /// Aviso / próximo cobro `#D97706` (claro) / `#F59E0B` (oscuro).
    static let huchaWarning = Color(light: 0xD97706, dark: 0xF59E0B)

    static let huchaBackground = Color(uiColor: .systemGroupedBackground)
    static let huchaSurface = Color(uiColor: .secondarySystemGroupedBackground)
    static let huchaTertiarySurface = Color(uiColor: .tertiarySystemGroupedBackground)

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }
}

// MARK: - Superficie de tarjeta

struct HuchaCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    var padding: CGFloat
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.huchaSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.05), lineWidth: 0.5)
            )
    }
}

extension View {
    /// Tarjeta nativa agrupada: superficie `secondarySystemGroupedBackground`, esquinas continuas y borde 0.5pt.
    func huchaCard(padding: CGFloat = 16, cornerRadius: CGFloat = 20) -> some View {
        modifier(HuchaCardModifier(padding: padding, cornerRadius: cornerRadius))
    }
}

// MARK: - Colores por categoría y por banco

enum CategoryPalette {
    static func color(for category: TransactionCategory) -> Color {
        switch category {
        case .groceries: return .green
        case .dining: return .orange
        case .transport: return .blue
        case .housing: return .indigo
        case .utilities: return .teal
        case .subscriptions: return .purple.opacity(0.85)
        case .health: return .red
        case .shopping: return .brown
        case .leisure: return .cyan
        case .education: return .mint
        case .travel: return .blue.opacity(0.8)
        case .insurance: return .teal.opacity(0.8)
        case .savings: return .green.opacity(0.8)
        case .income: return .huchaIncome
        case .transfers: return .secondary
        case .fees: return .brown.opacity(0.8)
        case .taxes: return .indigo.opacity(0.8)
        case .cash: return .green.opacity(0.7)
        case .debt: return .huchaExpense
        case .ai: return Color(hex: 0x0EA5E9)
        case .other: return .secondary
        }
    }
}

enum BankPalette {
    /// Color de marca para las tarjetas tipo Wallet. Tonos oscuros para garantizar contraste con texto blanco.
    static func color(for bankName: String) -> Color {
        guard let bank = BankLogoCatalog.bank(for: bankName) else {
            return Color(light: 0x1D4ED8, dark: 0x2563EB)
        }
        switch bank {
        case .bbva: return Color(light: 0x0B3A75, dark: 0x164E8C)
        case .caixaBank: return Color(light: 0x0E5666, dark: 0x116B7E)
        case .imagin: return Color(light: 0x00727C, dark: 0x008691)
        case .santander: return Color(light: 0xB31217, dark: 0xC81F24)
        case .openbank: return Color(light: 0xAD0060, dark: 0xC2006C)
        case .sabadell: return Color(light: 0x1F4E8C, dark: 0x2A63AC)
        case .ing: return Color(light: 0xB44A0B, dark: 0xC2570F)
        case .bankinter: return Color(light: 0xB4530A, dark: 0xC95F0C)
        case .abanca: return Color(light: 0x1D4E89, dark: 0x2868B3)
        case .cajamar: return Color(light: 0x0E6B33, dark: 0x128044)
        case .cajaRural: return Color(light: 0x0B6B32, dark: 0x0E8040)
        case .myInvestor: return Color(light: 0x1B2A6B, dark: 0x24388A)
        case .unicaja: return Color(light: 0x0B6B3E, dark: 0x0E8049)
        case .ibercaja: return Color(light: 0xB0161F, dark: 0xC4202A)
        case .kutxabank: return Color(light: 0x0F5E9C, dark: 0x1A77BD)
        case .evoBanco: return Color(light: 0x1B2550, dark: 0x26346A)
        case .revolut: return Color(light: 0x15171A, dark: 0x22262B)
        case .n26: return Color(light: 0x1F2D3A, dark: 0x2B3D4D)
        case .tradeRepublic: return Color(light: 0x0A0A0A, dark: 0x1A1A1A)
        case .wise: return Color(light: 0x163300, dark: 0x204A00)
        case .bunq: return Color(light: 0x3B22B8, dark: 0x4B30D6)
        }
    }
}
