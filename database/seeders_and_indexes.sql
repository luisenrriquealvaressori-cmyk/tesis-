-- ============================================================================
-- AGROSTATS (GANADERO SMART) - ÍNDICES DE RENDIMIENTO Y VISTAS ZOOTÉCNICAS
-- Módulo DBA / Data Architect
-- ============================================================================

-- 1. ÍNDICES DE RENDIMIENTO PARA ALTA CONCURRENCIA Y CONSULTAS ZOOTÉCNICAS
-- ----------------------------------------------------------------------------

-- Índices en Producción de Leche (Acelera agregaciones y promedios diarios)
CREATE INDEX IF NOT EXISTS idx_produccion_leche_animal_fecha 
    ON produccion_leche (animal_id, fecha DESC);

CREATE INDEX IF NOT EXISTS idx_produccion_leche_fecha 
    ON produccion_leche (fecha DESC);

-- Índices en Salud y Tratamientos (Optimiza alertas sanitarias de tiempo de carencia)
CREATE INDEX IF NOT EXISTS idx_registros_salud_animal_fecha 
    ON registros_salud (animal_id, fecha_deteccion DESC);

CREATE INDEX IF NOT EXISTS idx_tratamientos_registro_med 
    ON tratamientos (registro_salud_id, medicamento_id);

-- Índices en Animales (Optimiza censo, UGM y filtro por finca)
CREATE INDEX IF NOT EXISTS idx_animales_finca_estado 
    ON animales (finca_id, estado, is_deleted);

CREATE INDEX IF NOT EXISTS idx_animales_sexo_nacimiento 
    ON animales (sexo, fecha_nacimiento);

CREATE INDEX IF NOT EXISTS idx_animales_finca_arete 
    ON animales (finca_id, identificacion);

-- Índices en Pesajes (Acelera cálculo de ganancia de peso diaria GDP)
CREATE INDEX IF NOT EXISTS idx_pesajes_animal_fecha 
    ON pesajes (animal_id, fecha_pesaje DESC);

-- Índices en Registros Reproductivos (Acelera cálculo de días abiertos y proyección de partos)
CREATE INDEX IF NOT EXISTS idx_reproductivos_animal_evento 
    ON registros_reproductivos (animal_id, tipo_evento, fecha_evento DESC);

-- Índices en Auditoría y Sincronización Móvil
CREATE INDEX IF NOT EXISTS idx_auditoria_logs_usuario_fecha 
    ON auditoria_logs (usuario_app_id, fecha_sincronizacion DESC);


-- 2. VISTAS ZOOTÉCNICAS CALCULADAS
-- ----------------------------------------------------------------------------

-- A. Vista de Alertas Sanitarias Activas (Retiro de Leche por Medicación)
CREATE OR REPLACE VIEW v_alertas_retiro_sanitario AS
SELECT 
    a.id AS animal_id,
    a.identificacion AS codigo_animal,
    f.id AS finca_id,
    f.nombre AS nombre_finca,
    u.nombre AS nombre_ganadero,
    u.telefono AS telefono_ganadero,
    e.nombre AS enfermedad,
    m.nombre_comercial AS medicamento,
    m.dias_retiro_leche,
    rs.fecha_deteccion AS fecha_tratamiento,
    (rs.fecha_deteccion + (m.dias_retiro_leche || ' days')::INTERVAL) AS fecha_fin_retiro,
    CASE 
        WHEN CURRENT_DATE <= (rs.fecha_deteccion + (m.dias_retiro_leche || ' days')::INTERVAL)::DATE THEN TRUE 
        ELSE FALSE 
    END AS en_retiro_activo
FROM registros_salud rs
JOIN animales a ON rs.animal_id = a.id
JOIN fincas f ON a.finca_id = f.id
JOIN usuarios_app u ON f.usuario_app_id = u.id
JOIN enfermedades e ON rs.enfermedad_id = e.id
JOIN tratamientos t ON t.registro_salud_id = rs.id
JOIN medicamentos m ON t.medicamento_id = m.id
WHERE a.is_deleted = FALSE AND rs.is_deleted = FALSE;


