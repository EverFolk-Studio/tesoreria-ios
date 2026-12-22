# Hucha — Plan de Construcción (`BUILD_PLAN.md`)

## Estado Actual
- **Fase:** v1 + Previsión de Recibos (`BillForecastEngine`), Categorización Inteligente (`SmartCategorizer`), Logos de Marcas y **Logos Vectoriales de Bancos Españoles** (`BankLogoCatalog` + `BankLogoView`, 21 entidades offline con fallback de monograma) verificados en `iPhone 18 Pro` (73/73 tests pasando, 0 errores, 0 warnings).
- **Siguiente paso:** Revisar en Simulator con Modo Demo los logos bancarios en tarjetas Wallet, pills de Inicio, Préstamos y Ajustes/wizard; en dispositivo real con iOS 26+ comprobar Apple Intelligence.
- **Plataforma:** iOS 17+ (Swift 6 / SwiftUI / SwiftData / WidgetKit), 100 % local en iPhone.
- **Marca visible:** Nombre de app, textos de UI y widget actualizados a **Tesorería**; identificadores internos (`Tesoreria`, bundle, App Group, URL scheme `tesoreria://callback`) intactos.

---

## Mapa de Archivos Clave
- `SPEC.md` — Especificación funcional y técnica de Hucha (v1).
- `BUILD_PLAN.md` — Estado vivo, mapa de archivos y checklist de tareas.
- `design-system/MASTER.md` — Sistema de diseño híbrido (Apple Wallet Nativo + filtro y movimientos en portada).
- `project.yml` — Definición XcodeGen (`Hucha`, `HuchaWidget`, `HuchaTests`).
- `Sources/Models/` — Modelos SwiftData (`BankConnection`, `BankAccount`, `Transaction`, `CategoryRule`, `Budget`, `SubscriptionItem`, `Loan`).
- `Sources/Services/` — `KeychainService`, `BiometricAuthService`, `JWTGenerator`, `EnableBankingClient`, `BankAuthSessionManager`, `SyncCoordinator`, `DemoDataSeeder`, `BackupService`.
- `Sources/Engine/` — `CategorizationEngine`, `SmartCategorizer` (FoundationModels + fallback local), `InternalTransferDetector`, `SubscriptionDetector`, `BillForecastEngine` (recibos recurrentes mensual/bimestral/trimestral/anual), `LoanCalculator`, `LoanPaymentLinker`, `LoanAutoSync`.
- `Sources/Views/` — `HomeView`, `TransactionsView`, `CommitmentsView` (con detalle de suscripción y logos vectoriales), `LoansView`, `SettingsView`, `LockScreenView`, `RootView`.
- `Sources/UI/` — `Theme`, `HuchaFormat`, `Components`, `WalletBankCard`, `BrandLogoCatalog`, `BrandLogoView`.
- `Sources/UI/` — `Components`, `HuchaFormat`, `Theme`, `WalletBankCard`, `BrandLogoCatalog` (40 marcas + normalización), `BrandLogoView` (logos vectoriales offline + fallback), `BankLogoCatalog` (21 bancos ES + normalización ASPSP), `BankLogoView` (logos bancarios vectoriales offline + monograma/`building.columns.fill`).
- `HuchaTests/BankLogoCatalogTests.swift` — 7 tests Swift Testing de reconocimiento de variantes bancarias, normalización, monogramas y rechazo de regionales no incluidos.
- `HuchaWidget/` — Extensión WidgetKit (`systemSmall` y `systemMedium`) con App Group.
- `HuchaTests/` — 66 tests unitarios con Swift Testing (incluye `BillForecastEngineTests`, `SmartCategorizerTests` y `BrandLogoCatalogTests`).

---

## Plan de Tareas

### Fase 1: Especificación y Diseño UI/UX
- [x] Definir alcance v1 en `SPEC.md` (Enable Banking AISP, suscripciones, préstamos aparte, WidgetKit).
- [x] Ejecutar `ui-ux-pro-max` y cerrar propuesta híbrida en `design-system/MASTER.md`.

### Fase 2: Esqueleto del Proyecto iOS y Capa de Datos
- [x] Crear `project.yml` (XcodeGen) con `Info.plist` (Custom URL Scheme `tesoreria://callback`, Face ID, BackgroundTasks).
- [x] Implementar modelos SwiftData (`BankConnection`, `BankAccount`, `Transaction`, `CategoryRule`, `Budget`, `SubscriptionItem`, `Loan`).
- [x] Implementar `KeychainService` y `BiometricAuthService` (Face ID).
- [x] Implementar `DemoDataSeeder` para pruebas completas en Simulator sin banco real.

