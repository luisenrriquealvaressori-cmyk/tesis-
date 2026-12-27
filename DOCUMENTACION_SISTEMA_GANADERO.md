# DOCUMENTACIÓN TÉCNICA DEL SISTEMA GANADERÍA NIC

**Plataforma Integral de Monitoreo Zootécnico, Trazabilidad Bovina, Bioseguridad y Analítica Territorial (Chinandega, Nicaragua)**

---

## 1. Visión General y Arquitectura del Sistema

**Ganadería NIC** es una plataforma distribuida diseñada para la gestión técnica, sanitaria, reproductiva, forrajera y productiva del ganado bovino de doble propósito en el departamento de Chinandega (`NI-CI`). Está compuesta por tres capas sincronizadas que comparten un único motor de cálculo zootécnico (`ZootecniaHelper`):

```mermaid
flowchart LR
    subgraph Campo["Trabajo en Campo (Offline-First)"]
        APK["App Móvil Flutter<br/>ni.ganaderianic.app<br/>SQLite Local + GPS + QR"]
    end

    subgraph Backend["Núcleo de Servicios (.NET 9)"]
        API["API REST (.NET 9)<br/>JWT · Rate Limiting · Sync Anti-IDOR"]
        HELPER["ZootecniaHelper<br/>UGM · GDP · Retiro · Reproducción"]
        DB[("PostgreSQL 16 (Neon DB)<br/>EF Core · 21 Tablas · 8 Migraciones")]
    end

    subgraph Gestion["Supervisión y BI"]
        WEB["Portal Web Ejecutivo<br/>ASP.NET Core Razor Pages (.NET 9)<br/>Paleta Mate · Ctrl+K · Leaflet SIG · Chart.js"]
    end

    APK <-->|"HTTPS / JSON (Pull, Push, Backup)"| API
    API --> HELPER
    API --> DB
    WEB --> HELPER
    WEB --> DB
```

1. **Aplicación Móvil (`app/` — Flutter / Dart 3.9+)**:
   - Identificador único Android: **`ni.ganaderianic.app`** (firma Release PKCS12 exclusiva de *Ganadería NIC*, sin colisión con otros proyectos Flutter).
   - Arquitectura **Offline-First** con base de datos **SQLite v9 (16 tablas)**, geolocalización GPS, escaneo de códigos **QR** (`AGRO-NIC:` y Pasaporte Web `/Traceability/Details`), control de ordeños AM/PM, salud/retiros, pesajes (`30.4375` días/mes unificado) y eventos reproductivos.
2. **API REST (`API/API/` — ASP.NET Core .NET 9)**:
   - Persistencia en **PostgreSQL (Neon DB)** vía **Entity Framework Core 9** (`EFCore.NamingConventions` snake_case).
   - Autenticación **JWT** para ganaderos móviles y roles (`Administrador`, `Supervisor`), hash **BCrypt**, limitación de tasa (Rate Limiting), validación Anti-IDOR, rangos GPS/dosis, unicidad de arete activo y sincronización bidireccional idempotente con borrado lógico (`is_deleted`).
3. **Portal Web Ejecutivo (`WEB Ganadero/WEB/WEB/` — ASP.NET Core Razor Pages .NET 9)**:
   - Torre de Control Pecuaria rematerializada bajo **Paleta Mate Institucional** (Base Blanca `#F5F7F9/#FFFFFF` + Azul Pizarra `#294E70` + Verde Salvia `#3C7359`, Tailwind CSS v3 + `site.css` + `charts-theme.js`).
   - **Dashboard Ejecutivo de 4 Pestañas** con *cross-filtering* global, **8 gráficas interactivas (`Chart.js 4.4.7`)** en 5 módulos, paleta de comandos **`Ctrl + K`** filtrada por rol RBAC, **Mapa SIG de Chinandega y sus 13 municipios oficiales** (`Leaflet 1.9.4` + GeoJSON oficial), modales ejecutivos unificados (`#modal-confirm-exec`), caché en Minimal APIs (`/api/nav-telemetry` 30 s), **exportación nativa a Microsoft Word (`.docx` / OOXML ECMA-376)** y reportes oficiales con sello **SHA-256**.

