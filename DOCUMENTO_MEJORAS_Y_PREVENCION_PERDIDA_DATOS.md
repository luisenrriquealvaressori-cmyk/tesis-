# DOCUMENTO TÉCNICO: MEJORAS DE INTERFAZ Y SISTEMA INTEGRAL DE PREVENCIÓN DE PÉRDIDA DE DATOS (AGROSTATS)

**Proyecto:** Sistema de Gestión Ganadera AgroStats (Web & Móvil)  
**Fecha:** Julio 2026  
**Autor:** Equipo de Desarrollo / Antigravity AI  

---

## 📋 1. INTRODUCCIÓN Y OBJETIVOS

El presente documento consolida la arquitectura, diseño e implementación de las mejoras visuales (UI/UX) y la estrategia integral de **Prevención de Pérdida de Datos** para las plataformas Web (React/TypeScript) y Móvil (Flutter/Dart) del sistema AgroStats.

El objetivo principal es garantizar que:
1. **La interfaz de usuario web** sea moderna, fluida, adaptativa y visualmente impactante.
2. **La aplicación móvil** cuente con una revisión profunda de usabilidad, legibilidad y navegación optimizada para el trabajo de campo en fincas ganaderas.
3. **Ningún dato ingresado por el usuario** (registros de animales, producciones de leche, tratamientos sanitarios, reproducciones o datos de finca) se pierda ante eventos imprevistos como:
   - Caídas de señal o conectividad a internet.
   - Cierre accidental del navegador o navegación fuera del formulario en la web.
   - Salida involuntaria de la pantalla en la app móvil (botón físico o gestos de retroceso).
   - Apagado inesperado del dispositivo móvil por batería agotada durante el registro de datos.

---

## 🎨 2. MEJORAS DE INTERFAZ Y EXPERIENCIA DE USUARIO (UI/UX)

### A. Plataforma Web (`WEB/web`)
* **Sistema de Diseño y Tokens CSS**:
  - Implementación de paleta de colores curada basada en verde esmeralda y tonos tierra naturales (representando el entorno agropecuario).
  - Tipografía moderna `Outfit` para encabezados y `Inter` para cuerpos de texto.
  - Tarjetas con efecto *Glassmorphism* (`backdrop-filter: blur`) con bordes sutiles y transiciones suaves.
* **Componentes Visuales Enriquecidos**:
  - **Tabla de Bovinos y Catálogos**: Headers pegajosos (*sticky headers*), animación de carga tipo *shimmer skeleton*, indicadores visuales de semáforo de salud (Sana, Enferma, En Tratamiento) y badges de propósito zootécnico.
  - **Drawer de Detalle de Bovino (`AnimalDrawer.tsx`)**: Pestañas navegables con micro-interacciones para explorar el pedigree, historial de ordeño y expediente sanitario de cada animal.
  - **Filtros Avanzados**: Panel lateral desplegable con filtros multicriterio (sexo, estado sanitario, finca, rango de edad) y exportación a CSV instantánea.

### B. Aplicación Móvil (`app/lib`)
* **Diseño Orientado al Campo**:
  - Tarjetas de alta legibilidad bajo luz solar directa.
  - Áreas de toque ampliadas (mínimo `48dp x 48dp`) facilitando el uso en dispositivos móviles con guantes o en movimiento.
  - Formularios divididos en pasos claros (*Steppers* intuitivos) en el registro de animales, ordeños y eventos de salud.
* **Retroalimentación Visual Inmediata**:
  - Indicadores del estado de sincronización (`Synced`, `Pending`, `Offline`, `Syncing`) visibles en el Dashboard y Centro de Sincronización.
  - Diálogos informativos y notificaciones toast no obstructivas (`AppNotificationService`).

---

## 🛡️ 3. ARQUITECTURA DE PREVENCIÓN DE PÉRDIDA DE DATOS

Para erradicar la pérdida de información en ambos entornos, se han diseñado cuatro capas de protección:

```mermaid
graph TD
    A["Entrada de Datos del Usuario"] --> B{"Plataforma"}
    
    B -->|Aplicación Web| C["useFormDraft Hook"]
    C -->|Auto-guardado continuo| D[("localStorage / sessionStorage")]
    C --> E["useUnsavedChangesGuard Hook"]
    E -->|Bloqueo de Navegación / beforeunload| F["Advertencia de Cambios Sin Guardar"]
    
    B -->|Aplicación Móvil| G["DraftStorageService"]
    G -->|Auto-guardado en tiempo real| H[("SharedPreferences / Local Storage")]
    G --> I["PopScope Interceptor"]
    I -->|Confirmación de Salida| J["Diálogo: Conservar Borrador / Descartar"]
    
    G --> K["SQLite Transaccional (db.transaction)"]
    K -->|Garantía de Persistencia Local| L["Sincronización Offline-First (SyncProvider)"]
```

---

### A. Prevención de Pérdida de Datos en la WEB

