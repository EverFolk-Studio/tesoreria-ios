# Hucha — Especificación Funcional y Técnica (`SPEC.md`)

## 1. Visión General
**Hucha** es una app nativa de finanzas personales para iOS (100 % local en iPhone, sin servidor propio) que conecta con bancos españoles mediante **Open Banking PSD2 (Enable Banking, modo personal gratuito)** en acceso **estrictamente de solo lectura (AISP)**.

---

## 2. Principios de Arquitectura y Seguridad
- **Solo lectura (AISP):** La app únicamente solicita permisos de consulta de cuentas, saldos y movimientos. Nunca solicita permisos de iniciación de pagos (PISP) ni almacena credenciales bancarias.
- **Sin servidor intermedio:**
  - La clave privada RSA (`.pem`), el `Application ID` de Enable Banking y los tokens de sesión se almacenan cifrados en el **Keychain de iOS**.
  - Los JWT (`RS256`) para autenticar peticiones a `api.enablebanking.com` se firman localmente en el dispositivo usando `Security` (`SecKey`).
  - Flujo de autorización bancaria mediante `ASWebAuthenticationSession` y *Custom URL Scheme* (`tesoreria://callback`).
- **Persistencia local:** **SwiftData** en el iPhone (con arquitectura preparada para futura sincronización privada iCloud/CloudKit).
- **Bloqueo biométrico:** Protección de acceso mediante **Face ID / Touch ID** (con fallback a código del dispositivo).
- **Sincronización:** Al abrir la app, pull-to-refresh manual y tareas periódicas en segundo plano (`BGAppRefreshTask`).

---

## 3. Alcance Funcional (v1)

### 3.1. Conexión Bancaria (`country=ES`)
- Carga dinámica del catálogo de bancos españoles soportados por Enable Banking (`GET /aspsps?country=ES`) con buscador integrado.
- Vinculación de múltiples bancos y múltiples cuentas por banco.
- Control de caducidad del consentimiento PSD2 (90–180 días) con aviso visual previo y botón de reautorización en un toque.
- Modo Demo / Datos de prueba local para desarrollo y validación en Simulator sin necesidad de credenciales bancarias reales.

### 3.2. Pantallas Principales

1. **Inicio (Resumen)**
   - **Liquidez total disponible** (suma de cuentas corrientes y ahorro, separada de deudas/préstamos) con **botón de modo discreto** (ojo) para ocultar cifras con un toque.
   - Tarjetas resumen por banco y cuenta conectada, con última fecha de sincronización.
   - Balance del mes actual: **Ingresos vs. Gastos** y ahorro neto (excluyendo **traspasos internos** entre cuentas conectadas).
   - Acceso rápido a alertas (consentimientos próximos a caducar, próximos cobros de suscripciones).

2. **Movimientos**
   - Lista unificada de transacciones de todas las cuentas conectadas, ordenada cronológicamente.
   - Búsqueda por concepto/comercio y filtros por cuenta, categoría, tipo (ingreso/gasto/traspaso interno) y rango de fechas.
   - **Detección de traspasos internos** entre cuentas propias para no inflar ingresos/gastos.
   - **Categorización automática inteligente:** Reglas locales editables + clasificación en dispositivo con **Apple Intelligence (`FoundationModels`)** (con fallback heurístico local en iOS 17/18 o sin Apple Intelligence) y aprendizaje al recategorizar (*"Aplicar siempre a este comercio"*).

3. **Suscripciones, Recibos y Presupuestos**
   - **Detección automática de suscripciones:** Análisis local de recurrencias (cobros periódicos mensuales/anuales con importes iguales o similares en el mismo comercio), mostrando próximo cobro estimado, coste mensual equivalente y total anual.
   - **Previsión de recibos (`BillForecastEngine`):** Detección de recibos recurrentes variables (suministros, vivienda, seguros, impuestos, telefonía; periodicidad mensual/bimestral/trimestral/anual) con estimación de próximo cobro y total previsto a 30 días.
   - **Presupuestos mensuales:** Límites configurables por categoría con barra de progreso, porcentaje consumido y aviso al superar el 80 % / 100 %.
   - Gráficos nativos (`Swift Charts`) de gasto por categoría y evolución mensual.

4. **Préstamos y Deudas (Apartado Aparte)**
   - Sección dedicada separada de la liquidez diaria.
   - **Soporte mixto PSD2 + Manual vinculado:**
     - Si el banco expone la cuenta de préstamo o tarjeta de crédito vía Enable Banking (`LOAN` / `CARD`), se clasifica automáticamente aquí.
     - Para hipotecas o préstamos personales que los bancos españoles no exponen vía PSD2, el usuario puede dar de alta el préstamo (entidad, capital pendiente, cuota mensual, tipo de interés opcional y fecha fin) y **vincularlo a las cuotas que entran por el banco** para actualizar automáticamente el capital amortizado y cuotas restantes.

5. **Ajustes**
   - Configuración inicial guiada de Enable Banking (`Application ID` + importación segura del archivo `.pem`).
   - Gestión de bancos vinculados, estado de cada sesión y revocación/desconexión.
   - Activación de Face ID, modo discreto para widgets y portada, gestión de reglas de categorización y **backup local (exportar/importar JSON + exportar movimientos CSV)**.

### 3.3. Widget de Pantalla de Inicio (`WidgetKit`)
- Extensión `HuchaWidget` compartiendo datos mediante **App Group** (solo resumen agregado, sin claves ni tokens).
- Tamaños soportados:
  - **Pequeño (`systemSmall`):** Liquidez total disponible + variación del mes.
  - **Mediano (`systemMedium`):** Liquidez total + Ingresos vs. Gastos del mes + próximo cobro de suscripción.
- Opción en Ajustes de **modo discreto en widget** para ocultar cifras si el usuario lo prefiere.

---

## 4. Stack Técnico
- **Lenguaje / UI:** Swift 6, SwiftUI (iOS 17+ / 18+).
- **Persistencia:** SwiftData.
- **Gráficos:** Swift Charts.
- **Autenticación y Criptografía:** `AuthenticationServices` (`ASWebAuthenticationSession`), `Security` (`SecKey` para RS256 JWT), `LocalAuthentication` (Face ID), Keychain Services.
- **Background:** `BackgroundTasks` (`BGAppRefreshTask`).
- **Widgets:** `WidgetKit` + App Group compartido.
- **Generación de proyecto:** `XcodeGen` (`project.yml`).

---

## 5. Fuera de Alcance (v1)
- Inversiones (fondos indexados, acciones, ETFs) — pospuesto para v2.
- Backend propio o servidor externo.
- Publicación en App Store para terceros (uso personal/sideload en v1).