---

## 2. Identidad, Empaquetado y Firma Digital de la App Móvil

Para garantizar que la instalación de **Ganadería NIC** sea única e independiente en cualquier dispositivo Android (sin sobrescribir ni ser sobrescrita por otros proyectos Flutter):

| Propiedad | Valor Configurado |
| :--- | :--- |
| **Nombre visible (`android:label` / iOS)** | `Ganadería NIC` |
| **Application ID / Namespace Android** | `ni.ganaderianic.app` |
| **Paquete Kotlin (`MainActivity.kt`)** | `package ni.ganaderianic.app` |
| **Certificado Release** | PKCS12 RSA 2048 bits (`SHA384withRSA`), validez 10,000 días |
| **Alias del Keystore** | `ganaderianic` |
| **Propietario (DN)** | `CN=Ganaderia NIC, OU=Ingenieria en Sistemas, O=Ganaderia NIC Chinandega, L=Chinandega, ST=Chinandega, C=NI` |
| **Huella Pública SHA-256** | `6B:74:6E:25:A5:C8:65:3A:2F:18:B9:AA:8F:DD:AF:F6:A6:4E:75:89:31:A6:A9:BD:A2:54:18:C1:A3:95:B5:CD` |
| **Ícono Oficial** | Ícono adaptativo Android (`mipmap-anydpi-v26` + `mdpi` a `xxxhdpi`) y assets internos (`logo.png`, `logo_app_icon.png`) |

> **Seguridad de llaves:** Los archivos `app/android/app/ganaderianic-release.jks` y `app/android/key.properties` están excluidos en `.gitignore` y deben respaldarse de forma segura fuera del repositorio.

### Comandos de compilación móvil firmada
```powershell
cd "c:\PROYECTOS\PROYECTO TESIS\Ganadero\app"
flutter pub get
flutter analyze
flutter build apk --release
# o para Play Store (AAB):
flutter build appbundle --release
```

---

## 3. Motor Zootécnico y Fórmulas Implementadas (`ZootecniaHelper.cs`)

Todas las métricas del Dashboard, Reportes, Finanzas y API comparten una única fuente de verdad en `API/API/Services/ZootecniaHelper.cs` (hora operativa local de Nicaragua **UTC-6**):

### A. Carga Zootécnica (UGM) y Pasturas (Estándar FAO/IICA & MAGFOR/INIDE)
- **UGM por animal**: prioriza el último pesaje real determinista (`FechaPesaje DESC, CreatedAt DESC`) sobre estándar de 450 kg:
  $$\text{UGM} = \frac{\text{Último Peso (kg)}}{450}$$
  En ausencia de pesaje, aplica equivalencia etaria: Toro adulto ($\ge 24\text{ m}$): `1.2`, Vaca adulta ($\ge 24\text{ m}$): `1.0`, Novillo/Vaquilla ($12\text{–}23.9\text{ m}$): `0.7`, Ternero ($<12\text{ m}$): `0.4`.
- **Conversión de superficie oficial en Nicaragua**: $1\text{ manzana (mz)} = 0.7026\text{ ha}$.
- **Carga Animal Real** (calculada estrictamente sobre fincas con potreros registrados):
  $$\text{Carga (UGM/mz)} = \frac{\text{UGM}_{\text{fincas con potreros}}}{\sum \text{Área Potreros (mz)}}, \qquad \text{Presión Forrajera (\%)} = \frac{\text{UGM}_{\text{fincas con potreros}}}{\sum (\text{Área}_i \times \text{Capacidad}_i)} \times 100$$

### B. Producción Láctea, Densidad y Rendimiento
- **Conversión a Masa**: $\text{Kg Leche} = \text{Litros} \times 1.032$.
- **Rendimiento Biológico Diario** vs. **Meta Regional Doble Propósito ($4.5\text{ L/vaca/día}$)**:
  $$\text{Rendimiento (L/vaca/día)} = \frac{\sum \text{Litros Ordeñados}}{\text{Pares únicos (Animal, Fecha)}}$$
