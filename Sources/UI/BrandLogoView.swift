import SwiftUI
import UIKit

/// Logo vectorial 100 % offline de marcas populares de suscripciones y servicios.
/// Dibuja con `Canvas`/`Path`/tipografía propia sobre una baldosa de app; si el comercio
/// no está en `BrandLogoCatalog`, muestra un fallback limpio con su inicial o el SF Symbol de la categoría.
struct BrandLogoView: View {
    let merchant: String
    let category: TransactionCategory
    var size: CGFloat = 40

    private let brand: BrandLogoCatalog.Brand?

    init(merchant: String, category: TransactionCategory = .other, size: CGFloat = 40) {
        self.merchant = merchant
        self.category = category
        self.size = size
        self.brand = BrandLogoCatalog.brand(for: merchant)
    }

    init(brand: BrandLogoCatalog.Brand, size: CGFloat = 40) {
        self.merchant = brand.displayName
        self.category = .other
        self.size = size
        self.brand = brand
    }

    private var cornerRadius: CGFloat { size * 0.28 }

    private var fallbackInitial: String? {
        let trimmed = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first(where: { $0.isLetter || $0.isNumber }) else { return nil }
        return String(first).uppercased()
    }

    var body: some View {
        Group {
            if let brand {
                Group {
                    if let uiImage = UIImage(named: "brand_\(brand.rawValue)") {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Canvas { context, canvasSize in
                            let scale = min(canvasSize.width, canvasSize.height) / BrandLogoRenderer.canvas
                            context.scaleBy(x: scale, y: scale)
                            BrandLogoRenderer.draw(brand, in: &context)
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
        let tint = CategoryPalette.color(for: category)
        return ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(tint.opacity(0.16))
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(tint.opacity(0.20), lineWidth: 0.5)
            if let initial = fallbackInitial {
                Text(initial)
                    .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
            } else {
                Image(systemName: category.systemImage)
                    .font(.system(size: size * 0.40, weight: .semibold))
                    .foregroundStyle(tint)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Renderizador vectorial

/// Dibuja cada marca en una cuadrícula normalizada de 100 × 100 con colores oficiales.
private enum BrandLogoRenderer {
    static let canvas: CGFloat = 100

    private static let heavyRounded = Font.system(size: 100, weight: .heavy, design: .rounded)
    private static let boldRounded = Font.system(size: 100, weight: .bold, design: .rounded)
    private static let serifHeavy = Font.system(size: 100, weight: .black, design: .serif)
    private static let white = Color.white

    // MARK: Entrada principal

    static func draw(_ brand: BrandLogoCatalog.Brand, in context: inout GraphicsContext) {
        switch brand {
        // Streaming y ocio
        case .netflix: drawNetflix(&context)
        case .hboMax: drawHBOMax(&context)
        case .disneyPlus: drawDisneyPlus(&context)
        case .primeVideo: drawPrimeVideo(&context)
        case .spotify: drawSpotify(&context)
        case .appleOne: drawAppleOne(&context)
        case .youtubePremium: drawYouTube(&context)
        case .dazn: drawDAZN(&context)
        case .filmin: drawFilmin(&context)
        case .playstationPlus: drawPlayStation(&context)
        case .xboxGamePass: drawXbox(&context)
        case .nintendo: drawNintendo(&context)
        case .audible: drawAudible(&context)

        // Cloud, hosting e IA
        case .ovh: drawOVH(&context)
        case .cloudflare: drawCloudflare(&context)
        case .hetzner: drawHetzner(&context)
        case .digitalOcean: drawDigitalOcean(&context)
        case .github: drawGitHub(&context)
        case .chatGPT: drawChatGPT(&context)
        case .claude: drawClaude(&context)
        case .gemini: drawGemini(&context)
        case .googleOne: drawGoogleOne(&context)
        case .dropbox: drawDropbox(&context)
        case .notion: drawNotion(&context)
        case .adobe: drawAdobe(&context)
        case .onePassword: drawOnePassword(&context)

        // Telecom y suministros (España)
        case .movistar: drawMovistar(&context)
        case .digi: drawDigi(&context)
        case .vodafone: drawVodafone(&context)
        case .orange: drawOrange(&context)
        case .pepephone: drawPepephone(&context)
        case .o2: drawO2(&context)
        case .lowi: drawLowi(&context)
        case .iberdrola: drawIberdrola(&context)
        case .endesa: drawEndesa(&context)
        case .naturgy: drawNaturgy(&context)
        case .repsol: drawRepsol(&context)

        // Otros
        case .basicFit: drawBasicFit(&context)
        case .vivaGym: drawVivaGym(&context)
        case .glovo: drawGlovo(&context)
        case .uberOne: drawUberOne(&context)
        case .mcdonalds: drawMcDonalds(&context)
        case .burgerKing: drawBurgerKing(&context)
        case .fosterHollywood: drawFostersHollywood(&context)
        case .kfc: drawKFC(&context)
        case .telepizza: drawTelepizza(&context)
        case .dominosPizza: drawDominoes(&context)
        case .starbucks: drawStarbucks(&context)
        case .tacoBell: drawTacoBell(&context)
        case .vips: drawVIPS(&context)
        case .cientoMontaditos: drawCientoMontaditos(&context)
        case .goikoGrill: drawGoikoGrill(&context)
        case .tagliatella: drawTagliatella(&context)
        case .popeyes: drawPopeyes(&context)
        case .fiveGuys: drawFiveGuys(&context)
        case .rodilla: drawRodilla(&context)
        case .mercadona: drawMercadona(&context)
        case .carrefour: drawCarrefour(&context)
        case .lidl: drawLidl(&context)
        case .aldi: drawAldi(&context)
        case .dia: drawDia(&context)
        case .alcampo: drawAlcampo(&context)
        case .hipercorte: drawHipercorte(&context)
        case .elcorteingles: drawElCorteIngles(&context)
        case .eroski: drawEroski(&context)
        case .consum: drawConsum(&context)
        case .ahorramas: drawAhorramas(&context)
        case .bonpreu: drawBonpreu(&context)
        case .bmSupermercados: drawBmSupermercados(&context)
        }
    }

    // MARK: - Streaming y ocio

    private static func drawNetflix(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1C1C1C, 0x080808)

        let redTop = Color(hex: 0xF6121D)
        let redBottom = Color(hex: 0xB20710)
        let ribbon = Gradient(colors: [redTop, redBottom])

        var leftBar = Path(CGRect(x: 27, y: 21, width: 14, height: 58))
        leftBar.addRect(CGRect(x: 59, y: 21, width: 14, height: 58))
        var diagonal = Path()
        diagonal.move(to: CGPoint(x: 27, y: 21))
        diagonal.addLine(to: CGPoint(x: 42, y: 21))
        diagonal.addLine(to: CGPoint(x: 73, y: 79))
        diagonal.addLine(to: CGPoint(x: 58, y: 79))
        diagonal.closeSubpath()
        diagonal.addPath(leftBar)
        context.fill(diagonal, with: .linearGradient(ribbon, startPoint: CGPoint(x: 50, y: 20), endPoint: CGPoint(x: 50, y: 82)))

        // Pliegue oscuro característico de la cinta.
        var fold = Path()
        fold.move(to: CGPoint(x: 27, y: 63))
        fold.addLine(to: CGPoint(x: 41, y: 55))
        fold.addLine(to: CGPoint(x: 41, y: 79))
        fold.addLine(to: CGPoint(x: 27, y: 79))
        fold.closeSubpath()
        context.fill(fold, with: .color(Color(hex: 0x7A050C).opacity(0.85)))

        var highlight = Path()
        highlight.move(to: CGPoint(x: 59, y: 21))
        highlight.addLine(to: CGPoint(x: 66, y: 21))
        highlight.addLine(to: CGPoint(x: 66, y: 45))
        highlight.closeSubpath()
        context.fill(highlight, with: .color(Color.white.opacity(0.08)))
    }

    private static func drawHBOMax(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x5A24B8, 0x12052E)
        let glow = Gradient(colors: [Color(hex: 0x8B5CF6).opacity(0.55), Color.clear])
        context.fill(
            Path(ellipseIn: CGRect(x: -10, y: -30, width: 120, height: 120)),
            with: .radialGradient(glow, center: CGPoint(x: 50, y: 34), startRadius: 0, endRadius: 62)
        )
        drawTextFitted("max", in: &context, center: CGPoint(x: 50, y: 52), width: 74, font: heavyRounded, color: white)
    }

    private static func drawDisneyPlus(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1D2F78, 0x040A2A)
        // Arco mágico sobre el wordmark.
        var arc = Path()
        arc.move(to: CGPoint(x: 21, y: 36))
        arc.addQuadCurve(to: CGPoint(x: 68, y: 31), control: CGPoint(x: 44, y: 17))
        context.stroke(arc, with: .color(Color(hex: 0x8FB8FF)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))

        drawTextFitted(
            "Disney+",
            in: &context,
            center: CGPoint(x: 50, y: 57),
            width: 82,
            font: serifHeavy.italic(),
            color: white
        )
        // Destello sutil.
        var sparkle = Path()
        sparkle.move(to: CGPoint(x: 82, y: 22))
        sparkle.addLine(to: CGPoint(x: 84.5, y: 28))
        sparkle.addLine(to: CGPoint(x: 90, y: 30))
        sparkle.addLine(to: CGPoint(x: 84.5, y: 32))
        sparkle.addLine(to: CGPoint(x: 82, y: 38))
        sparkle.addLine(to: CGPoint(x: 79.5, y: 32))
        sparkle.addLine(to: CGPoint(x: 74, y: 30))
        sparkle.addLine(to: CGPoint(x: 79.5, y: 28))
        sparkle.closeSubpath()
        context.fill(sparkle, with: .color(Color(hex: 0xBFD6FF).opacity(0.95)))
    }

    private static func drawPrimeVideo(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1F2D3A, 0x070C12)
        drawTextFitted("prime", in: &context, center: CGPoint(x: 50, y: 40), width: 72, font: heavyRounded, color: white)

        let blue = Color(hex: 0x00A8E1)
        var smile = Path()
        smile.move(to: CGPoint(x: 25, y: 59))
        smile.addQuadCurve(to: CGPoint(x: 72, y: 61), control: CGPoint(x: 48, y: 78))
        context.stroke(smile, with: .color(blue), style: StrokeStyle(lineWidth: 7, lineCap: .round))

        var arrow = Path()
        arrow.move(to: CGPoint(x: 68, y: 55))
        arrow.addLine(to: CGPoint(x: 86, y: 55))
        arrow.addLine(to: CGPoint(x: 75, y: 71))
        arrow.closeSubpath()
        context.fill(arrow, with: .color(blue))
        context.stroke(arrow, with: .color(blue), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
    }

    private static func drawSpotify(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1ED760, 0x169C45)
        let ink = Color(hex: 0x0B0B0B)

        var top = Path()
        top.move(to: CGPoint(x: 23, y: 41))
        top.addCurve(to: CGPoint(x: 82, y: 40), control1: CGPoint(x: 43, y: 28), control2: CGPoint(x: 65, y: 29))

        var middle = Path()
        middle.move(to: CGPoint(x: 21, y: 56))
        middle.addCurve(to: CGPoint(x: 82, y: 55), control1: CGPoint(x: 43, y: 43), control2: CGPoint(x: 66, y: 44))

        var bottom = Path()
        bottom.move(to: CGPoint(x: 24, y: 69))
        bottom.addCurve(to: CGPoint(x: 77, y: 69), control1: CGPoint(x: 43, y: 59), control2: CGPoint(x: 64, y: 60))

        let wave = StrokeStyle(lineWidth: 9.5, lineCap: .round)
        context.stroke(top, with: .color(ink), style: wave)
        context.stroke(middle, with: .color(ink), style: wave)
        context.stroke(bottom, with: .color(ink), style: wave)
    }

    private static func drawAppleOne(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xF8FBFF, 0xE1EDFF)
        let cloud = cloudPath(centerX: 50, centerY: 53, scale: 0.98)
        context.fill(
            cloud,
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0x2FA8FF), Color(hex: 0x0A66F5)]),
                startPoint: CGPoint(x: 40, y: 24),
                endPoint: CGPoint(x: 60, y: 82)
            )
        )
        drawTextFitted("+", in: &context, center: CGPoint(x: 78, y: 27), width: 20, font: heavyRounded, color: Color(hex: 0x0A66F5))
    }

    private static func drawYouTube(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFF2A2A, 0xCC0000)
        var play = Path()
        play.move(to: CGPoint(x: 40, y: 29))
        play.addLine(to: CGPoint(x: 75, y: 50))
        play.addLine(to: CGPoint(x: 40, y: 71))
        play.closeSubpath()
        context.fill(play, with: .color(white))
        context.stroke(play, with: .color(white), style: StrokeStyle(lineWidth: 10, lineJoin: .round))
    }

    private static func drawDAZN(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1A1A1A, 0x000000)
        drawTextFitted("DAZN", in: &context, center: CGPoint(x: 50, y: 46), width: 70, font: heavyRounded, color: white)
        context.fill(
            Path(roundedRect: CGRect(x: 33, y: 67, width: 34, height: 5), cornerRadius: 2.5),
            with: .color(Color(hex: 0xD9FF00))
        )
    }

    private static func drawFilmin(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x164A7A, 0x071C33)
        drawTextFitted("filmin", in: &context, center: CGPoint(x: 48, y: 51), width: 64, font: heavyRounded, color: white)
        context.fill(Path(ellipseIn: CGRect(x: 79, y: 56, width: 9, height: 9)), with: .color(Color(hex: 0x38BDF8)))
    }

    private static func drawPlayStation(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0078D7, 0x003087)
        drawTextFitted("PS", in: &context, center: CGPoint(x: 44, y: 53), width: 62, font: heavyRounded, color: white)
        let plus = StrokeStyle(lineWidth: 5.5, lineCap: .round)
        var horizontal = Path()
        horizontal.move(to: CGPoint(x: 68, y: 29))
        horizontal.addLine(to: CGPoint(x: 84, y: 29))
        var vertical = Path()
        vertical.move(to: CGPoint(x: 76, y: 21))
        vertical.addLine(to: CGPoint(x: 76, y: 37))
        context.stroke(horizontal, with: .color(white), style: plus)
        context.stroke(vertical, with: .color(white), style: plus)
    }

    private static func drawXbox(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x13A10E, 0x0B5E0B)
        drawTextFitted("X", in: &context, center: CGPoint(x: 50, y: 51), width: 54, font: heavyRounded, color: white)
        context.fill(Path(ellipseIn: CGRect(x: 69, y: 62, width: 12, height: 12)), with: .color(Color(hex: 0x9BF00B)))
    }

    private static func drawNintendo(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xE60012, 0xB8000E)
        drawTextFitted("N", in: &context, center: CGPoint(x: 50, y: 51), width: 48, font: heavyRounded, color: white)
    }

    private static func drawAudible(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xF8991C, 0xDD7700)
        drawGlyph("a", in: &context, center: CGPoint(x: 39, y: 53), fontSize: 62, font: heavyRounded, color: white, maxWidth: 44)
        let arcCenter = CGPoint(x: 55, y: 51)
        for (index, radius) in [CGFloat(10), 19, 28].enumerated() {
            var arc = Path()
            arc.addArc(
                center: arcCenter,
                radius: radius,
                startAngle: .degrees(-40 + Double(index)),
                endAngle: .degrees(40 - Double(index)),
                clockwise: false
            )
            context.stroke(arc, with: .color(white), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }

    // MARK: - Cloud, hosting e IA

    private static func drawOVH(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xF7FAFF, 0xE2ECFF)
        let blue = Color(hex: 0x0050D1)
        let cloud = cloudPath(centerX: 50, centerY: 51, scale: 0.96)
        context.fill(
            cloud,
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0x1E7BFF), blue]),
                startPoint: CGPoint(x: 40, y: 20),
                endPoint: CGPoint(x: 60, y: 82)
            )
        )
        drawTextFitted("ovh", in: &context, center: CGPoint(x: 52, y: 63), width: 34, font: heavyRounded, color: white)
        drawTextFitted("cloud", in: &context, center: CGPoint(x: 50, y: 90), width: 34, font: boldRounded, color: blue)
    }

    private static func drawCloudflare(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFFFFFF, 0xF1F4F9)
        // Nube trasera (naranja claro).
        context.fill(
            cloudPath(centerX: 56, centerY: 48, scale: 0.82),
            with: .color(Color(hex: 0xFAAE40))
        )
        // Nube delantera (naranja Cloudflare).
        context.fill(
            cloudPath(centerX: 46, centerY: 58, scale: 0.86),
            with: .color(Color(hex: 0xF38020))
        )
    }

    private static func drawHetzner(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xD50C2D, 0xA30A22)
        drawTextFitted("H", in: &context, center: CGPoint(x: 50, y: 51), width: 50, font: heavyRounded, color: white)
        context.fill(Path(CGRect(x: 66, y: 68, width: 14, height: 5)), with: .color(Color.white.opacity(0.55)))
    }

    private static func drawDigitalOcean(_ context: inout GraphicsContext) {
        let blue = Color(hex: 0x0080FF)
        fillBackground(&context, 0x0080FF, 0x0080FF)
        let ringOuter = Path(ellipseIn: CGRect(x: 30, y: 16, width: 48, height: 48))
        let ringInner = Path(ellipseIn: CGRect(x: 43, y: 29, width: 22, height: 22))
        context.fill(ringOuter, with: .color(white))
        context.fill(ringInner, with: .color(blue))
        context.fill(Path(ellipseIn: CGRect(x: 25, y: 61, width: 16, height: 16)), with: .color(white))
        context.fill(Path(CGRect(x: 20, y: 81, width: 11, height: 11)), with: .color(white))
    }

    private static func drawGitHub(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x2B3137, 0x0D1117)
        let ink = Color(hex: 0xF5F5F5)

        // Orejas.
        var ears = Path()
        ears.move(to: CGPoint(x: 27, y: 37))
        ears.addLine(to: CGPoint(x: 29, y: 11))
        ears.addLine(to: CGPoint(x: 46, y: 23))
        ears.closeSubpath()
        ears.move(to: CGPoint(x: 73, y: 37))
        ears.addLine(to: CGPoint(x: 71, y: 11))
        ears.addLine(to: CGPoint(x: 54, y: 23))
        ears.closeSubpath()
        context.fill(ears, with: .color(ink))

        // Cabeza y cuerpo.
        var body = Path()
        body.addEllipse(in: CGRect(x: 25, y: 21, width: 50, height: 43))
        body.addRoundedRect(in: CGRect(x: 35, y: 54, width: 30, height: 27), cornerSize: CGSize(width: 13, height: 13))
        context.fill(body, with: .color(ink))

        // Patas.
        context.fill(Path(roundedRect: CGRect(x: 32, y: 70, width: 12, height: 15), cornerRadius: 5), with: .color(ink))
        context.fill(Path(roundedRect: CGRect(x: 56, y: 70, width: 12, height: 15), cornerRadius: 5), with: .color(ink))

        // Cola.
        var tail = Path()
        tail.move(to: CGPoint(x: 37, y: 75))
        tail.addCurve(to: CGPoint(x: 29, y: 49), control1: CGPoint(x: 18, y: 78), control2: CGPoint(x: 16, y: 55))
        context.stroke(tail, with: .color(ink), style: StrokeStyle(lineWidth: 6.5, lineCap: .round))

        // Orejas interiores para dar carácter de Octocat.
        var innerEars = Path()
        innerEars.move(to: CGPoint(x: 32, y: 30))
        innerEars.addLine(to: CGPoint(x: 33, y: 19))
        innerEars.addLine(to: CGPoint(x: 41, y: 25))
        innerEars.closeSubpath()
        innerEars.move(to: CGPoint(x: 68, y: 30))
        innerEars.addLine(to: CGPoint(x: 67, y: 19))
        innerEars.addLine(to: CGPoint(x: 59, y: 25))
        innerEars.closeSubpath()
        context.fill(innerEars, with: .color(Color(hex: 0x161B22)))
    }

    private static func drawChatGPT(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x14B08A, 0x0B7F62)
        let ink = Color(hex: 0xFFFFFF)
        for index in 0..<6 {
            let angle = Angle.degrees(Double(index) * 60)
            context.drawLayer { layer in
                layer.translateBy(x: 50, y: 50)
                layer.rotate(by: angle)
                let loop = Path(roundedRect: CGRect(x: -8, y: -37, width: 18, height: 38), cornerRadius: 9, style: .continuous)
                layer.stroke(loop, with: .color(ink), style: StrokeStyle(lineWidth: 6.5, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private static func drawClaude(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xE08462, 0xC4633F)
        let cream = Color(hex: 0xFFF6EF)
        for index in 0..<12 {
            let angle = Double(index) * 30.0 * .pi / 180
            let even = index.isMultiple(of: 2)
            let inner: CGFloat = even ? 7 : 10
            let outer: CGFloat = even ? 33 : 26
            var ray = Path()
            ray.move(to: CGPoint(x: 50 + cos(angle) * inner, y: 50 + sin(angle) * inner))
            ray.addLine(to: CGPoint(x: 50 + cos(angle) * outer, y: 50 + sin(angle) * outer))
            context.stroke(ray, with: .color(cream), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
        }
        context.fill(Path(ellipseIn: CGRect(x: 45, y: 45, width: 10, height: 10)), with: .color(cream))
    }

    private static func drawGemini(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x1A73E8, 0x1565C0)
        let white = Color.white
        // Simple "G" monograma para Gemini
        drawGlyph("G", in: &context, center: CGPoint(x: 50, y: 50), fontSize: 68, font: heavyRounded, color: white, maxWidth: 44)
    }

    private static func drawGoogleOne(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFFFFFF, 0xF1F5FB)
        let dots: [(CGPoint, UInt32)] = [
            (CGPoint(x: 23, y: 23), 0xEA4335),
            (CGPoint(x: 77, y: 23), 0xFBBC04),
            (CGPoint(x: 23, y: 77), 0x34A853),
            (CGPoint(x: 77, y: 77), 0x4285F4)
        ]
        for (center, hex) in dots {
            context.fill(Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)), with: .color(Color(hex: hex)))
        }
        drawGlyph("1", in: &context, center: CGPoint(x: 50, y: 52), fontSize: 68, font: heavyRounded, color: Color(hex: 0x1A73E8), maxWidth: 46)
    }

    private static func drawDropbox(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0061FF, 0x0042B8)
        let diamonds: [(CGFloat, CGFloat)] = [(25, 24), (75, 24), (25, 55), (75, 55), (50, 76)]
        var mark = Path()
        for (cx, cy) in diamonds {
            mark.addPath(diamondPath(cx: cx, cy: cy, rx: 24, ry: 15.5))
        }
        context.fill(mark, with: .color(white))
    }

    private static func drawNotion(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFFFFFF, 0xF3F3F1)
        let ink = Color(hex: 0x141414)
        let frame = Path(roundedRect: CGRect(x: 17, y: 17, width: 66, height: 66), cornerRadius: 12, style: .continuous)
        context.stroke(frame, with: .color(ink), style: StrokeStyle(lineWidth: 4.5, lineJoin: .round))
        drawGlyph("N", in: &context, center: CGPoint(x: 50, y: 52), fontSize: 58, font: serifHeavy, color: ink, maxWidth: 38)
    }

    private static func drawAdobe(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFA0F00, 0xCC0900)
        var mark = Path()
        mark.move(to: CGPoint(x: 50, y: 17))
        mark.addLine(to: CGPoint(x: 86, y: 83))
        mark.addLine(to: CGPoint(x: 67, y: 83))
        mark.addLine(to: CGPoint(x: 50, y: 49))
        mark.addLine(to: CGPoint(x: 33, y: 83))
        mark.addLine(to: CGPoint(x: 14, y: 83))
        mark.closeSubpath()
        context.fill(mark, with: .color(white))
    }

    private static func drawOnePassword(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0F6FE0, 0x0345A3)
        context.stroke(
            Path(ellipseIn: CGRect(x: 17, y: 17, width: 66, height: 66)),
            with: .color(Color.white.opacity(0.30)),
            style: StrokeStyle(lineWidth: 3.5)
        )
        context.fill(Path(ellipseIn: CGRect(x: 37, y: 28, width: 26, height: 26)), with: .color(white))
        var stem = Path()
        stem.move(to: CGPoint(x: 43, y: 48))
        stem.addLine(to: CGPoint(x: 57, y: 48))
        stem.addLine(to: CGPoint(x: 64, y: 75))
        stem.addLine(to: CGPoint(x: 36, y: 75))
        stem.closeSubpath()
        context.fill(stem, with: .color(white))
        context.stroke(stem, with: .color(white), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
    }

    // MARK: - Telecom y suministros (España)

    private static func drawMovistar(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x14A7F5, 0x0076C9)
        drawGlyph("M", in: &context, center: CGPoint(x: 50, y: 39), fontSize: 50, font: heavyRounded, color: white, maxWidth: 54)
        drawTextFitted("movistar", in: &context, center: CGPoint(x: 50, y: 78), width: 66, font: boldRounded, color: white)
    }

    private static func drawDigi(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xF01424, 0xB80410)
        drawTextFitted("digi", in: &context, center: CGPoint(x: 50, y: 51), width: 70, font: heavyRounded, color: white)
    }

    private static func drawVodafone(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xE60000, 0xBD0000)
        context.fill(Path(ellipseIn: CGRect(x: 31, y: 23, width: 38, height: 38)), with: .color(white))
        var tail = Path()
        tail.move(to: CGPoint(x: 61, y: 54))
        tail.addQuadCurve(to: CGPoint(x: 43, y: 78), control: CGPoint(x: 63, y: 71))
        context.stroke(tail, with: .color(white), style: StrokeStyle(lineWidth: 11, lineCap: .round))
    }

    private static func drawOrange(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFF8500, 0xE06200)
        drawTextFitted("orange", in: &context, center: CGPoint(x: 50, y: 51), width: 78, font: heavyRounded, color: white)
    }

    private static func drawPepephone(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFFD60A, 0xF2B900)
        drawTextFitted("pepe", in: &context, center: CGPoint(x: 49, y: 52), width: 62, font: heavyRounded, color: Color(hex: 0x141414))
        context.fill(Path(ellipseIn: CGRect(x: 78, y: 58, width: 10, height: 10)), with: .color(Color(hex: 0x141414)))
    }

    private static func drawO2(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0A2AB8, 0x00127A)
        drawTextFitted("O2", in: &context, center: CGPoint(x: 48, y: 53), width: 64, font: heavyRounded, color: white)
        context.fill(Path(ellipseIn: CGRect(x: 77, y: 20, width: 10, height: 10)), with: .color(Color.white.opacity(0.85)))
        context.fill(Path(ellipseIn: CGRect(x: 68, y: 12, width: 5, height: 5)), with: .color(Color.white.opacity(0.6)))
    }

    private static func drawLowi(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xB8EC00, 0x98CC00)
        drawTextFitted("lowi", in: &context, center: CGPoint(x: 50, y: 52), width: 64, font: heavyRounded, color: Color(hex: 0x12240F))
    }

    private static func drawIberdrola(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x00B45A, 0x008A42)
        var leaf = Path()
        leaf.move(to: CGPoint(x: 34, y: 36))
        leaf.addQuadCurve(to: CGPoint(x: 65, y: 18), control: CGPoint(x: 39, y: 13))
        leaf.addQuadCurve(to: CGPoint(x: 34, y: 36), control: CGPoint(x: 60, y: 38))
        leaf.closeSubpath()
        context.fill(leaf, with: .color(Color.white.opacity(0.95)))
        var stem = Path()
        stem.move(to: CGPoint(x: 36, y: 35))
        stem.addLine(to: CGPoint(x: 30, y: 42))
        context.stroke(stem, with: .color(Color.white.opacity(0.95)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        drawTextFitted("iberdrola", in: &context, center: CGPoint(x: 50, y: 62), width: 78, font: boldRounded, color: white)
    }

    private static func drawEndesa(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0074C8, 0x003B85)
        var star = Path()
        star.move(to: CGPoint(x: 50, y: 12))
        star.addLine(to: CGPoint(x: 54, y: 25))
        star.addLine(to: CGPoint(x: 67, y: 29))
        star.addLine(to: CGPoint(x: 54, y: 33))
        star.addLine(to: CGPoint(x: 50, y: 46))
        star.addLine(to: CGPoint(x: 46, y: 33))
        star.addLine(to: CGPoint(x: 33, y: 29))
        star.addLine(to: CGPoint(x: 46, y: 25))
        star.closeSubpath()
        context.fill(star, with: .color(Color(hex: 0xA9DBFF)))
        drawTextFitted("endesa", in: &context, center: CGPoint(x: 50, y: 63), width: 76, font: boldRounded, color: white)
    }

    private static func drawNaturgy(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x0A5AC8, 0x00327C)
        drawGlyph("n", in: &context, center: CGPoint(x: 45, y: 53), fontSize: 62, font: heavyRounded, color: white, maxWidth: 46)
        context.fill(Path(ellipseIn: CGRect(x: 66, y: 28, width: 17, height: 17)), with: .color(Color(hex: 0xFF8A00)))
    }

    private static func drawRepsol(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFF7A1A, 0xDC4E00)
        drawTextFitted("Repsol", in: &context, center: CGPoint(x: 50, y: 52), width: 76, font: heavyRounded, color: white)
        var arc = Path()
        arc.move(to: CGPoint(x: 24, y: 70))
        arc.addQuadCurve(to: CGPoint(x: 76, y: 70), control: CGPoint(x: 50, y: 82))
        context.stroke(arc, with: .color(Color(hex: 0xFFD200)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
    }

    // MARK: - Otros

    private static func drawBasicFit(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFF6B00, 0xDE4800)
        drawTextFitted("BF", in: &context, center: CGPoint(x: 50, y: 51), width: 60, font: heavyRounded, color: white)
    }

    private static func drawVivaGym(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x00B45F, 0x008A49)
        drawTextFitted("VG", in: &context, center: CGPoint(x: 50, y: 51), width: 58, font: heavyRounded, color: white)
    }

    private static func drawGlovo(_ context: inout GraphicsContext) {
        fillBackground(&context, 0xFFD100, 0xF2B800)
        drawTextFitted("Glovo", in: &context, center: CGPoint(x: 50, y: 52), width: 70, font: heavyRounded, color: Color(hex: 0x141414))
    }

    private static func drawUberOne(_ context: inout GraphicsContext) {
        fillBackground(&context, 0x141414, 0x000000)
        drawTextFitted("Uber", in: &context, center: CGPoint(x: 50, y: 40), width: 64, font: boldRounded, color: white)
        drawTextFitted("One", in: &context, center: CGPoint(x: 50, y: 67), width: 42, font: heavyRounded, color: Color(hex: 0x06C167))
    }

    // MARK: - Supermercados España

    private static func drawMercadona(_ context: inout GraphicsContext) {
        // Verde #007A33 con acento naranja #F97316 / blanco M
        fillBackground(&context, 0x007A33, 0x005A23)
        drawTextFitted("M", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
        // Acento naranja simple: barra inferior
        var accent = Path()
        accent.move(to: CGPoint(x: 20, y: 70))
        accent.addLine(to: CGPoint(x: 80, y: 70))
        context.fill(accent, with: .color(Color(hex: 0xF97316)))
    }

    private static func drawCarrefour(_ context: inout GraphicsContext) {
        // Rombo bicolor azul #004E9A y rojo #E4002B sobre blanco/azul
        fillBackground(&context, 0x004E9A, 0xFFFFFF)
        // Rombo rojo
        var redDiamond = Path()
        redDiamond.move(to: CGPoint(x: 50, y: 10))
        redDiamond.addLine(to: CGPoint(x: 90, y: 50))
        redDiamond.addLine(to: CGPoint(x: 50, y: 90))
        redDiamond.addLine(to: CGPoint(x: 10, y: 50))
        redDiamond.closeSubpath()
        context.fill(redDiamond, with: .color(Color(hex: 0xE4002B)))
        // Rombo azul detrás
        var blueDiamond = Path()
        blueDiamond.move(to: CGPoint(x: 50, y: 20))
        blueDiamond.addLine(to: CGPoint(x: 80, y: 50))
        blueDiamond.addLine(to: CGPoint(x: 50, y: 80))
        blueDiamond.addLine(to: CGPoint(x: 20, y: 50))
        blueDiamond.closeSubpath()
        context.fill(blueDiamond, with: .color(Color(hex: 0x004E9A)))
        // Superposición: solo rojo visible en la parte inferior, azul en superior
        // Efecto: dibujar rojo primero, luego azul con alpha en zonas
        var overlap = Path()
        overlap.move(to: CGPoint(x: 50, y: 10))
        overlap.addLine(to: CGPoint(x: 90, y: 50))
        overlap.addLine(to: CGPoint(x: 50, y: 90))
        overlap.addLine(to: CGPoint(x: 10, y: 50))
        overlap.closeSubpath()
        context.fill(overlap, with: .color(Color(hex: 0xE4002B).opacity(0.8)))
    }

    private static func drawLidl(_ context: inout GraphicsContext) {
        // Azul #0050AA con círculo amarillo #FFF000 y aro rojo #E60A14
        fillBackground(&context, 0x0050AA, 0x0050AA)
        // Círculo amarillo
        let yellowCircle = Path(ellipseIn: CGRect(x: 25, y: 25, width: 50, height: 50))
        context.fill(yellowCircle, with: .color(Color(hex: 0xFFF000)))
        // Aro rojo delgado
        context.stroke(Path(ellipseIn: CGRect(x: 25, y: 25, width: 50, height: 50)), with: .color(Color(hex: 0xE60A14)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        drawTextFitted("L", in: &context, center: CGPoint(x: 50, y: 75), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawAldi(_ context: inout GraphicsContext) {
        // Azul marino #001E62 con franjas azul cielo #00B2E3 y naranja #FF6600
        fillBackground(&context, 0x001E62, 0x001E62)
        // Franja superior azul cielo
        var topStripe = Path()
        topStripe.move(to: CGPoint(x: 0, y: 25))
        topStripe.addLine(to: CGPoint(x: 100, y: 25))
        context.fill(topStripe, with: .color(Color(hex: 0x00B2E3)))
        // Franja inferior naranja
        var bottomStripe = Path()
        bottomStripe.move(to: CGPoint(x: 0, y: 75))
        bottomStripe.addLine(to: CGPoint(x: 100, y: 75))
        context.fill(bottomStripe, with: .color(Color(hex: 0xFF6600)))
        drawTextFitted("A", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawDia(_ context: inout GraphicsContext) {
        // Rojo #D71920 con símbolo blanco
        fillBackground(&context, 0xD71920, 0xC00000)
        // Texto "Dia" en blanco grande
        drawTextFitted("DIA", in: &context, center: CGPoint(x: 50, y: 55), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawAlcampo(_ context: inout GraphicsContext) {
        // Rojo #E2001A + verde #009A44 con A estilizada
        fillBackground(&context, 0xE2001A, 0x009A44)
        // A estilizada: combinación de líneas
        var aPath = Path()
        aPath.move(to: CGPoint(x: 30, y: 50))
        aPath.addLine(to: CGPoint(x: 30, y: 30))
        aPath.addLine(to: CGPoint(x: 45, y: 30))
        aPath.addLine(to: CGPoint(x: 45, y: 42))
        aPath.addLine(to: CGPoint(x: 30, y: 42))
        aPath.addLine(to: CGPoint(x: 30, y: 50))
        aPath.move(to: CGPoint(x: 50, y: 50))
        aPath.addLine(to: CGPoint(x: 50, y: 30))
        aPath.addLine(to: CGPoint(x: 65, y: 30))
        aPath.addLine(to: CGPoint(x: 65, y: 42))
        aPath.addLine(to: CGPoint(x: 50, y: 42))
        aPath.addLine(to: CGPoint(x: 50, y: 50))
        aPath.move(to: CGPoint(x: 70, y: 50))
        aPath.addLine(to: CGPoint(x: 70, y: 30))
        aPath.addLine(to: CGPoint(x: 85, y: 30))
        aPath.addLine(to: CGPoint(x: 85, y: 42))
        aPath.addLine(to: CGPoint(x: 70, y: 42))
        aPath.addLine(to: CGPoint(x: 70, y: 50))
        context.fill(aPath, with: .color(Color.white))
        drawTextFitted("A", in: &context, center: CGPoint(x: 50, y: 70), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawHipercorte(_ context: inout GraphicsContext) {
        // Verde #006838 con triángulo/hoja blanca
        fillBackground(&context, 0x006838, 0x005828)
        // Triángulo/hoja blanca arriba
        var leaf = Path()
        leaf.move(to: CGPoint(x: 50, y: 10))
        leaf.addLine(to: CGPoint(x: 5, y: 50))
        leaf.addLine(to: CGPoint(x: 95, y: 50))
        leaf.closeSubpath()
        context.fill(leaf, with: .color(Color.white))
        drawTextFitted("Hipercorte", in: &context, center: CGPoint(x: 50, y: 50), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawElCorteIngles(_ context: inout GraphicsContext) {
        // Mismo que Hipercorte
        drawHipercorte(&context)
    }

    private static func drawEroski(_ context: inout GraphicsContext) {
        // Rojo #E30613 con E estilizada
        fillBackground(&context, 0xE30613, 0xB80000)
        // E estilizada
        var ePath = Path()
        ePath.move(to: CGPoint(x: 30, y: 50))
        ePath.addLine(to: CGPoint(x: 30, y: 30))
        ePath.addLine(to: CGPoint(x: 45, y: 35))
        ePath.addLine(to: CGPoint(x: 45, y: 45))
        ePath.addLine(to: CGPoint(x: 30, y: 50))
        ePath.move(to: CGPoint(x: 50, y: 50))
        ePath.addLine(to: CGPoint(x: 50, y: 30))
        ePath.addLine(to: CGPoint(x: 65, y: 35))
        ePath.addLine(to: CGPoint(x: 65, y: 45))
        ePath.addLine(to: CGPoint(x: 50, y: 50))
        ePath.move(to: CGPoint(x: 70, y: 50))
        ePath.addLine(to: CGPoint(x: 70, y: 30))
        ePath.addLine(to: CGPoint(x: 85, y: 35))
        ePath.addLine(to: CGPoint(x: 85, y: 45))
        ePath.addLine(to: CGPoint(x: 70, y: 50))
        context.fill(ePath, with: .color(Color.white))
        drawTextFitted("Eroski", in: &context, center: CGPoint(x: 50, y: 55), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawConsum(_ context: inout GraphicsContext) {
        // Naranja #F26522 + azul #00529B con C
        fillBackground(&context, 0xF26522, 0x00529B)
        // C estilizada
        var cPath = Path()
        cPath.move(to: CGPoint(x: 30, y: 50))
        cPath.addLine(to: CGPoint(x: 30, y: 30))
        cPath.addQuadCurve(to: CGPoint(x: 45, y: 35), control: CGPoint(x: 38, y: 30))
        cPath.addLine(to: CGPoint(x: 45, y: 55))
        cPath.addQuadCurve(to: CGPoint(x: 30, y: 50), control: CGPoint(x: 38, y: 55))
        cPath.closeSubpath()
        context.fill(cPath, with: .color(Color.white))
        drawTextFitted("Consum", in: &context, center: CGPoint(x: 50, y: 55), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawAhorramas(_ context: inout GraphicsContext) {
        // Verde #007A33 + amarillo #FFD100 con A
        fillBackground(&context, 0x007A33, 0x336600)
        // A estilizada
        var aPath = Path()
        aPath.move(to: CGPoint(x: 30, y: 50))
        aPath.addLine(to: CGPoint(x: 30, y: 30))
        aPath.addLine(to: CGPoint(x: 45, y: 30))
        aPath.addLine(to: CGPoint(x: 45, y: 42))
        aPath.addLine(to: CGPoint(x: 30, y: 42))
        aPath.addLine(to: CGPoint(x: 30, y: 50))
        aPath.move(to: CGPoint(x: 50, y: 50))
        aPath.addLine(to: CGPoint(x: 50, y: 30))
        aPath.addLine(to: CGPoint(x: 65, y: 30))
        aPath.addLine(to: CGPoint(x: 65, y: 42))
        aPath.addLine(to: CGPoint(x: 50, y: 42))
        aPath.addLine(to: CGPoint(x: 50, y: 50))
        aPath.move(to: CGPoint(x: 70, y: 50))
        aPath.addLine(to: CGPoint(x: 70, y: 30))
        aPath.addLine(to: CGPoint(x: 85, y: 30))
        aPath.addLine(to: CGPoint(x: 85, y: 42))
        aPath.addLine(to: CGPoint(x: 70, y: 42))
        aPath.addLine(to: CGPoint(x: 70, y: 50))
        context.fill(aPath, with: .color(Color.white))
        drawTextFitted("Ahorramas", in: &context, center: CGPoint(x: 50, y: 55), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawBonpreu(_ context: inout GraphicsContext) {
        // Naranja #EC6608 con B
        fillBackground(&context, 0xEC6608, 0xB84000)
        // B estilizada
        var bPath = Path()
        bPath.move(to: CGPoint(x: 30, y: 50))
        bPath.addLine(to: CGPoint(x: 30, y: 30))
        bPath.addLine(to: CGPoint(x: 45, y: 30))
        bPath.addLine(to: CGPoint(x: 45, y: 20))
        bPath.addLine(to: CGPoint(x: 30, y: 20))
        bPath.addLine(to: CGPoint(x: 30, y: 30))
        bPath.move(to: CGPoint(x: 50, y: 50))
        bPath.addLine(to: CGPoint(x: 50, y: 30))
        bPath.addLine(to: CGPoint(x: 65, y: 30))
        bPath.addLine(to: CGPoint(x: 65, y: 20))
        bPath.addLine(to: CGPoint(x: 50, y: 20))
        bPath.addLine(to: CGPoint(x: 50, y: 30))
        bPath.move(to: CGPoint(x: 70, y: 50))
        bPath.addLine(to: CGPoint(x: 70, y: 30))
        bPath.addLine(to: CGPoint(x: 85, y: 30))
        bPath.addLine(to: CGPoint(x: 85, y: 20))
        bPath.addLine(to: CGPoint(x: 70, y: 20))
        bPath.addLine(to: CGPoint(x: 70, y: 30))
        context.fill(bPath, with: .color(Color.white))
        drawTextFitted("Bonpreu", in: &context, center: CGPoint(x: 50, y: 55), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawBmSupermercados(_ context: inout GraphicsContext) {
        // Verde #00843D con BM
        fillBackground(&context, 0x00843D, 0x006E35)
        drawTextFitted("BM", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
    }

    // MARK: - Marcas de restaurantes y cafeterías (España)

    private static func drawMcDonalds(_ context: inout GraphicsContext) {
        // Fondos rojo y dorado de McDonald's
        fillBackground(&context, 0xDA291C, 0xFFC72C)

        // Arcos dorados simples: dos rectángulos superiores
        let topArcLeft = Path(CGRect(x: 23, y: 22, width: 25, height: 12))
        let topArcRight = Path(CGRect(x: 52, y: 22, width: 25, height: 12))
        context.fill(topArcLeft, with: .color(Color.white.opacity(0.9)))
        context.fill(topArcRight, with: .color(Color.white.opacity(0.9)))

        // Arco inferior más grueso
        var bottomArc = Path()
        bottomArc.move(to: CGPoint(x: 23, y: 72))
        bottomArc.addLine(to: CGPoint(x: 77, y: 72))
        bottomArc.addLine(to: CGPoint(x: 77, y: 84))
        bottomArc.addLine(to: CGPoint(x: 23, y: 84))
        bottomArc.closeSubpath()
        context.fill(bottomArc, with: .color(Color.white.opacity(0.9)))

        // Texto "McDonald's" o monograma
        drawTextFitted("McDonald's", in: &context, center: CGPoint(x: 50, y: 50), width: 80, font: heavyRounded, color: Color(hex: 0x1A1A1A))
    }

    private static func drawBurgerKing(_ context: inout GraphicsContext) {
        // Fondos crema/naranja de Burger King
        fillBackground(&context, 0xF5EBDC, 0xFF8732)

        // Monograma "BK" estilizado
        var bkPath = Path()
        bkPath.move(to: CGPoint(x: 25, y: 50))
        bkPath.addLine(to: CGPoint(x: 25, y: 35))
        bkPath.addLine(to: CGPoint(x: 40, y: 35))
        bkPath.addLine(to: CGPoint(x: 40, y: 50))
        bkPath.move(to: CGPoint(x: 60, y: 50))
        bkPath.addLine(to: CGPoint(x: 60, y: 35))
        bkPath.addLine(to: CGPoint(x: 75, y: 35))
        bkPath.addLine(to: CGPoint(x: 75, y: 50))
        context.fill(bkPath, with: .color(Color(hex: 0xD62300)))

        // Texto "Burger King" o complemento
        drawTextFitted("BK", in: &context, center: CGPoint(x: 50, y: 72), width: 60, font: heavyRounded, color: Color(hex: 0xD62300))
    }

    private static func drawFostersHollywood(_ context: inout GraphicsContext) {
        // Fondos azul marino y rojo de Foster's Hollywood
        fillBackground(&context, 0x0F2C59, 0xC8102E)

        // Monograma "FH"
        var fhPath = Path()
        fhPath.move(to: CGPoint(x: 30, y: 50))
        fhPath.addLine(to: CGPoint(x: 70, y: 50))
        fhPath.move(to: CGPoint(x: 50, y: 35))
        fhPath.addLine(to: CGPoint(x: 50, y: 65))
        context.fill(Path(ellipseIn: CGRect(x: 48, y: 48, width: 4, height: 4)), with: .color(Color.white))
        context.fill(Path(ellipseIn: CGRect(x: 52, y: 48, width: 4, height: 4)), with: .color(Color.white))
        drawTextFitted("FH", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawKFC(_ context: inout GraphicsContext) {
        // Fondos rojo y blanco de KFC
        fillBackground(&context, 0xE4002B, 0xFFFFFF)

        // Monograma "KFC" con franjas verticales
        let stripeLeft = Path(CGRect(x: 10, y: 20, width: 8, height: 60))
        let stripeRight = Path(CGRect(x: 82, y: 20, width: 8, height: 60))
        let stripeCenter = Path(CGRect(x: 46, y: 20, width: 8, height: 60))
        context.fill(stripeLeft, with: .color(Color.white))
        context.fill(stripeRight, with: .color(Color.white))
        context.fill(stripeCenter, with: .color(Color.white))

        // Monograma "KFC"
        drawTextFitted("KFC", in: &context, center: CGPoint(x: 50, y: 50), width: 70, font: heavyRounded, color: Color(hex: 0xE4002B))
    }

    private static func drawTelepizza(_ context: inout GraphicsContext) {
        // Fondos rojo de Telepizza
        fillBackground(&context, 0xE30613, 0xE30613)

        // Monograma "TP"
        drawTextFitted("TP", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawDominoes(_ context: inout GraphicsContext) {
        // Colores azul y rojo de Domino's Pizza (estilo ficha dominó)
        fillBackground(&context, 0x006491, 0xE31837)

        // Patrón de ficha dominó: líneas que simularan los puntos
        // Borde superior grueso
        var topBorder = Path()
        topBorder.move(to: CGPoint(x: 0, y: 0))
        topBorder.addLine(to: CGPoint(x: 100, y: 0))
        context.fill(topBorder, with: .color(Color.red))

        // Monograma o texto
        drawTextFitted("Domino's", in: &context, center: CGPoint(x: 50, y: 55), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawStarbucks(_ context: inout GraphicsContext) {
        // Verde y blanco de Starbucks
        fillBackground(&context, 0x00704A, 0xFFFFFF)

        // Estrella/círculo de Starbucks mediante capas concéntricas
        let circle1 = Path(ellipseIn: CGRect(x: 25, y: 25, width: 50, height: 50))
        let circle2 = Path(ellipseIn: CGRect(x: 15, y: 15, width: 70, height: 70))
        context.fill(circle1, with: .color(Color.white))
        context.fill(circle2, with: .color(Color.white.opacity(0)))

        // Estrella de 5 puntas
        var star = Path()
        star.move(to: CGPoint(x: 50, y: 15))
        star.addLine(to: CGPoint(x: 63, y: 32))
        star.addLine(to: CGPoint(x: 79, y: 38))
        star.addLine(to: CGPoint(x: 68, y: 56))
        star.addLine(to: CGPoint(x: 50, y: 44))
        star.addLine(to: CGPoint(x: 32, y: 56))
        star.addLine(to: CGPoint(x: 41, y: 38))
        star.addLine(to: CGPoint(x: 32, y: 32))
        star.closeSubpath()
        context.fill(star, with: .color(Color(hex: 0x00704A)))
    }

    private static func drawTacoBell(_ context: inout GraphicsContext) {
        // Morado y blanco de Taco Bell
        fillBackground(&context, 0x702082, 0xE0D6F0)

        // Campana estilizada (simbolo simplificado de Taco Bell)
        var bell = Path()
        bell.move(to: CGPoint(x: 50, y: 80))
        bell.addLine(to: CGPoint(x: 50, y: 20))
        bell.addLine(to: CGPoint(x: 65, y: 35))
        bell.addLine(to: CGPoint(x: 85, y: 20))
        bell.addLine(to: CGPoint(x: 85, y: 10))
        bell.addLine(to: CGPoint(x: 50, y: 45))
        bell.addLine(to: CGPoint(x: 15, y: 10))
        bell.addLine(to: CGPoint(x: -5, y: 20))
        bell.addLine(to: CGPoint(x: 50, y: 80))
        context.fill(bell, with: .color(Color.white.opacity(0.8)))

        // Texto "Taco Bell"
        drawTextFitted("Taco Bell", in: &context, center: CGPoint(x: 50, y: 60), width: 90, font: heavyRounded, color: Color(hex: 0x702082))
    }

    private static func drawVIPS(_ context: inout GraphicsContext) {
        // Rojo de VIPS
        fillBackground(&context, 0xD71920, 0xA0141A)

        // Monograma "VIPS"
        drawTextFitted("VIPS", in: &context, center: CGPoint(x: 50, y: 50), width: 70, font: heavyRounded, color: Color.white)
    }

    private static func drawCientoMontaditos(_ context: inout GraphicsContext) {
        // Rojo/granate de 100 Montaditos
        fillBackground(&context, 0x8B1E24, 0x5A0E16)

        // Monograma "100M"
        drawTextFitted("100M", in: &context, center: CGPoint(x: 50, y: 50), width: 50, font: heavyRounded, color: Color.white)
    }

    private static func drawGoikoGrill(_ context: inout GraphicsContext) {
        // Negro con blanco/rojo de Goiko Grill
        fillBackground(&context, 0x111827, 0x111827)

        // Texto "GOIKO" en rojo blanco
        drawTextFitted("GOIKO", in: &context, center: CGPoint(x: 50, y: 50), width: 80, font: heavyRounded, color: Color.white)
    }

    private static func drawTagliatella(_ context: inout GraphicsContext) {
        // Burdeos de Tagliatella
        fillBackground(&context, 0x7C1D24, 0x4A121D)

        // Monograma "LT"
        drawTextFitted("LT", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawPopeyes(_ context: inout GraphicsContext) {
        // Naranja de Popeyes
        fillBackground(&context, 0xFF6B00, 0xFF6B00)

        // Monograma "P"
        drawTextFitted("P", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawFiveGuys(_ context: inout GraphicsContext) {
        // Rojo de Five Guys
        fillBackground(&context, 0xD52B1E, 0xFFFFFF)

        // Monograma "5G"
        drawTextFitted("5G", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
    }

    private static func drawRodilla(_ context: inout GraphicsContext) {
        // Verde de Rodilla
        fillBackground(&context, 0x006847, 0x006847)

        // Monograma "R"
        drawTextFitted("R", in: &context, center: CGPoint(x: 50, y: 50), width: 40, font: heavyRounded, color: Color.white)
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

    private static func cloudPath(centerX: CGFloat, centerY: CGFloat, scale: CGFloat) -> Path {
        func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(
                x: centerX + (x - 50) * scale,
                y: centerY + (y - 54) * scale,
                width: width * scale,
                height: height * scale
            )
        }
        func circle(cx: CGFloat, cy: CGFloat, radius: CGFloat) -> CGRect {
            rect(cx - radius, cy - radius, radius * 2, radius * 2)
        }
        var path = Path()
        path.addEllipse(in: circle(cx: 34, cy: 60, radius: 14))
        path.addEllipse(in: circle(cx: 54, cy: 48, radius: 20))
        path.addEllipse(in: circle(cx: 72, cy: 62, radius: 12))
        path.addRoundedRect(in: rect(22, 58, 60, 22), cornerSize: CGSize(width: 11 * scale, height: 11 * scale))
        return path
    }

    private static func diamondPath(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: cx, y: cy - ry))
        path.addLine(to: CGPoint(x: cx + rx, y: cy))
        path.addLine(to: CGPoint(x: cx, y: cy + ry))
        path.addLine(to: CGPoint(x: cx - rx, y: cy))
        path.closeSubpath()
        return path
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
        let resolved = context.resolve(Text(text).font(font).foregroundStyle(color))
        let measured = resolved.measure(in: CGSize(width: 4000, height: 4000))
        guard measured.width > 0, measured.height > 0 else { return }
        let scale = width / measured.width
        context.drawLayer { layer in
            layer.translateBy(x: center.x, y: center.y)
            layer.scaleBy(x: scale, y: scale)
            layer.draw(resolved, at: .zero, anchor: .center)
        }
    }

    /// Dibuja un glifo o monograma con un tamaño de fuente dado, reduciéndolo solo si supera `maxWidth`.
    private static func drawGlyph(
        _ text: String,
        in context: inout GraphicsContext,
        center: CGPoint,
        fontSize: CGFloat,
        font: Font,
        color: Color,
        maxWidth: CGFloat
    ) {
        let resolved = context.resolve(Text(text).font(font).foregroundStyle(color))
        let measured = resolved.measure(in: CGSize(width: 4000, height: 4000))
        guard measured.width > 0, measured.height > 0 else { return }
        let scale = min(1, maxWidth / measured.width) * (fontSize / 100)
        context.drawLayer { layer in
            layer.translateBy(x: center.x, y: center.y)
            layer.scaleBy(x: scale, y: scale)
            layer.draw(resolved, at: .zero, anchor: .center)
        }
    }
}
