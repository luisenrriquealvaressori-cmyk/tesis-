# DOCUMENTACIÓN TÉCNICA DE PRÓXIMAS ACTUALIZACIONES: TROPICALIZACIÓN AGROSTATS NICARAGUA (v2.0)

## 📌 1. Visión General de la Versión 2.0

La versión 2.0 de **AgroStats** representa la evolución del sistema desde un gestor genérico de registros hacia una **plataforma AgroTech especializada para la ganadería nicaragüense y centroamericana**. 

Esta actualización adapta las reglas de negocio, la base de datos y la interfaz de usuario para alinearse con:
1. **La normativa legal de trazabilidad e inocuidad del Instituto de Protección y Sanidad Agropecuaria (IPSA / SNITB)**.
2. **El sistema productivo predominante de Doble Propósito (leche y carne)**.
3. **Las unidades de medida locales (Manzanas)** y la planificación ante el **estrés hídrico estival (verano/invierno)**.
4. **Indicadores zootécnicos avanzados** para la toma de decisiones ejecutivas en el sector ganadero.

---

## 🇳🇮 2. Trazabilidad y Cumplimiento Normativo Nacional (IPSA / SNITB)

### A. Arete Electrónico Oficial IPSA (SNITB)
Nicaragua exige la identificación individual del hato mediante el **Sistema Nacional de Identificación y Trazabilidad Bovina (SNITB)** administrado por el IPSA.

- **Estructura del Código**: 14 dígitos numéricos en formato `152 XXXXXXXXXXX` (donde `152` es el código ISO del país Nicaragua).
- **En la Base de Datos**:
  - Tabla `animales`: Se añade la columna `arete_ipsa_14_digitos` (`VARCHAR(14)`, indexada y única por país).
- **Validación en App Móvil**: Máscara de entrada en `animal_registration_screen.dart` y validación de expresión regular `^152\d{11}$`.
- **Integración con Hardware**: Captura del arete oficial vía código de barras/QR o escáner Bluetooth EID (bastones Tru-Test / Allflex).

### B. Movilización Ganadera: Guías de Traslado y Carta de Venta
Para trasladar animales entre fincas o enviarlos al matadero/subasta, el ganadero requiere amparo legal.

```mermaid
graph LR
    A["Lote de Ganado Seleccionado"] --> B["Registro de Guía de Traslado"]
    B --> C["Carta de Venta Municipal (Alcaldía)"]
    B --> D["Guía de Movilización IPSA (Sanidad)"]
    C & D --> E["Emisión de PDF / QR de Traslado"]
```

- **Nueva Entidad `guias_traslado`**:
  - `id`, `finca_origen_id`, `finca_destino_id`, `numero_guia_ipsa`, `carta_venta_alcaldia`, `placa_vehiculo`, `nombre_chofer`, `fecha_emision`, `total_cabezas`.
- **En App Móvil (`logistics_screen.dart`)**: Formulario para pre-llenar y registrar la guía de movimiento antes del embarque.

### C. Registro del Fierro (Marca de Fuego)
El Fierro grabado al hierro candente es el comprobante legal de propiedad registrado en las alcaldías municipales.

- **En la Entidad `fincas`**: Columna `url_foto_fierro` (`TEXT/VARCHAR`).
- **En el Registro de Finca (`farm_setup_screen.dart`)**: Botón para tomar fotografía directa del fierro o de la hoja de registro municipal.

---

## 🐄 3. Adaptación al Sistema de Doble Propósito

### A. Ordeño con Apoyo del Ternero
En la ganadería nicaragüense con encastes zebuínos (Brahman $\times$ Pardo Suizo / Holstein / Reyna), la vaca requiere la estimulación del ternero para la bajada de la leche.

- **Columna en `produccion_leche`**: `apoyo_ternero` (`BOOLEAN`, por defecto `TRUE`).
- **Fórmula de Estimación Biológica Total**:
  $$\text{Volumen Biológico Real (L)} = \text{Litros en Balde} + \begin{cases} 1.75 \text{ L} & \text{si } \text{apoyo\_ternero} = \text{TRUE} \\ 0 \text{ L} & \text{si } \text{apoyo\_ternero} = \text{FALSE} \end{cases}$$
- **Impacto**: Refleja la producción real de la vaca y evita subestimar la capacidad láctea de vacas que alimentan crías pesadas.

### B. Peso Ajustado al Destete a 205 Días
Evaluación de la eficiencia biológica de la vaca madre a través del desempeño de su ternero al destete (7-8 meses):

$$\text{Peso Ajustado 205d (kg)} = \left( \frac{\text{Peso Destete} - \text{Peso Nacimiento}}{\text{Edad en Días al Destete}} \right) \times 205 + \text{Peso Nacimiento}$$