1. **Auto-guardado de Borradores (`useFormDraft`)**:
   - Cada pulsación de tecla en formularios de creación o edición persiste automáticamente el estado en `localStorage` con la clave correspondiente (ejemplo: `draft_animal_registration`).
   - Al recargar la página o volver a abrir el modal/formulario, el sistema detecta el borrador pendiente y ofrece restaurar todos los campos inmediatamente.
   - Tras enviar exitosamente el formulario al servidor, el borrador se destruye automáticamente.

2. **Protección de Navegación (`useUnsavedChangesGuard`)**:
   - Intercepta el evento nativo del navegador `window.onbeforeunload` para mostrar la advertencia nativa si el formulario está en estado "sucio" (*dirty state*).
   - Captura la navegación de rutas en el cliente (SPA) evitando que el usuario cambie de pestaña dentro de la aplicación web sin haber guardado sus cambios.

3. **Banner de Estado de Red (`ConnectivityBanner`)**:
   - Monitoriza los eventos `online` / `offline` del navegador.
   - Presenta un aviso flotante cuando se interrumpe la conexión a internet, previniendo intentos de envío que puedan fallar en la red.

---

### B. Prevención de Pérdida de Datos en la MÓVIL

1. **Gestión de Borradores de Campo (`DraftStorageService`)**:
   - Persistencia local inmediata mediante `SharedPreferences` para cada formulario clave (`animal_registration`, `milking_registration`, `health_record`, `reproductive_record`, `farm_setup`).
   - Si la aplicación es cerrada bruscamente por el sistema operativo para liberar memoria o si el teléfono se apaga por batería baja, el progreso acumulado en el formulario se conserva intacto.

2. **Intercepción de Salida Involuntaria (`PopScope`)**:
   - Envoltura de todas las pantallas de captura en el widget `PopScope` de Flutter.
   - Al presionar la flecha de regreso en la app bar o el botón/gesto nativo de atrás del sistema, se despliega un diálogo emergente:
     > **"Tienes cambios sin guardar"**  
     > *¿Deseas guardar los datos como borrador para continuar después, descartar los cambios o seguir editando?*

3. **Transacciones Atómicas en SQLite (`LocalDatabase`)**:
   - Todas las inserciones y actualizaciones en la base de datos SQLite se envuelven estrictamente en bloques `db.transaction((txn) async { ... })`.
   - Si una operación falla a mitad de proceso (por ejemplo, al insertar un registro sanitario junto a sus síntomas asociados), SQLite realiza un *rollback* completo, evitando registros incompletos o corruptos.
   - Se mantiene habilitada la verificación de llaves foráneas (`PRAGMA foreign_keys = ON;`).

4. **Cola Resiliente de Sincronización (`SyncProvider`)**:
   - Todo registro creado sin conexión a internet recibe la marca `is_synced = 0` (o `sync_status = 0`).
   - Los datos permanecen seguros en la memoria interna del teléfono sin límite de tiempo.
   - Al recuperar la señal de internet y confirmar disponibilidad del servidor backend (.NET 9), la sincronización procesa la cola mediante peticiones con **reintentos con backoff exponencial** (`_retryWithBackoff`).
   - Los datos locales solo cambian su estado a `is_synced = 1` cuando el servidor responde confirmando la correcta persistencia en PostgreSQL.

---

## 📊 4. MATRIZ DE COBERTURA DE FORMULARIOS Y ACCIONES

| Formulario / Módulo | Entorno | Auto-Guardado Borrador | Protección Al Salir | Persistencia Local |
| :--- | :---: | :---: | :---: | :---: |
| **Registro de Bovinos** | Web & Móvil | ✅ Sí | ✅ Sí | ✅ SQLite / PostgreSQL |
| **Registro de Ordeño** | Móvil | ✅ Sí | ✅ Sí | ✅ SQLite Local |
| **Control Sanitario** | Móvil | ✅ Sí | ✅ Sí | ✅ SQLite Local |
| **Evento Reproductivo** | Móvil | ✅ Sí | ✅ Sí | ✅ SQLite Local |
| **Configuración de Finca / Onboarding** | Web & Móvil | ✅ Sí | ✅ Sí | ✅ SQLite / Server |
| **Gestión de Catálogos** | Web | ✅ Sí | ✅ Sí | ✅ PostgreSQL API |
| **Gestión de Usuarios / Ganaderos** | Web | ✅ Sí | ✅ Sí | ✅ PostgreSQL API |

---

## 🚀 5. CONCLUSIONES Y PRÓXIMOS PASOS

Con la implementación de estas mejoras y salvaguardas:
- Se garantiza la **integridad absoluta de la información ganadera**, independientemente de las fluctuaciones de red en zonas rurales remotas.
- Se logra una experiencia visual moderna, fluida y satisfactoria en computadores de escritorio y dispositivos móviles.
- El sistema AgroStats cumple con los estándares más exigentes de disponibilidad offline-first y seguridad de datos.
