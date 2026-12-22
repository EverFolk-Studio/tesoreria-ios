import SwiftUI
import UIKit

/// Logo vectorial 100 % offline de bancos españoles. Dibuja con `Canvas`/`Path`/tipografía
/// sobre una baldosa; si la entidad no está en `BankLogoCatalog` (p. ej. otro banco regional
/// del catálogo `country=ES`), muestra un fallback limpio con monograma o `building.columns.fill`.
struct BankLogoView: View {
    let bankName: String
    var size: CGFloat = 32

    private let bank: BankLogoCatalog.Bank?

    init(bankName: String, size: CGFloat = 32) {
        self.bankName = bankName
        self.size = size
        self.bank = BankLogoCatalog.bank(for: bankName)
    }

    init(bank: BankLogoCatalog.Bank, size: CGFloat = 32) {
        self.bankName = bank.displayName
        self.size = size
        self.bank = bank
    }

    private var cornerRadius: CGFloat { size * 0.28 }

    private static let fallbackPalette: [UInt32] = [
        0x1D4ED8, 0x0F766E, 0x15803D, 0xB45309, 0x6D28D9, 0xBE123C, 0x4338CA, 0x0369A1
    ]

    private var fallbackTint: Color {
        let checksum = bankName.foldedForMatching.unicodeScalars.reduce(0) { partial, scalar in
            (partial &* 31 &+ Int(scalar.value)) & 0xFFFF
        }
        return Color(hex: Self.fallbackPalette[checksum % Self.fallbackPalette.count])
    }

    var body: some View {
        Group {
            if let bank {
                Group {
                    if let uiImage = UIImage(named: "bank_\(bank.rawValue)") {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Canvas { context, canvasSize in
                            let scale = min(canvasSize.width, canvasSize.height) / BankLogoRenderer.canvas
                            context.scaleBy(x: scale, y: scale)
                            BankLogoRenderer.draw(bank, in: &context)
                        }
                    }
                }
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(0.10), radius: size * 0.05, x: 0, y: size * 0.03)
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var fallback: some View {
        let tint = fallbackTint
        return ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEAF1FB)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            if let monogram = BankLogoCatalog.monogram(for: bankName) {
                Text(monogram)
                    .font(.system(size: size * (monogram.count > 1 ? 0.34 : 0.46), weight: .heavy, design: .rounded))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Image(systemName: "building.columns.fill")
                    .font(.system(size: size * 0.40, weight: .semibold))
                    .foregroundStyle(tint)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.08), radius: size * 0.05, x: 0, y: size * 0.03)
    }
}

// MARK: - Renderizador vectorial

/// Dibuja cada banco en una cuadrícula normalizada de 100 × 100 con colores corporativos.
private enum BankLogoRenderer {
    static let canvas: CGFloat = 100

    private static let blackRounded = Font.system(size: 100, weight: .black, design: .rounded)
    private static let boldRounded = Font.system(size: 100, weight: .bold, design: .rounded)
    private static let heavyRounded = Font.system(size: 100, weight: .heavy, design: .rounded)
    private static let heavyItalic = Font.system(size: 100, weight: .heavy, design: .rounded).italic()
    private static let white = Color.white

    // MARK: Entrada principal

    static func draw(_ bank: BankLogoCatalog.Bank, in context: inout GraphicsContext) {
        switch bank {
        case .bbva: drawBBVA(&context)
        case .caixaBank: drawCaixaBank(&context)
        case .imagin: drawImagin(&context)
        case .santander: drawSantander(&context)
        case .openbank: drawOpenbank(&context)
        case .sabadell: drawSabadell(&context)
        case .ing: drawING(&context)
        case .bankinter: drawBankinter(&context)
        case .abanca: drawAbanca(&context)
        case .cajamar: drawCajamar(&context)
        case .cajaRural: drawCajaRural(&context)
        case .myInvestor: drawMyInvestor(&context)
        case .unicaja: drawUnicaja(&context)
        case .ibercaja: drawIbercaja(&context)
        case .kutxabank: drawKutxabank(&context)
        case .evoBanco: drawEVO(&context)
        case .revolut: drawRevolut(&context)
        case .n26: drawN26(&context)
        case .tradeRepublic: drawTradeRepublic(&context)
        case .wise: drawWise(&context)
        case .bunq: drawBunq(&context)
        }
    }