- **Leche Comercializable (Apta Tanque)**: excluye estrictamente cualquier registro cuya fecha caiga dentro del período de carencia de un medicamento aplicado al animal.

### C. Bioseguridad, Retiro Sanitario y Morbilidad
- **Ventana dinámica de retiro**: consulta $\max(120, \max(\text{DiasRetiroLeche}))$ para no truncar fármacos de larga carencia (hasta 365 días).
- **Retiro activo inclusivo**: $\text{FechaDeteccion} \le \text{Fecha} \le (\text{FechaDeteccion} + \text{DiasRetiroLeche})$. La leche es apta el día siguiente al fin de carencia.
- **Inocuidad del Hato Lechero (%)**: evalúa el porcentaje de **hembras productivas** ($\ge 24\text{ m}$ o con ordeños recientes) libres de retiro, separando tratamientos en toros/terneros no lactantes.
- **Morbilidad del Período (%)**: se calcula sobre **animales únicos diagnosticados** en `registros_salud` (sin duplicar por múltiples tratamientos) e identifica alertas críticas de **Notificación Obligatoria (IPSA)**.

### D. Máquina de Estados Reproductiva y Crecimiento Ponderal (GDP)
- **Evaluación Reproductiva (`EvaluarReproduccion`)**: ventana de 420 días; solo mantiene activa la gestación cuyo último evento sea `Inseminación`, `Monta` o `Preñez` (cualquier `Parto`, `Aborto` o `Celo` posterior cierra el ciclo).
  - Proyección de parto: $+283\text{ días}$ desde el servicio base.
  - Proyección de secado: $-60\text{ días}$ antes del parto ($+223\text{ días}$).
  - **Tasa de Preñez Confirmada (%)**: $\frac{\text{Preñeces Confirmadas}}{\text{Hembras en edad reproductiva (\ge 15m)}} \times 100$ (separando servicios pendientes de diagnóstico y partos atrasados $<0\text{ d}$ de los próximos $0\text{–}30\text{ d}$).
- **Ganancia Diaria de Peso — GDP (g/día)**: compara el último pesaje válido contra el pesaje previo más cercano con separación $\ge 14\text{ días}$ y descarta valores atípicos fuera de $[-1500, 2500]\text{ g/día}$:
  $$\text{GDP (g/día)} = \frac{(\text{Peso}_2 - \text{Peso}_1) \times 1000}{\Delta \text{Días}}$$

### E. Balance Económico Estimado (Modelo Paramétrico 30 días)
Compartido entre Dashboard y Módulo de Finanzas (`/Finance`) con parámetros editables:
- Precio referencia leche apta: `$0.45 USD/L` · Tipo de cambio: `C$ 36.62 / USD`.
- Costo referencia alimentación: `$0.80 USD / UGM / día` · Costo referencia tratamiento: `$8.50 USD / aplicación`.
- Pérdida por retiro sanitario: $\text{Litros Descarte}_{30\text{d}} \times \$0.45$.

---

## 4. Esquema de Base de Datos (PostgreSQL / Neon DB y SQLite)

El esquema relacional está gestionado con **8 migraciones EF Core** (21 tablas en 2 bloques), filtros globales de borrado lógico (`HasQueryFilter(e => !e.IsDeleted)`), índices únicos parciales (`WHERE is_deleted = false`) y restricciones `CHECK`:

### Bloque A — Catálogos Maestros y Seguridad Web (10 tablas)
- `departamentos`, `municipios` (incluye los **13 municipios oficiales de Chinandega**), `comarcas`.
- `razas_bovinas` (`proposito`: 1=Leche, 2=Carne, 3=Doble).
- `enfermedades` (`notificacion_obligatoria` IPSA), `sintomas`, `enfermedad_sintoma`.
- `medicamentos` (`principio_activo`, `via_administracion`, `dias_retiro_leche` $\in [0, 365]$), `enfermedad_medicamento`.
- `usuarios_web` (`email` único activo, `clave_hash` BCrypt, `rol`: Administrador / Supervisor, `cargo`).

