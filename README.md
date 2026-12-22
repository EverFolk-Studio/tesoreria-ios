<div align="center">
  <img src="assets/banner.png" alt="Tesorería" width="100%" />
</div>

<p align="center">
  <img src="Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="110" height="110" alt="Tesorería Logo" style="border-radius: 22px;" />
</p>

<h1 align="center">Tesorería</h1>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-17.0%2B-047857?style=flat-square&logo=apple" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-FA7343?style=flat-square&logo=swift" alt="Swift 6" />
  <img src="https://img.shields.io/badge/UI-SwiftUI%20%2B%20SwiftData-0A84FF?style=flat-square&logo=apple" alt="SwiftUI & SwiftData" />
  <img src="https://img.shields.io/badge/PSD2-Read--Only%20AISP-10B981?style=flat-square" alt="PSD2 Read-Only" />
  <img src="https://img.shields.io/badge/Privacy-100%25%20On--Device-111827?style=flat-square" alt="100% On-Device" />
</p>

**Tesorería** es una aplicación nativa para iOS diseñada para conectar tus bancos españoles mediante **Open Banking PSD2 (Enable Banking)** en modo **estrictamente de solo lectura (AISP)** y controlar liquidez, movimientos, recibos, suscripciones, presupuestos y préstamos de forma **100 % local en tu iPhone**, sin servidores intermedios ni rastreadores.

---

## Capturas de pantalla

<p align="center">
  <img src="docs/assets/screenshot-inicio.png" width="190" alt="Tesorería Inicio y liquidez total" />
  &nbsp;
  <img src="docs/assets/screenshot-movimientos.png" width="190" alt="Movimientos unificados y logos" />
  &nbsp;
  <img src="docs/assets/screenshot-compromisos.png" width="190" alt="Suscripciones, recibos y presupuestos" />
  &nbsp;
  <img src="docs/assets/screenshot-prestamos.png" width="190" alt="Préstamos y cuotas vinculadas" />
</p>

---

## Características principales

- **Conexión PSD2 Solo Lectura (AISP):**
  - Catálogo dinámico de bancos españoles (`GET /aspsps?country=ES`) vía Enable Banking (BBVA, CaixaBank, imagin, Santander, Openbank, Sabadell, ING, Bankinter, Abanca, Cajamar, Caja Rural, MyInvestor, Revolut, N26, etc.).
  - Autorización oficial mediante `ASWebAuthenticationSession` (`tesoreria://callback`) y control de caducidad del consentimiento (90–180 días).
  - Firma JWT (`RS256`) local en el dispositivo con `Security` (`SecKey`) usando tu clave `.pem` guardada en el **Keychain de iOS**.
- **Portada Híbrida Wallet + Movimientos:**
  - Mazo de tarjetas por banco estilo Apple Wallet, **pills horizontales de filtro por banco** y lista de movimientos individuales directamente en Inicio.
  - **Modo discreto** con un toque (icono de ojo) para ocultar saldos en público, sincronizado con el widget.
- **Motor Financiero Inteligente:**
  - **Detección de traspasos internos** entre tus propias cuentas para no inflar ingresos ni gastos mensuales.
  - **Categorización automática híbrida:** Reglas locales editables + aprendizaje al recategorizar + **Apple Intelligence (`FoundationModels`)** en iOS 26+ con fallback heurístico local en iOS 17/18.
  - **Detección de suscripciones** (mensuales/anuales) y **previsión de recibos** variables (suministros, seguros, impuestos, telefonía) a 30 días.
  - **Presupuestos mensuales** por categoría con `Swift Charts`.
  - **Préstamos y Deudas (Apartado Aparte):** Soporte para cuentas de préstamo PSD2 y préstamos manuales con vinculación automática de cuotas bancarias.
- **Logos Vectoriales 100 % Offline:** Identificación automática con logos vectoriales para **21 bancos españoles** y **40 servicios/suscripciones populares** (Netflix, HBO Max, OVHcloud, Spotify, Disney+, Prime Video, ChatGPT, Movistar, Digi, Iberdrola, etc.).
- **WidgetKit & Backup Local:** Widget de pantalla de inicio (`systemSmall` y `systemMedium`) vía App Group, bloqueo con **Face ID** y exportación/importación de configuración en **JSON** + movimientos en **CSV**.

---

## Arquitectura

| Capa | Responsabilidad | Archivos clave |
|---|---|---|
| **App & Navegación** | Contenedor `SwiftData`, `TabView` de 4 pestañas y bloqueo biométrico | `Sources/App/HuchaApp.swift`, `Sources/Views/RootView.swift` |
| **Modelos** | `@Model` de cuentas, movimientos, reglas, presupuestos, suscripciones y préstamos | `Sources/Models/`, `Shared/SharedWidgetSummary.swift` |
| **Servicios** | Keychain, Face ID, firma RS256, Enable Banking AISP, `BGAppRefreshTask`, Demo y Backup | `Sources/Services/` |
| **Motor Financiero** | Categorización IA/reglas, traspasos internos, suscripciones, previsión de recibos y préstamos | `Sources/Engine/` |
| **UI & Logos** | Vistas SwiftUI, tarjetas Wallet y catálogos vectoriales de bancos/marcas | `Sources/Views/`, `Sources/UI/` |
| **Widget** | Extensión `WidgetKit` (`systemSmall` y `systemMedium`) con modo discreto | `HuchaWidget/` |
| **Tests** | **73 tests unitarios** en 10 suites con **Swift Testing** | `HuchaTests/` |

---

## Requisitos y compilación local

1. Instala [XcodeGen](https://github.com/yonaskolb/XcodeGen):
   ```bash
   brew install xcodegen
   ```
2. *(Opcional para dispositivo físico)* Copia la plantilla de firma local:
   ```bash
   cp Local.xcconfig.example Local.xcconfig
   ```
   y define tu `DEVELOPMENT_TEAM` y `TESORERIA_BUNDLE_ID`.
3. Genera el proyecto Xcode y compila:
   ```bash
   xcodegen generate
   open Hucha.xcodeproj
   ```
4. Ejecuta la suite de tests (**Swift Testing**) en simulador:
   ```bash
   xcodebuild test \
     -project Hucha.xcodeproj \
     -scheme Hucha \
     -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
     -only-testing:HuchaTests
   ```

---

## Privacidad y Seguridad

- Sin servidor propio: todas las claves (`.pem`, `Application ID`, tokens) se cifran en el **Keychain de iOS**.
- Solo lectura **AISP**: la app nunca solicita permisos de iniciación de pagos (PISP) ni accede a credenciales bancarias.
- `PrivacyInfo.xcprivacy` incluido (`NSPrivacyTracking: false`, cero SDKs de terceros).

---

<p align="center">
  Desarrollado por <strong>EverFolk Studio</strong>
</p>
