# 🎨 Sistema de Diseño Rural & Experiencia de Usuario: AgroStats (Ganadero Smart)
**Especialidad UX/UI & Ergonomía en Campo**

---

## 1. 🎯 Principios de Diseño para el Entorno Agropecuario

Diseñar para productores rurales y vaqueros en campo exige condiciones diferentes a las de una oficina:
1. **Alta Visibilidad bajo Luz Solar:** Contrastes extremos (WCAG AAA) para permitir lectura en potreros con alta radiación solar.
2. **Ergonomía con una Mano (One-Hand Operation):** Botones y áreas táctiles de al menos $48 \times 48\text{ px}$ accesibles con el pulgar mientras se trabaja con ganado.
3. **Claridad Inmediata de Estado (Offline-First):** Indicadores visuales siempre visibles que informen si los datos están sincronizados en la nube o guardados localmente.
4. **Semáforo Sanitario Inequívoco:** Señalética de advertencia para leche o carne no comercializable debido a periodos de retiro médico.

---

## 2. 🎨 Paleta Cromática y Tokens Visuales

```mermaid
graph LR
    Primary["🟢 Verde Agro (#10B981 / #059669)<br>Naturaleza, Fincas, OK"]
    DarkBg["⬛ Slate Profundo (#0F172A / #1E293B)<br>Fondo de Alto Contraste"]
    Warning["🟡 Ámbar Cuidado (#F59E0B)<br>Atención, Retiro Próximo"]
    Danger["🔴 Rojo Alerta (#EF4444)<br>Retiro Sanitario Activo"]
    Sync["🔵 Azul Enlace (#3B82F6)<br>Sincronización & Red"]
```

### Tabla de Tokens Semánticos
| Token | Código HEX | Uso Específico |
|---|---|---|
| `--color-bg-app` | `#0F172A` (Slate 900) | Fondo principal de alto contraste |
| `--color-surface` | `#1E293B` (Slate 800) | Tarjetas de información y listas |
| `--color-primary` | `#10B981` (Emerald 500) | Botones de acción principal (Guardar, Registrar) |
| `--color-sanitary-alert` | `#EF4444` (Red 500) | Banner de `⚠️ RETIRO SANITARIO` |
| `--color-sync-pending` | `#F59E0B` (Amber 500) | Icono de sincronización pendiente |
| `--color-sync-done` | `#10B981` (Emerald 500) | Icono de sincronización completada |

---

## 3. 🚨 Semáforo de Bioseguridad y Retiro Sanitario

Cuando un animal recibe tratamiento médico, la interfaz muestra tarjetas dinámicas con 3 estados:

```
┌─────────────────────────────────────────────────────────────┐
│ 🔴 [EN RETIRO SANITARIO] - Vaca #402 (La Pinta)             │
│ Medicamento: Oxitetraciclina LA 200                         │
│ Carencia: 4 días | 🚫 LECHE NO COMERCIALIZABLE              │
│ Fecha fin de retiro: 28/08/2026                             │
└─────────────────────────────────────────────────────────────┘
```

* **🟢 Estado Seguro:** El animal no tiene medicamentos activos. La leche es apta para comercialización.
* **🟡 Estado de Observación:** Animal con registro de salud en seguimiento o fecha de parto próxima.
* **🔴 Estado de Retiro Sanitario:** Bloqueo visual con texto en negrita y fondo rojo de advertencia.

---

## 4. 📱 Componentes Táctiles Móviles (Flutter)

* **Botón de Registro Rápido (Floating Action Button):**
  * Diámetro de $64\text{ px}$.
  * Ubicado en la esquina inferior derecha para alcance con una mano.
* **Selectores de Jornada de Ordeño:**
  * Dos botones tipo *Segmented Pill* de gran tamaño: `☀️ AM` y `🌙 PM`.
* **Teclado Numérico Directo:**
  * Al ingresar litros de leche o peso, se activa automáticamente el teclado numérico decimal (`TextInputType.numberWithOptions(decimal: true)`).

---

## 5. 💻 Componentes del Dashboard Web (React / Tailwind)

* **Tarjetas KPI con Doble Unidad:**
  * Litros producidos acompañados automáticamente de la masa estimada en Kilogramos ($\times 1.032$).
* **Filtros Geográficos Dinámicos:**
  * Selector en cascada: Departamento ➔ Municipio ➔ Finca.
* **Monitoreo de Censo y UGM:**
  * Gráfico de distribución del hato por categoría (Vacas, Toros, Vaquillas, Terneros).