- **Métrica de Eficiencia Materna (%)**:
  $$\text{Eficiencia Materna (\%)} = \frac{\text{Peso Ajustado Destete Ternero (kg)}}{\text{Peso Adulto Vaca Madre (kg)}} \times 100$$
  - *Meta Zootécnica*: Aportar $\ge 45\%$ del peso de la madre al destete.

---

## ☀️ 4. Gestión de Tierras, Pastos y Estrés Hídrico Estival

### A. Unidad de Medida Agraria: Manzana (mz)
- **Factor de Conversión**: $1 \text{ Manzana (mz)} = 0.7049 \text{ Hectáreas} = 7,049.25 \text{ m}^2$.
- **Ajuste en Sistema**:
  - Toda la superficie de la finca se registra en **Manzanas**.
  - La Carga Animal se calcula y muestra en **UGM / Manzana**:
    $$\text{Carga Animal (UGM/mz)} = \frac{\text{UGM Totales de la Finca}}{\text{Manzanas Totales de Pasto Effective}}$$

### B. Módulo de Potreros y Rotación de Pastos
- **Nueva Entidad `potreros`**:
  - `id`, `finca_id`, `nombre`, `area_manzanas`, `tipo_pasto` (Mombasa, Brizantha, Estrella, Retana, Gamba), `estado` (Ocupado, Descanso, Mantenimiento), `dias_descanso_acumulados`.
- **Nueva Entidad `traslados_pastoreo`**:
  - `id`, `lote_id`, `potrero_id`, `fecha_ingreso`, `fecha_salida`, `dias_ocupacion`.

### C. Suplementación Estratégica de Verano
Registro de insumos de alimentación para afrontar el verano (diciembre a mayo):

- **Tipos de Suplemento**: Silo de Maíz/Sorgo, Pacas de Pasto, Melaza-Urea, Pollinaza, Harina de Coquito.
- **Análisis Costo-Beneficio en Dashboard**: Muestra la correlación entre el gasto en suplementación ($/mz/mes) vs. la retención de litros de leche y masa corporal durante la sequía.

---

## 🩺 5. Sanidad Endémica y Tratamientos Masivos

### A. Catálogo Semilla de Patologías Endémicas
Configuración de enfermedades típicas del trópico nicaragüense en la tabla `enfermedades`:

1. **Anaplasmosis y Babesiosis ("Ranilla Roja / Ranilla Blanca")**: Transmitida por garrapata (*Rhipicephalus microplus*).
2. **Carbón Sintomático ("Pierna Negra")**: *Clostridium chauvoei*.
3. **Rabia Paralítica Bovina**: Transmitida por murciélago hematófago (*Desmodus rotundus*).
4. **Tórsalos**: Larva de *Dermatobia hominis*.
5. **Estomatitis Vesicular**: Falsa aftosa.

### B. Tratamientos Masivos por Lote
Permite aplicar intervenciones sanitarias a todo un grupo de animales simultáneamente desde la app móvil:

- **Entidad `registros_salud_masivos`**:
  - `id`, `finca_id`, `potrero_id` / `lote_id`, `medicamento_id`, `tipo_tratamiento` (Baño Garrapaticida, Vacunación Oficial, Desparasitación), `dosis_unidad`, `fecha_aplicacion`.
- **Aplicación Automática**: El backend propaga el registro de tratamiento a todos los bovinos activos dentro del lote seleccionado.

---

## 📊 6. Nuevos Indicadores Zootécnicos para el Dashboard (.NET 9 & React)

El backend procesará las siguientes métricas de alto nivel para la consola de supervisión web:

```mermaid
graph TD
    A["Base de Datos PostgreSQL"] --> B["Servicio de Métricas Zootécnicas (.NET 9)"]
    B --> C["IEP (Intervalo Entre Partos)"]
    B --> D["Días Abiertos"]
    B --> E["Tasa de Natalidad %"]
    B --> F["UGM / Manzana"]
    C & D & E & F --> G["Torre de Control Web (React / Recharts)"]
```

### Detalle de Fórmulas e Indicadores:

1. **Intervalo Entre Partos (IEP)**:
   $$\text{IEP (Días)} = \text{Promedio} \left( \text{Fecha Parto Actual}_i - \text{Fecha Parto Anterior}_i \right)$$
   - *Meta*: $365 - 410 \text{ días}$.
   - *Alerta*: **Semaforización Roja** si $\text{IEP} > 450 \text{ días}$ (Vaca improductiva).

2. **Días Abiertos**:
   $$\text{Días Abiertos} = \text{Fecha Concepción Confirmada} - \text{Fecha Último Parto}$$
   - *Meta*: $80 - 110 \text{ días}$.