### Fase 3: Integración Enable Banking (PSD2 Solo Lectura)
- [x] Implementar `JWTGenerator` (firma RS256 local con clave `.pem` en Keychain).
- [x] Implementar `EnableBankingClient` (`/aspsps?country=ES`, `/auth`, `/sessions`, `/accounts/{id}/balances`, `/accounts/{id}/transactions`).
- [x] Implementar flujo OAuth/SCA con `ASWebAuthenticationSession` y captura de `tesoreria://callback`.
- [x] Implementar `SyncCoordinator` + `BGAppRefreshTask` + control de caducidad de consentimientos.

### Fase 4: Motor Financiero Local
- [x] Implementar `CategorizationEngine` (reglas locales + aprendizaje al recategorizar).
- [x] Implementar `SubscriptionDetector` (detección de cobros recurrentes y cálculo anual/mensual).
- [x] Implementar lógica de `Loan` (clasificación automática + vinculación de cuotas bancarias).

### Fase 5: Interfaz SwiftUI
- [x] Pantalla **Inicio** (liquidez total, cuentas por banco, ingresos vs. gastos del mes).
- [x] Pantalla **Movimientos** (búsqueda, filtros, detalle y recategorización).
- [x] Pantalla **Suscripciones y Presupuestos** (detección recurrente, límites y Swift Charts).
- [x] Pantalla **Préstamos y Deudas** (apartado separado con progreso de amortización).
- [x] Pantalla **Ajustes** (wizard Enable Banking `.pem`, bancos conectados, Face ID, modo discreto widget).
- [x] Extensión **WidgetKit (`HuchaWidget`)** con App Group (`systemSmall` y `systemMedium`).

### Fase 6: Verificación Local
- [x] Compilar en simulador iOS disponible (`xcodebuild`) con 0 errores y 0 warnings.
- [x] Probar flujo completo en Simulator con Modo Demo y validar tests unitarios del motor financiero.

### Fase 7: Previsión de Recibos y Categorización Inteligente
- [x] Implementar `BillForecastEngine` (mensual 25–36 d, bimestral 55–68 d, trimestral 82–100 d, anual 350–380 d, tolerancia ±40 %, total 30 días).
- [x] Añadir segmento «Recibos» en Compromisos y resumen «Próximos recibos» en Inicio.
- [x] Implementar `SmartCategorizer` (reglas primero; Apple Intelligence con `FoundationModels` si está disponible; fallback heurístico local).
- [x] Añadir ajuste `enableAICategorization` (por defecto `true`), indicador de disponibilidad y botón «Recategorizar sin categoría» en Movimientos y Ajustes.
- [x] Tests Swift Testing de `BillForecastEngine` y `SmartCategorizer` (58/58 en verde, 0 warnings).

### Fase 8: Logos de Marcas y Detalle de Suscripción
- [x] Crear `BrandLogoCatalog` (`Sendable`) con 40 marcas (streaming, cloud/IA, telecos y suministros España, gimnasios/delivery) y normalización de sufijos (`.com`, `*1234`, `SPAIN`, `S.L.`).
- [x] Crear `BrandLogoView` vectorial 100 % offline con `Canvas`/`Path`/texto (Netflix, HBO Max, Disney+, Prime Video, Spotify, Apple/iCloud+, YouTube, OVHcloud, Cloudflare, GitHub, ChatGPT, Claude, Movistar, Digi, Iberdrola, Endesa…) y fallback por inicial/SF Symbol.
- [x] Integrar logos en filas de Suscripciones, Recibos, Inicio y Movimientos (`TransactionRow`).
- [x] Añadir sheet de detalle de suscripción en `CommitmentsView` (cabecera con logo grande, costes, próximo cobro, cuenta, historial y descartar/reactivar).
- [x] Añadir HBO Max y OVHcloud al `DemoDataSeeder` y tests `BrandLogoCatalogTests` (66/66 en verde, 0 warnings).

### Fase 9: Logos Vectoriales de Bancos Españoles
- [x] Crear `BankLogoCatalog` (`Sendable`) con BBVA, CaixaBank, imagin, Santander, Openbank, Sabadell, ING, Bankinter, Abanca, Cajamar, Caja Rural, MyInvestor, Unicaja, Ibercaja, Kutxabank, EVO Banco, Revolut, N26, Trade Republic, Wise y Bunq; normalización de `ES`, `España`, `S.A.`, `Particulares`, `Banca Digital`, `Banco`.
- [x] Crear `BankLogoView` vectorial 100 % offline con `Canvas`/`Path`/tipografía, colores corporativos y fallback limpio por monograma o `building.columns.fill`.
- [x] Integrar `BankLogoView` en `WalletBankCard` (cabecera), `HomeView` (pills de banco y próxima cuota), `LoansView` (tarjeta, resumen y editor), `SettingsView` (bancos conectados) y wizard Enable Banking (`country=ES`).
- [x] Añadir `BankLogoCatalogTests` (7 tests) y verificar build + tests en `iPhone 18 Pro` (73/73 en verde, 0 errores, 0 warnings).