### Bloque B — Operación de Campo (Sincronizado Offline-First · 11 tablas)
- `usuarios_app` (ganaderos APK, `telefono` único activo, `clave_hash` BCrypt, `municipio_id`).
- `fincas` (`usuario_app_id`, `municipio_id`, `nombre`, `comarca`, `latitud`, `longitud`).
- `animales` (`finca_id`, `raza_id`, `identificacion` única activa por finca, `sexo`, `fecha_nacimiento`, `estado`, `madre_id`, `padre_id`, `motivo_baja`, `fecha_baja`).
- `produccion_leche` (`animal_id`, `fecha`, `jornada` AM/PM, `volumen_litros > 0`).
- `registros_salud`, `registro_salud_sintomas`, `tratamientos` (`dosis_aplicada >= 0`).
- `registros_reproductivos` (`animal_id`, `tipo_evento`, `fecha_evento`, `toro_id`, `observaciones`).
- `pesajes` (`animal_id`, `fecha_pesaje`, `peso_kg > 0`, `metodo_pesaje`).
- `potreros` (`finca_id`, `nombre`, `variedad_pasto`, `area_manzanas > 0`, `capacidad_ugm_por_mz > 0`, `estado_rotacion`, `fecha_ultimo_cambio_estado`, `dias_descanso_objetivo`).
- `auditoria_logs` (`usuario_app_id`, `finca_id`, `tipo_entidad`, `accion`, `latitud`, `longitud`, `fecha_sincronizacion`).

---

## 5. Módulos del Portal Web Ejecutivo (`WEB Ganadero/WEB/WEB`)

| Ruta | Módulo | Capacidades Principales |
| :--- | :--- | :--- |
| `/` | **Dashboard Ejecutivo** | 4 KPIs `num-mono`, cinta de alertas, 4 pestañas analíticas, 8 gráficas Chart.js con cross-filtering global, comparador A vs B normalizado, dispersión de fincas, matriz de 13 municipios y ranking de fincas (`Word .docx` + `CSV` + `PNG` + `Imprimir Tesis`). |
| `/Farms` | **Mapa SIG Chinandega** | Mapa Leaflet con límite oficial de Chinandega (`NI-CI`) y sus **13 municipios** (`/chinandega_admin.geojson`), CRUD completo de fincas y selector interactivo de coordenadas con clic en el mapa. |
| `/Animals` | **Padrón Bovino & Expedientes** | Filtros múltiples, expediente deslizable en 5 pestañas, pasaporte QR (`/Traceability/Details`), exportación nativa **Word (`.docx`)** filtrada y CSV, y CRUD completo (alta con peso inicial, edición, baja lógica con motivo). |
| `/Reproduction` | **Planificación Reproductiva** | Control de gestaciones, alertas de partos y secado, exportación CSV y CRUD completo de eventos reproductivos. |
| `/Pastures` | **Potreros & Rotación Voisin** | Aforo en manzanas, carga admisible UGM, semáforo de descanso/ocupación y CRUD + rotación rápida. |
| `/Finance` | **Finanzas & Margen Neto** | Simulador paramétrico de precios/costos, gráfico semestral Ingresos vs Costos, Top vientres rentables y tabla consolidada con totales + CSV. |
| `/Reports` | **Informe Oficial SHA-256** | Reporte institucional imprimible y descargable en **Word (`.docx` / OOXML ECMA-376)** y CSV con tablas consolidadas, código único, huella criptográfica `SHA-256` y firmas de validación. |
| `/Farmers` | **Directorio de Ganaderos** | Gestión de productores de la APK: CRUD completo, restablecimiento de clave BCrypt y protección ante borrado con fincas activas. |
| `/Catalogs` | **Catálogos Maestros** | Administración de Razas, Enfermedades y Medicamentos con validación de integridad referencial antes de eliminar. |
| `/SyncLogs` | **Auditoría Sync** | Trazabilidad cronológica de sincronizaciones desde campo con enlace directo a coordenadas GPS. |
| `/Settings/Users` | **Usuarios Web** | Administración de cuentas de Administradores y Supervisores, cambio de contraseña y reactivación de cuentas. |