3. **Tasa de Natalidad Anual (%)**:
   $$\text{Natalidad (\%)} = \left( \frac{\text{Total de Terneros Nacidos Vivos en los Últimos 12 Meses}}{\text{Total de Vacas Aptas para Reproducción}} \right) \times 100$$
   - *Meta*: $> 75\%$.

---

## 📱 7. Usabilidad e Innovación Tecnológica en Campo

### A. Modo "Sol Intenso" (Alto Contraste)
- Diseñado para operadores de campo que utilizan la app bajo la luz directa del sol a mediodía en el corral.
- Configurable en `theme/app_theme.dart`: Paleta de colores con fondo blanco puro `#FFFFFF`, texto negro `#000000` y botones amarillos con bordes negros de alta visibilidad.

### B. Conectividad Bluetooth para Bastones EID (IoT)
- Integración del paquete `flutter_blue_plus` en la aplicación Flutter.
- Escucha pasiva de sockets Bluetooth SPP/BLE para recibir tramas de lectura de aretes emitidos por bastones de lectura electrónica (Marcas: Tru-Test, Allflex, Datamars).

### C. Dictado por Voz Manos Libres (Speech-to-Text)
- Utiliza la API nativa de micrófono en dispositivos Android/iOS para dictar novedades de salud u ordeño mientras se manipula el ganado.
- Ejemplo de comando dictado: `"Vaca 105 tres litros am"` $\rightarrow$ Transcripción e inserción estructurada.

### D. Resúmenes Automáticos por WhatsApp
- Implementación de un **Background Hosted Service** en .NET 9 (`WhatsAppReportService.cs`).
- Genera y envía cada domingo a las 6:00 PM un mensaje de resumen vía API WhatsApp Business al dueño de la finca con:
  - Total litros de leche producidos en la semana.
  - Vacas próximas a parir en los siguientes 7 días.
  - Alertas de retiro sanitario vigentes.

---

## 🗄️ 8. Esquema Completo de Base de Datos v2.0

```mermaid
erDiagram
    departamentos ||--|{ municipios : contiene
    municipios ||--|{ comarcas : contiene
    municipios ||--|{ fincas : ubica
    usuarios_app ||--|{ fincas : administra
    
    fincas ||--|{ potreros : divide
    fincas ||--|{ animales : aloja
    fincas ||--|{ guias_traslado : origina
    
    potreros ||--o{ traslados_pastoreo : recibe
    lotes_ganado ||--|{ animales : agrupa
    lotes_ganado ||--o{ traslados_pastoreo : mueve
    
    razas_bovinas ||--|{ animales : clasifica
    animales ||--o{ produccion_leche : genera
    animales ||--o{ registros_salud : padece
    animales ||--o{ registros_reproductivos : ejecuta
    animales ||--o{ pesajes : registra
    
    enfermedades ||--|{ registros_salud : diagnostica
    medicamentos ||--|{ tratamientos : suministra
    registros_salud ||--o{ tratamientos : aplica
```

---

## 🌐 9. Nuevos Endpoints de la API REST (.NET 9)

| Método | Endpoint | Descripción |
| :--- | :--- | :--- |
| `GET` | `/api/fincas/{id}/potreros` | Obtiene el listado de potreros de una finca con sus superficies en Manzanas. |
| `POST` | `/api/fincas/{id}/potreros` | Crea o actualiza la configuración de un potrero. |
| `POST` | `/api/guias-traslado` | Registra una nueva Guía de Traslado IPSA y Carta de Venta. |
| `GET` | `/api/guias-traslado/finca/{id}` | Lista el historial de movilizaciones ganaderas de la finca. |
| `POST` | `/api/tratamientos/masivo` | Aplica un tratamiento sanitario (ej. baño garrapaticida) a todo un lote/potrero. |
| `GET` | `/api/dashboard/kpis-zootecnicos` | Devuelve IEP, Días Abiertos, Natalidad % y Carga UGM/mz por finca y nacional. |
| `POST` | `/api/fincas/{id}/upload-fierro` | Sube la imagen del fierro de marca municipal de la finca. |

---

## 🏁 10. Hoja de Ruta de Implementación (Roadmap)

```mermaid
timeline
    title Plan de Desarrollo e Implementación v2.0
    Fase 1 : Base de Datos & Migraciones : Ampliación de esquemas en EF Core y Drift ORM : Inserción de catálogos endémicos nicaragüenses
    Fase 2 : Core Backend & APIs : Desarrollo de endpoints de potreros y guías IPSA : Implementación de cálculos zootécnicos (IEP, UGM/mz)
    Fase 3 : App Móvil Flutter : Pantallas de Potreros, Guías y Ordeño con Ternero : Incorporación de Arete IPSA (14 dígitos) y Modo Sol Intenso
    Fase 4 : Panel Web & Integraciones : Widgets de IEP y Natalidad en Dashboard React : Servicio de reportes por WhatsApp e integración Bluetooth
```
