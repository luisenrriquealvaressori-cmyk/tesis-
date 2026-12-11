# Sistema de Diseño Institucional Mate — Ganadería NIC

**Guía de Identidad Visual, Ergonomía Rural y Presentación Ejecutiva (Web & Móvil)**

---

## 1. Filosofía de Diseño: Claridad sin Fatiga Visual

Tanto el **Portal Web Ejecutivo** como la **App Móvil Flutter (`ni.ganaderianic.app`)** adoptan una identidad visual **mate, luminosa y de alto contraste equilibrado** diseñada para:
1. **Lectura prolongada sin deslumbramiento**: reemplazo de fondos oscuros/neón por superficies base blancas y grises fríos mates (`#F5F7F9` / `#FFFFFF`), óptimos tanto en oficina como bajo luz solar en campo.
2. **Divulgación Progresiva (Progressive Disclosure)**: el Dashboard concentra 4 KPIs maestros y distribuye el análisis profundo en 4 pestañas ejecutivas, evitando paredes verticales saturadas.
3. **Precisión Numérica Editorial**: toda cifra, porcentaje, peso, UGM, monto USD/NIO y fecha usa `JetBrains Mono` con `font-variant-numeric: tabular-nums` y alineación a la derecha en tablas (`.data-table-pro`).
4. **Movimiento Calmo**: cero animaciones invasivas (`animate-pulse` eliminado); transiciones breves y sutiles al interactuar.

---

## 2. Paleta Cromática Mate Institucional

| Rol Visual | Token CSS / Flutter | Hexadecimal | Uso Principal |
| :--- | :--- | :--- | :--- |
| **Lienzo Base** | `--surface-canvas` | `#F5F7F9` | Fondo principal de pantalla (Web y Móvil) |
| **Superficie Tarjetas** | `--surface-card` | `#FFFFFF` | Tarjetas, modales, barra lateral y tablas |
| **Superficie Sutil** | `--surface-subtle` | `#F1F5F8` | Encabezados de tabla, contenedores de tabs y controles |
| **Borde Mate** | `--border-matte` | `#DFE6ED` | Divisiones finas de 1 px sin sombras pesadas |
| **Primario Azul Pizarra** | `--matte-blue` / `mid` | `#294E70` / `#35628B` | Identidad institucional, navegación activa, CTAs principales, UGM, Machos |
| **Complemento Verde Salvia** | `--matte-green` / `mid` | `#3C7359` / `#4E8A6E` | Producción apta, inocuidad conforme, pasturas, Hembras |
| **Puente Teal Pizarra** | `--matte-teal` | `#3D6974` | Vacas en secado, vaquillas, cobertura territorial |
| **Advertencia Ocre Mate** | `--matte-amber` | `#996B2B` / `#B5843A` | Partos próximos, fincas sin sincronizar >7d, atención |
| **Alerta Terracota Mate** | `--matte-danger` | `#9E414D` / `#B85460` | Retiro sanitario activo, enfermedades IPSA, déficit |

> **Regla de gobernanza visual:** Se prohíben los tonos `pink-*`, `indigo-*` y `purple-*` saturados en toda la plataforma.

---

## 3. Identidad de Marca e Ícono Móvil

- **App Móvil (`Ganadería NIC`)**: ícono vectorial plano mate (1:1 con zona segura para Android Adaptive Icon) que representa un smartphone en Azul Pizarra (`#294E70`) enmarcando una finca ganadera en Verde Salvia (`#3C7359`) con ganado bovino, establo y señal de conectividad agrícola.
- **Ubicación de assets**:
  - `app/assets/images/logo_app_icon.png` y `app/assets/images/logo.png`
  - `app/android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher*.png`
  - `app/android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`
  - `docs/assets/logo_movil_ganaderia_nic.png`

---

## 4. Sistema Tipográfico y Componentes Web (`site.css`)

- **Tipografía UI**: `Plus Jakarta Sans` (pesos 400–800) para títulos, navegación y etiquetas.
- **Tipografía de Datos**: `JetBrains Mono` (`.num-mono`, `tabular-nums`) para KPIs, coordenadas GPS, códigos de arete, fechas y columnas numéricas.
- **Componentes reutilizables**:
  - `.page-header-exec`: cabecera uniforme con acento inferior Azul Pizarra (`3px`).
  - `.exec-tabs` / `.exec-tab`: pestañas analíticas accesibles (`role="tablist"`, soporte de teclado `←`/`→`).
  - `.btn-exec-primary` / `.btn-exec-accent` / `.btn-exec-ghost`: jerarquía clara de botones.
  - `.metric-delta` (`.delta-up`, `.delta-down`, `.delta-warn`, `.delta-danger`, `.delta-neutral`): píldoras de variación y estado.
  - `.data-table-pro`: tablas ejecutivas con encabezados ordenables, columnas `.num` alineadas a la derecha y `<tfoot>` para totales consolidados.
  - `@media print`: oculta controles/sidebar, despliega membrete institucional `.print-only` y expande las secciones ejecutivas y tablas para exportación directa a PDF de tesis.

---

## 5. Estándar de Iconografía Semántica (Web & Móvil)

Se prohíben íconos genéricos o ajenos al dominio pecuario (`pets`, `paw`, `cruelty_free`, `dry_cleaning`, `child_care`, `child_friendly`, `restaurant`, `sparkles`). Toda acción usa simbología consistente entre el Portal Web (`Material Symbols Outlined`) y la App Móvil Flutter (`Icons` / `CupertinoIcons`):

| Dominio / Acción | Portal Web (`Material Symbols`) | App Móvil Flutter |
| :--- | :--- | :--- |
| **Hato / Padrón Bovino** | `agriculture` | `Icons.agriculture_outlined` / `agriculture_rounded` |
| **Arete / Selector de Animal** | `assignment` (expediente) | `Icons.tag` |
| **Exportar Word / CSV / PNG / PDF** | `article` · `table_view` · `image` · `print` | — |
| **Limpiar Filtros** | `filter_alt_off` | `Icons.filter_alt_off` |
| **Vacas en Secado Pre-Parto** | `pause_circle` | `Icons.pause_circle_outline` |
| **Genética / Razas / Inseminación** | `biotech` | `Icons.biotech_rounded` |
| **Partos, Nacimientos y Crías** | `event_upcoming` · `monitoring` | `Icons.event_available_rounded` · `Icons.trending_up_rounded` |
| **Fincas / Predios / Municipios** | `cottage` · `location_city` | `CupertinoIcons.location_fill` |
| **Patologías / Retiro Sanitario** | `medical_services` · `money_off` (pérdida) | `Icons.medical_services_rounded` |
| **Propósito Carne / Pesaje** | `scale` / `balance` | `Icons.monitor_weight_outlined` |