    // MARK: - Bancos solicitados

    private static func drawBBVA(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0E4488, 0x072146)
        context.fill(
            Path(ellipseIn: CGRect(x: -30, y: -45, width: 150, height: 120)),
            with: .radialGradient(
                Gradient(colors: [Color(hex: 0x2E7BD1).opacity(0.40), Color.clear]),
                center: CGPoint(x: 44, y: 30),
                startRadius: 0,
                endRadius: 70
            )
        )
        drawTextFitted("BBVA", in: &context, center: CGPoint(x: 50, y: 49), width: 78, font: blackRounded, color: white)
        context.fill(
            Path(roundedRect: CGRect(x: 27, y: 76, width: 46, height: 5), cornerRadius: 2.5),
            with: .color(Color(hex: 0x7CC0FF))
        )
    }

    private static func drawCaixaBank(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0D3F73, 0x062544)
        let star = starPath(center: CGPoint(x: 50, y: 42), outerRadius: 29, innerRadius: 10.5, points: 8)
        context.fill(
            star,
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0xFFE45C), Color(hex: 0xFFC400)]),
                startPoint: CGPoint(x: 50, y: 12),
                endPoint: CGPoint(x: 50, y: 72)
            )
        )
        drawTextFitted("CaixaBank", in: &context, center: CGPoint(x: 50, y: 85), width: 76, font: boldRounded, color: white)
    }

    private static func drawImagin(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x00D9C4, 0x009FB0)
        context.fill(
            Path(ellipseIn: CGRect(x: -25, y: -35, width: 120, height: 120)),
            with: .radialGradient(
                Gradient(colors: [white.opacity(0.28), Color.clear]),
                center: CGPoint(x: 40, y: 30),
                startRadius: 0,
                endRadius: 62
            )
        )
        drawSparkle(&context, center: CGPoint(x: 83, y: 19), radius: 8.5, color: white.opacity(0.95))
        drawTextFitted("imagin", in: &context, center: CGPoint(x: 50, y: 55), width: 78, font: heavyRounded, color: white)
    }

    private static func drawSantander(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xF00A0A, 0xD00000)

        // Llama estilizada.
        var flame = Path()
        flame.move(to: CGPoint(x: 50, y: 10))
        flame.addCurve(to: CGPoint(x: 65, y: 31), control1: CGPoint(x: 57, y: 18), control2: CGPoint(x: 65, y: 24))
        flame.addCurve(to: CGPoint(x: 61, y: 44), control1: CGPoint(x: 65, y: 37), control2: CGPoint(x: 63, y: 41))
        flame.addCurve(to: CGPoint(x: 69, y: 55), control1: CGPoint(x: 65, y: 48), control2: CGPoint(x: 69, y: 51))
        flame.addCurve(to: CGPoint(x: 50, y: 69), control1: CGPoint(x: 69, y: 64), control2: CGPoint(x: 61, y: 69))
        flame.addCurve(to: CGPoint(x: 31, y: 55), control1: CGPoint(x: 39, y: 69), control2: CGPoint(x: 31, y: 64))
        flame.addCurve(to: CGPoint(x: 39, y: 37), control1: CGPoint(x: 31, y: 47), control2: CGPoint(x: 36, y: 43))
        flame.addCurve(to: CGPoint(x: 42, y: 24), control1: CGPoint(x: 41, y: 32), control2: CGPoint(x: 39, y: 28))
        flame.addCurve(to: CGPoint(x: 50, y: 10), control1: CGPoint(x: 46, y: 19), control2: CGPoint(x: 48, y: 14))
        flame.closeSubpath()
        context.fill(flame, with: .color(white))

        // Contra-llama interior.
        var inner = Path()
        inner.move(to: CGPoint(x: 50, y: 34))
        inner.addCurve(to: CGPoint(x: 58, y: 52), control1: CGPoint(x: 54, y: 41), control2: CGPoint(x: 58, y: 46))
        inner.addCurve(to: CGPoint(x: 50, y: 60), control1: CGPoint(x: 58, y: 57), control2: CGPoint(x: 54, y: 60))
        inner.addCurve(to: CGPoint(x: 42, y: 52), control1: CGPoint(x: 46, y: 60), control2: CGPoint(x: 42, y: 57))
        inner.addCurve(to: CGPoint(x: 50, y: 34), control1: CGPoint(x: 42, y: 46), control2: CGPoint(x: 47, y: 41))
        inner.closeSubpath()
        context.fill(inner, with: .color(Color(hex: 0xDC0202)))

        drawTextFitted("Santander", in: &context, center: CGPoint(x: 50, y: 85), width: 82, font: boldRounded, color: white)
    }

    private static func drawOpenbank(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xF0008A, 0xC20068)
        var ring = Path()
        ring.addArc(center: CGPoint(x: 50, y: 31), radius: 14, startAngle: .degrees(-50), endAngle: .degrees(230), clockwise: false)
        context.stroke(ring, with: .color(white.opacity(0.95)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        context.fill(Path(ellipseIn: CGRect(x: 45, y: 26, width: 10, height: 10)), with: .color(white))
        drawTextFitted("openbank", in: &context, center: CGPoint(x: 50, y: 71), width: 80, font: boldRounded, color: white)
    }

    private static func drawSabadell(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0B6FC9, 0x064A8F)
        var sweep = Path()
        sweep.move(to: CGPoint(x: 20, y: 33))
        sweep.addCurve(to: CGPoint(x: 80, y: 25), control1: CGPoint(x: 38, y: 15), control2: CGPoint(x: 62, y: 17))
        context.stroke(sweep, with: .color(white.opacity(0.22)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        drawTextFitted("Sabadell", in: &context, center: CGPoint(x: 50, y: 55), width: 82, font: boldRounded, color: white)
    }

    private static func drawING(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFF6A00, 0xE24E00)
        context.fill(
            Path(ellipseIn: CGRect(x: -20, y: -30, width: 130, height: 110)),
            with: .radialGradient(
                Gradient(colors: [Color(hex: 0xFFA24D).opacity(0.45), Color.clear]),
                center: CGPoint(x: 48, y: 34),
                startRadius: 0,
                endRadius: 64
            )
        )
        drawTextFitted("ING", in: &context, center: CGPoint(x: 50, y: 49), width: 70, font: heavyItalic, color: white)
        context.fill(
            Path(roundedRect: CGRect(x: 30, y: 76, width: 40, height: 5), cornerRadius: 2.5),
            with: .color(white.opacity(0.85))
        )
    }

    private static func drawBankinter(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xF58220, 0xDC6300)
        drawTextFitted("Bankinter", in: &context, center: CGPoint(x: 50, y: 43), width: 84, font: boldRounded, color: white)
        var chevron = Path()
        chevron.move(to: CGPoint(x: 30, y: 67))
        chevron.addLine(to: CGPoint(x: 50, y: 79))
        chevron.addLine(to: CGPoint(x: 70, y: 67))
        context.stroke(chevron, with: .color(white.opacity(0.9)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
    }

    private static func drawAbanca(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0072CE, 0x004A8F)
        var arc = Path()
        arc.addArc(center: CGPoint(x: 50, y: 46), radius: 24, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
        context.stroke(arc, with: .color(Color(hex: 0x9ED4FF)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
        drawTextFitted("abanca", in: &context, center: CGPoint(x: 50, y: 62), width: 80, font: heavyRounded, color: white)
    }

    private static func drawCajamar(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x22A24C, 0x0C6B2E)
        drawLeaf(&context, center: CGPoint(x: 50, y: 32), scale: 1.0, color: Color(hex: 0xD9F7E2))
        drawTextFitted("Cajamar", in: &context, center: CGPoint(x: 50, y: 72), width: 82, font: boldRounded, color: white)
    }

    private static func drawCajaRural(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1E9B4B, 0x0B6B32)
        // Brote: tallo y dos hojas.
        var stem = Path()
        stem.move(to: CGPoint(x: 50, y: 34))
        stem.addLine(to: CGPoint(x: 50, y: 46))
        context.stroke(stem, with: .color(Color(hex: 0xD9F7E2)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        drawSproutLeaf(&context, angle: -42)
        drawSproutLeaf(&context, angle: 42)
        drawTextFitted("caja", in: &context, center: CGPoint(x: 50, y: 63), width: 38, font: boldRounded, color: white)
        drawTextFitted("rural", in: &context, center: CGPoint(x: 50, y: 82), width: 58, font: boldRounded, color: white)
    }

    private static func drawMyInvestor(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x20307C, 0x0E1846)
        let wordmark = Text("my").font(heavyRounded).foregroundStyle(Color(hex: 0xFF5C8A))
            + Text("investor").font(heavyRounded).foregroundStyle(white)
        drawTextFitted(wordmark, in: &context, center: CGPoint(x: 50, y: 50), width: 84)
        context.fill(
            Path(roundedRect: CGRect(x: 28, y: 76, width: 44, height: 5), cornerRadius: 2.5),
            with: .color(Color(hex: 0xFF5C8A).opacity(0.95))
        )
    }

    // MARK: - Otros habituales en España

    private static func drawUnicaja(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x00A651, 0x007238)
        var arc = Path()
        arc.addArc(center: CGPoint(x: 50, y: 50), radius: 22, startAngle: .degrees(205), endAngle: .degrees(335), clockwise: false)
        context.stroke(arc, with: .color(white.opacity(0.30)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        drawTextFitted("Unicaja", in: &context, center: CGPoint(x: 50, y: 57), width: 80, font: boldRounded, color: white)
    }

    private static func drawIbercaja(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xE30613, 0xB30010)
        var arc = Path()
        arc.addArc(center: CGPoint(x: 50, y: 45), radius: 23, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
        context.stroke(arc, with: .color(white.opacity(0.35)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        drawTextFitted("Ibercaja", in: &context, center: CGPoint(x: 50, y: 64), width: 80, font: boldRounded, color: white)
    }

    private static func drawKutxabank(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0A78CE, 0x004E94)
        context.fill(Path(ellipseIn: CGRect(x: 73, y: 13, width: 13, height: 13)), with: .color(Color(hex: 0x9BD8FF)))
        drawTextFitted("kutxabank", in: &context, center: CGPoint(x: 50, y: 57), width: 84, font: boldRounded, color: white)
    }

    private static func drawEVO(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1C2B5E, 0x0A1230)
        drawTextFitted("evo", in: &context, center: CGPoint(x: 44, y: 50), width: 58, font: blackRounded, color: white)
        context.fill(Path(ellipseIn: CGRect(x: 77, y: 52, width: 13, height: 13)), with: .color(Color(hex: 0xFF8A00)))
    }

    private static func drawRevolut(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1C2026, 0x050607)
        drawTextFitted("Revolut", in: &context, center: CGPoint(x: 50, y: 52), width: 82, font: boldRounded, color: white)
    }

    private static func drawN26(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x2B3B4B, 0x131C26)
        drawTextFitted("N26", in: &context, center: CGPoint(x: 50, y: 49), width: 70, font: blackRounded, color: white)
        context.fill(
            Path(roundedRect: CGRect(x: 34, y: 76, width: 32, height: 5), cornerRadius: 2.5),
            with: .color(Color(hex: 0x4FD1C5))
        )
    }

    private static func drawTradeRepublic(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x141414, 0x000000)
        drawTextFitted("TR", in: &context, center: CGPoint(x: 50, y: 40), width: 50, font: blackRounded, color: white)
        drawTextFitted("trade republic", in: &context, center: CGPoint(x: 50, y: 75), width: 76, font: boldRounded, color: Color(hex: 0xB8C2CC))
    }

    private static func drawWise(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xA8F06E, 0x8FDF55)
        let ink = Color(hex: 0x163300)
        context.fill(
            Path(ellipseIn: CGRect(x: 64, y: 10, width: 32, height: 32)),
            with: .color(white.opacity(0.35))
        )
        drawTextFitted("Wise", in: &context, center: CGPoint(x: 50, y: 54), width: 72, font: blackRounded, color: ink)
    }

    private static func drawBunq(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x5B3BFF, 0x1FA8FF)
        context.fill(
            Path(ellipseIn: CGRect(x: 58, y: -18, width: 84, height: 84)),
            with: .color(Color(hex: 0xFF7AD9).opacity(0.45))
        )
        drawTextFitted("bunq", in: &context, center: CGPoint(x: 50, y: 52), width: 72, font: heavyRounded, color: white)
    }

    // MARK: - Utilidades de dibujo

    private static func fillBackground(_ context: inout GraphicsContext, _ top: UInt32, _ bottom: UInt32? = nil) {
        let rect = CGRect(x: 0, y: 0, width: canvas, height: canvas)
        let gradient = Gradient(colors: [Color(hex: top), Color(hex: bottom ?? top)])
        context.fill(
            Path(rect),
            with: .linearGradient(gradient, startPoint: CGPoint(x: 50, y: 0), endPoint: CGPoint(x: 50, y: 100))
        )
    }

    private static func starPath(center: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat, points: Int) -> Path {
        var path = Path()
        let total = points * 2
        for index in 0..<total {
            let radius = index.isMultiple(of: 2) ? outerRadius : innerRadius
            let angle = -Double.pi / 2 + Double(index) * Double.pi / Double(points)
            let point = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }

    private static func drawSparkle(_ context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        context.fill(starPath(center: center, outerRadius: radius, innerRadius: radius * 0.32, points: 4), with: .color(color))
    }

    private static func drawLeaf(_ context: inout GraphicsContext, center: CGPoint, scale: CGFloat, color: Color) {
        var leaf = Path()
        leaf.move(to: CGPoint(x: center.x - 16 * scale, y: center.y + 12 * scale))
        leaf.addQuadCurve(
            to: CGPoint(x: center.x + 18 * scale, y: center.y - 16 * scale),
            control: CGPoint(x: center.x - 4 * scale, y: center.y - 20 * scale)
        )
        leaf.addQuadCurve(
            to: CGPoint(x: center.x - 16 * scale, y: center.y + 12 * scale),
            control: CGPoint(x: center.x + 20 * scale, y: center.y + 12 * scale)
        )
        leaf.closeSubpath()
        context.fill(leaf, with: .color(color))

        var vein = Path()
        vein.move(to: CGPoint(x: center.x - 12 * scale, y: center.y + 8 * scale))
        vein.addQuadCurve(
            to: CGPoint(x: center.x + 8 * scale, y: center.y - 6 * scale),
            control: CGPoint(x: center.x - 2 * scale, y: center.y + 1 * scale)
        )
        context.stroke(vein, with: .color(Color(hex: 0x0C6B2E).opacity(0.55)), style: StrokeStyle(lineWidth: 2.6 * scale, lineCap: .round))
    }

    private static func drawSproutLeaf(_ context: inout GraphicsContext, angle: Double) {
        context.drawLayer { layer in
            layer.translateBy(x: 50, y: 34)
            layer.rotate(by: .degrees(angle))
            var leaf = Path()
            leaf.move(to: .zero)
            leaf.addQuadCurve(to: CGPoint(x: 0, y: -22), control: CGPoint(x: 14, y: -8))
            leaf.addQuadCurve(to: .zero, control: CGPoint(x: -14, y: -8))
            leaf.closeSubpath()
            layer.fill(leaf, with: .color(Color(hex: 0xD9F7E2)))
        }
    }

    /// Dibuja un wordmark ajustándolo exactamente al ancho indicado (en cuadrícula 0…100).
    private static func drawTextFitted(
        _ text: String,
        in context: inout GraphicsContext,
        center: CGPoint,
        width: CGFloat,
        font: Font,
        color: Color
    ) {
        drawTextFitted(Text(text).font(font).foregroundStyle(color), in: &context, center: center, width: width)
    }

    private static func drawTextFitted(
        _ text: Text,
        in context: inout GraphicsContext,
        center: CGPoint,
        width: CGFloat
    ) {
        let resolved = context.resolve(text)
        let measured = resolved.measure(in: CGSize(width: 4000, height: 4000))
        guard measured.width > 0, measured.height > 0 else { return }
        let scale = width / measured.width
        context.drawLayer { layer in
            layer.translateBy(x: center.x, y: center.y)
            layer.scaleBy(x: scale, y: scale)
            layer.draw(resolved, at: .zero, anchor: .center)
        }
    }
}
