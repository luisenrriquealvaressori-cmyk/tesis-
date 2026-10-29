-- ==============================================================================
-- POSTGIS DDL & DML: CAPAS VECTORIALES ADMINISTRATIVAS DE CHINANDEGA, NICARAGUA
-- ==============================================================================
-- Autor: Ingeniero SIG & Especialista en Bases de Datos Espaciales
-- SRID: EPSG:4326 (WGS 84 Geodésico)
-- ==============================================================================

-- 1. Habilitar extensión espacial PostGIS
CREATE EXTENSION IF NOT EXISTS postgis;

-- 2. Creación de la tabla de municipios y departamento
CREATE TABLE IF NOT EXISTS chinandega_municipios (
    id SERIAL PRIMARY KEY,
    osm_id BIGINT UNIQUE NOT NULL,
    nombre VARCHAR(150) NOT NULL,
    admin_level INT NOT NULL, -- 4 = Departamento, 6 = Municipio
    tipo_entidad VARCHAR(50) NOT NULL,
    iso3166_2 VARCHAR(20),
    wikidata VARCHAR(50),
    geom GEOMETRY(MultiPolygon, 4326) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 3. Índice espacial GIST para aceleración de consultas de contención, intersección y distancia
CREATE INDEX IF NOT EXISTS idx_chinandega_municipios_geom 
    ON chinandega_municipios USING GIST (geom);

-- 4. Índice B-Tree para búsquedas por nombre y nivel administrativo
CREATE INDEX IF NOT EXISTS idx_chinandega_municipios_admin_level 
    ON chinandega_municipios (admin_level);
CREATE INDEX IF NOT EXISTS idx_chinandega_municipios_nombre 
    ON chinandega_municipios (nombre);

-- ==============================================================================
-- 5. VISTA DE MÉTRICAS ESPACIALES CALCULADAS (ÁREAS, PERÍMETRO Y CENTROIDES)
-- ==============================================================================
CREATE OR REPLACE VIEW v_chinandega_metricas_espaciales AS
SELECT 
    osm_id,
    nombre,
    admin_level,
    tipo_entidad,
    iso3166_2,
    wikidata,
    -- Área geodésica exacta en Kilómetros Cuadrados (proyectada sobre esferoide WGS84)
    ROUND((ST_Area(geom::geography) / 1000000.0)::numeric, 2) AS area_km2,
    -- Área geodésica en Hectáreas (1 km² = 100 ha)
    ROUND(((ST_Area(geom::geography) / 1000000.0) * 100.0)::numeric, 2) AS area_ha,
    -- Perímetro geodésico en Kilómetros
    ROUND((ST_Perimeter(geom::geography) / 1000.0)::numeric, 2) AS perimetro_km,
    -- Coordenadas X/Y (Longitud / Latitud) del centroide geométrico
    ROUND(ST_X(ST_Centroid(geom))::numeric, 6) AS centroide_lon,
    ROUND(ST_Y(ST_Centroid(geom))::numeric, 6) AS centroide_lat,
    -- Geometría puntual del centroide (Point EPSG:4326)
    ST_Centroid(geom) AS geom_centroide,
    -- Geometría original MultiPolygon
    geom
FROM chinandega_municipios
ORDER BY admin_level ASC, nombre ASC;

-- ==============================================================================
-- 6. CONSULTAS DE VERIFICACIÓN Y CONTROL DE CALIDAD SIG
-- ==============================================================================

-- A. Resumen de conteo y entidades cargadas (Esperado: 1 Depto + 13 Municipios = 14 entidades)
SELECT 
    admin_level,
    tipo_entidad,
    COUNT(*) AS total_entidades,
    ROUND(SUM(area_km2), 2) AS area_total_km2
FROM v_chinandega_metricas_espaciales
GROUP BY admin_level, tipo_entidad
ORDER BY admin_level;

-- B. Listado detallado de los 13 Municipios con sus áreas y centroides
SELECT 
    osm_id,
    nombre,
    area_km2,
    area_ha,
    perimetro_km,
    centroide_lon,
    centroide_lat
FROM v_chinandega_metricas_espaciales
WHERE admin_level = 6
ORDER BY area_km2 DESC;

-- C. Validación Topológica de Validez Geométrica (ST_IsValid)
SELECT 
    osm_id,
    nombre,
    ST_IsValid(geom) AS es_valida,
    ST_GeometryType(geom) AS tipo_geometria,
    ST_SRID(geom) AS srid
FROM chinandega_municipios;