---

## 6. Endpoints de la API REST (.NET 9) y Seguridad

- **Autenticación**: `POST /api/auth/register`, `POST /api/auth/login`, `POST /api/web-auth/login` (Rate Limiting: 20 req/min por IP).
- **Sincronización Offline-First**: `GET /api/sync/health`, `GET /api/sync/pull`, `POST /api/sync/push`, `GET /api/sync/pull-user-data`, `GET /api/sync/backup-export`.
- **Analítica & Operación Web/API**: `/api/dashboard/*`, `/api/reproduccion/*`, `/api/catalogos/*`, `/api/images/*`, `/api/web-auth/ganaderos`, `/api/web-auth/auditoria-sync`.

### Variables de entorno requeridas (nunca en Git)
| Variable | Obligatoria | Propósito |
| :--- | :---: | :--- |
| `ConnectionStrings__DefaultConnection` | Sí | Cadena de conexión PostgreSQL (Neon DB) |
| `Jwt__Key` | Sí | Clave simétrica JWT ($\ge 32$ caracteres) |
| `Cors__AllowedOrigins` | Recomendado | Orígenes web permitidos separados por coma |
| `Bootstrap__AdminKey` | Opcional | Protege la creación inicial del primer usuario administrador |
| `Database__FailOnMigrationError` | Opcional | `true` detiene el arranque si falla una migración |

### Ejecución local del Portal Web y API
```powershell
# Portal Web Ejecutivo (Razor Pages .NET 9)
dotnet run --project "WEB Ganadero\WEB\WEB\WEB.csproj"

# API REST (.NET 9)
dotnet run --project "API\API\API.csproj"
```

---

## 7. Entregables Documentales, Diagramas y Capturas de Ingeniería

- **Monografía Oficial UNAN-León (`.docx`, con Anexo 6 Manual)**: [`docs/Monografia_Tesis_Ganaderia_NIC_UNAN_Leon.docx`](docs/Monografia_Tesis_Ganaderia_NIC_UNAN_Leon.docx) (y copia en [`Documentacion tesis.docx`](Documentacion%20tesis.docx)).
- **Manual Independiente de Usuario, Arquitectura y Funcionalidad (`.docx`)**: [`docs/Manual_Usuario_Arquitectura_Ganaderia_NIC.docx`](docs/Manual_Usuario_Arquitectura_Ganaderia_NIC.docx).
- **Presentación de Defensa de Tesis (20 diapositivas `.pptx`)**: [`docs/Presentacion_Tesis_Ganaderia_NIC.pptx`](docs/Presentacion_Tesis_Ganaderia_NIC.pptx) (y copia en [`presentacion.pptx`](presentacion.pptx)).
- **Diagramas Vectoriales UML 2.5, DER, Secuencia y Estados (`docs/assets/diagrams/`)**:
  - `01_arquitectura_general_despliegue.png` — Arquitectura en 3 capas y despliegue.
  - `02_uml_casos_uso_sistema.png` — Casos de Uso integrados (CU-01 a CU-18).
  - `03_uml_clases_backend_dominio.png` — Clases Backend `.NET 9` y `ZootecniaHelper`.
  - `04_uml_clases_movil_flutter.png` — Clases App Móvil Flutter y SQLite v9.
  - `05_diagrama_entidad_relacion_der.png` — DER completo (21 tablas PostgreSQL + 16 SQLite).
  - `06_uml_secuencia_sync_auth.png` — Secuencia JWT/Cookie y Sync Idempotente Anti-IDOR.
  - `07_maquina_estados_zootecnia.png` — Máquinas de estado (Reproducción, Retiro y Voisin).
- **Capturas Reales del Portal Web Rematerializado (`docs/assets/capturas/`)**: `01_web_dashboard_resumen.png` a `11_web_synclogs.png`.
