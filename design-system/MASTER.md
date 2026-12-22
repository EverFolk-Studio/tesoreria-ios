# Hucha — Sistema de Diseño (`MASTER.md`)

## Dirección Elegida: **Híbrido Apple Wallet Nativo (Opción 4) + Cockpit de Movimientos (Opción 3)**

### 1. Principios Visuales
- **Estética nativa iOS (Apple HIG / Liquid Glass):** Fondo agrupado adaptativo (`systemGroupedBackground`), tarjetas y barras con materiales translúcidos (`.ultraThinMaterial` / `.regularMaterial`), bordes `0.5pt` sutiles en modo oscuro.
- **Sin AI-slop:** Cero degradados violeta/rosa, cero brillos artificiales, cero emojis como iconos (solo **SF Symbols** con peso uniforme).
- **Tipografía:** `SF Pro` nativo (`LargeTitle` en cabeceras, `.monospacedDigit()` obligatorio en todos los importes y saldos).

### 2. Paleta Semántica (Light & Dark adaptativo)
- **Fondo principal:** `Color(.systemGroupedBackground)` (`#F2F2F7` claro / `#000000` oscuro)
- **Superficie tarjetas:** `Color(.secondarySystemGroupedBackground)` (`#FFFFFF` claro / `#1C1C1E` oscuro)
- **Acento primario:** Azul cobalto `#1D4ED8` (claro) / `#3B82F6` (oscuro)
- **Ingreso / Positivo:** Verde sistema `#16A34A` (claro) / `#22C55E` (oscuro)
- **Gasto / Alerta:** Rojo sistema `#DC2626` (claro) / `#EF4444` (oscuro)
- **Aviso / Próximo cobro:** Ámbar `#D97706` (claro) / `#F59E0B` (oscuro)

### 3. Estructura de Pantallas y Navegación
- **TabView inferior nativo (4 pestañas) + botón Ajustes en barra superior:**
  1. **Inicio (Híbrido 4 + 3):**
     - Cabecera `LargeTitle` con liquidez total disponible y balance del mes (`Ingresos vs Gastos`).
     - **Mazo de tarjetas Apple Wallet** por banco conectado (expandible al tocar para ver sus cuentas).
     - **Pills horizontales de filtro por banco** (`Todos`, `BBVA`, `CaixaBank`, `ING`, etc.) que filtran en vivo la lista inferior.
     - **Movimientos recientes individuales** directamente visibles en Inicio (concepto, categoría SF Symbol, banco, importe tabular).
     - **Resumen rápido de Préstamos** al pie (enlace directo al apartado aparte).
  2. **Movimientos:** Lista completa unificada con búsqueda, filtros avanzados (categoría, cuenta, fechas) y recategorización con regla automática.
  3. **Compromisos:** Selector segmentado superior (`Suscripciones` | `Presupuestos`) con detección automática de recurrencias y gráficos `Swift Charts`.
  4. **Préstamos:** Apartado independiente para préstamos/hipotecas/tarjetas de crédito (automáticos PSD2 + manuales vinculados a cuotas bancarias).

### 4. Widget de Pantalla de Inicio (`WidgetKit`)
- Estética translúcida nativa de iOS (`systemSmall` y `systemMedium`) leyendo solo el resumen del App Group, con soporte para modo discreto.