-- B. Vista de Rendimiento Lácteo Diario y Conversión a Masa
CREATE OR REPLACE VIEW v_rendimiento_lechero_diario AS
SELECT 
    f.id AS finca_id,
    f.nombre AS nombre_finca,
    pl.fecha::DATE AS fecha_produccion,
    COUNT(DISTINCT pl.animal_id) AS total_vacas_ordenadas,
    SUM(pl.volumen_litros) AS total_litros,
    ROUND(SUM(pl.volumen_litros) * 1.032, 2) AS total_kg_leche,
    ROUND(AVG(pl.volumen_litros), 2) AS promedio_litros_por_vaca
FROM produccion_leche pl
JOIN animales a ON pl.animal_id = a.id
JOIN fincas f ON a.finca_id = f.id
WHERE pl.is_deleted = FALSE AND a.is_deleted = FALSE
GROUP BY f.id, f.nombre, pl.fecha::DATE;


-- 3. CATÁLOGOS MAESTROS OFICIALES (SEEDERS)
-- ----------------------------------------------------------------------------

-- Razas Bovinas con Propósito Zootécnico
INSERT INTO razas_bovinas (id, nombre, origen_genetico, proposito, descripcion) VALUES
    ('a0000001-0000-0000-0000-000000000001', 'Brahman', 'Bos indicus (India / América)', 2, 'Raza cárnica por excelencia, alta rusticidad y adaptabilidad al trópico.'),
    ('a0000001-0000-0000-0000-000000000002', 'Holstein Friesian', 'Bos taurus (Países Bajos)', 1, 'Mayor productora de leche a nivel mundial.'),
    ('a0000001-0000-0000-0000-000000000003', 'Jersey', 'Bos taurus (Isla de Jersey)', 1, 'Alta concentración de sólidos totales y grasa butírica en leche.'),
    ('a0000001-0000-0000-0000-000000000004', 'Girolando', 'Cruce Sintético (Gir x Holstein)', 1, 'Alta productividad lechera con excelente tolerancia térmica tropical.'),
    ('a0000001-0000-0000-0000-000000000005', 'Pardo Suizo', 'Bos taurus (Suiza)', 3, 'Doble propósito con excelente calidad de ubre y longevidad.'),
    ('a0000001-0000-0000-0000-000000000006', 'Gyr Lechero', 'Bos indicus (India / Brasil)', 1, 'Línea cebuina lechera ideal para cruces en clima cálido.')
ON CONFLICT (id) DO NOTHING;

-- Medicamentos con Tiempos de Carencia (Días de Retiro Sanitario)
INSERT INTO medicamentos (id, nombre_comercial, principio_activo, tipo, via_administracion, dosis_sugerida, dias_retiro_leche) VALUES
    ('b0000001-0000-0000-0000-000000000001', 'Oxitetraciclina LA 200', 'Oxitetraciclina', 'Antibiótico', 'Intramuscular profunda', '1 ml por cada 10 kg', 4),
    ('b0000001-0000-0000-0000-000000000002', 'Penicilina G Procaínica', 'Bencilpenicilina', 'Antibiótico', 'Intramuscular', '1 ml por cada 25 kg', 3),
    ('b0000001-0000-0000-0000-000000000003', 'Ivermectina 1%', 'Ivermectina', 'Antiparasitario', 'Subcutánea', '1 ml por cada 50 kg', 28),
    ('b0000001-0000-0000-0000-000000000004', 'Flunixin Meglumina', 'Flunixino', 'Antiinflamatorio', 'Intravenosa / Intramuscular', '2 ml por cada 45 kg', 2),
    ('b0000001-0000-0000-0000-000000000005', 'Ceftiofur Sódico', 'Ceftiofur', 'Antibiótico Cefalosporina', 'Intramuscular / Subcutánea', '1 ml por cada 50 kg', 0)
ON CONFLICT (id) DO NOTHING;
