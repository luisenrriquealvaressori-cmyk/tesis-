#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
================================================================================
PIPELINE GIS: EXTRACCIÓN OVERPASS OSM -> GEOJSON -> POSTGRESQL / POSTGIS
Departamento y Municipios de Chinandega, Nicaragua (ISO3166-2: NI-CI)
================================================================================
Ingeniero SIG & Especialista en Bases de Datos Espaciales
"""

import os
import sys
import json
import time
import urllib.request
import urllib.parse
from typing import Dict, List, Any, Tuple, Optional

if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:
        pass

# ------------------------------------------------------------------------------
# 1. CONFIGURACIÓN Y CONSTANTES
# ------------------------------------------------------------------------------

OVERPASS_ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://lz4.overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
]

OVERPASS_QUERY = """[out:json][timeout:90];
area["ISO3166-2"="NI-CI"]->.dept;
(
  relation["admin_level"="4"]["ISO3166-2"="NI-CI"];
  relation["admin_level"="6"](area.dept);
);
out body;
>;
out skel qt;
"""

OUTPUT_GEOJSON_PATH = os.path.join(os.path.dirname(__file__), "chinandega_admin.geojson")
OUTPUT_SQL_PATH = os.path.join(os.path.dirname(__file__), "chinandega_admin_insert.sql")


# ------------------------------------------------------------------------------
# 2. EXTRACCIÓN DE DATOS DESDE OVERPASS API
# ------------------------------------------------------------------------------

def fetch_overpass_data(query: str) -> Dict[str, Any]:
    """
    Ejecuta la consulta Overpass QL con reintentos y rotación de servidores espejo.
    """
    encoded_data = urllib.parse.urlencode({"data": query}).encode("utf-8")
    headers = {
        "User-Agent": "AgroStats-GIS-Pipeline/2.0 (Spatial Database Specialist; NI)",
        "Accept": "application/json",
    }

    last_error = None
    for endpoint in OVERPASS_ENDPOINTS:
        print(f"[*] Consultando Overpass API en: {endpoint}...")
        try:
            req = urllib.request.Request(endpoint, data=encoded_data, headers=headers)
            with urllib.request.urlopen(req, timeout=120) as response:
                if response.status == 200:
                    raw_json = response.read().decode("utf-8")
                    data = json.loads(raw_json)
                    elements_count = len(data.get("elements", []))
                    print(f"[OK] Respuesta exitosa recibida. Elementos descargados: {elements_count}")
                    return data
                else:
                    print(f"[-] Servidor respondió con estado HTTP {response.status}")
        except Exception as e:
            print(f"[!] Error conectando a {endpoint}: {e}")
            last_error = e
            time.sleep(2)

    raise RuntimeError(f"Error crítico: Todos los endpoints de Overpass fallaron. Último error: {last_error}")


# ------------------------------------------------------------------------------
# 3. CONVERSIÓN OSM JSON A GEOJSON MULTIPOLYGON ESTÁNDAR
# ------------------------------------------------------------------------------

def assemble_ways_into_rings(way_segments: List[List[Tuple[float, float]]]) -> List[List[Tuple[float, float]]]:
    """
    Une segmentos de vías desconectados en anillos cerrados continuos (polígonos).
    """
    if not way_segments:
        return []

    remaining = [list(w) for w in way_segments if len(w) >= 2]
    rings = []

    while remaining:
        current_ring = remaining.pop(0)
        changed = True

        while changed and remaining:
            changed = False
            head = current_ring[0]
            tail = current_ring[-1]

            # Si ya se cerró sobre sí mismo
            if len(current_ring) >= 4 and head == tail:
                break

            for i, seg in enumerate(remaining):
                seg_head = seg[0]
                seg_tail = seg[-1]

                if tail == seg_head:
                    current_ring.extend(seg[1:])
                    remaining.pop(i)
                    changed = True
                    break
                elif tail == seg_tail:
                    current_ring.extend(list(reversed(seg))[1:])
                    remaining.pop(i)
                    changed = True
                    break
                elif head == seg_tail:
                    current_ring = seg[:-1] + current_ring
                    remaining.pop(i)
                    changed = True
                    break
                elif head == seg_head:
                    current_ring = list(reversed(seg))[:-1] + current_ring
                    remaining.pop(i)
                    changed = True
                    break

        # Asegurar cierre geométrico
        if current_ring and current_ring[0] != current_ring[-1]:
            current_ring.append(current_ring[0])

        if len(current_ring) >= 4:
            rings.append(current_ring)

    return rings


def osm_to_geojson(osm_data: Dict[str, Any]) -> Dict[str, Any]:
    """
    Transforma nodos, vías y relaciones administrativas de OSM en un GeoJSON FeatureCollection estándar.
    """
    nodes: Dict[int, Tuple[float, float]] = {}
    ways: Dict[int, List[Tuple[float, float]]] = {}
    relations: List[Dict[str, Any]] = []

    for elem in osm_data.get("elements", []):
        elem_type = elem.get("type")
        elem_id = elem.get("id")

        if elem_type == "node":
            nodes[elem_id] = (elem.get("lon"), elem.get("lat"))
        elif elem_type == "way":
            way_nodes = [nodes[nid] for nid in elem.get("nodes", []) if nid in nodes]
            if way_nodes:
                ways[elem_id] = way_nodes
        elif elem_type == "relation":
            relations.append(elem)

    features = []

    for rel in relations:
        rel_id = rel.get("id")
        tags = rel.get("tags", {})
        name = tags.get("name", f"Entidad_{rel_id}")
        admin_level = int(tags.get("admin_level", 6))
        iso_code = tags.get("ISO3166-2", "")
        wikidata = tags.get("wikidata", "")

        outer_ways: List[List[Tuple[float, float]]] = []
        inner_ways: List[List[Tuple[float, float]]] = []

        for member in rel.get("members", []):
            if member.get("type") == "way":
                role = member.get("role", "outer")
                way_id = member.get("ref")
                if way_id in ways:
                    coords = ways[way_id]
                    if role == "inner":
                        inner_ways.append(coords)
                    else:
                        outer_ways.append(coords)

        outer_rings = assemble_ways_into_rings(outer_ways)
        inner_rings = assemble_ways_into_rings(inner_ways)

        if not outer_rings:
            continue

        # Formato GeoJSON MultiPolygon: [ [ [ [lon, lat], ... ] (outer), [ [lon, lat], ... ] (inner) ] ]
        polygons = []
        for o_ring in outer_rings:
            poly = [o_ring]
            if inner_rings:
                poly.extend(inner_rings)
            polygons.append(poly)

        geom_type = "MultiPolygon"
        geometry = {
            "type": geom_type,
            "coordinates": polygons
        }

        feature = {
            "type": "Feature",
            "properties": {
                "osm_id": rel_id,
                "name": name,
                "admin_level": admin_level,
                "iso3166_2": iso_code,
                "wikidata": wikidata,
                "tipo_entidad": "Departamento" if admin_level == 4 else "Municipio"
            },
            "geometry": geometry
        }
        features.append(feature)

    geojson = {
        "type": "FeatureCollection",
        "name": "chinandega_admin",
        "crs": {
            "type": "name",
            "properties": {"name": "urn:ogc:def:crs:OGC:1.3:CRS84"}
        },
        "features": features
    }

    return geojson


# ------------------------------------------------------------------------------
# 4. GENERACIÓN DE SENTENCIAS SQL POSTGIS
# ------------------------------------------------------------------------------

def generate_postgis_sql(geojson_data: Dict[str, Any]) -> str:
    """
    Crea el script SQL con esquema DDL, índices espaciales GIST, inserciones y vista calculada.
    """
    sql_lines = [
        "-- ============================================================================",
        "-- MIGRACIÓN E INGESTA POSTGIS: CHINANDEGA Y SUS 13 MUNICIPIOS",
        "-- Sistema de Información Geográfica & AgroStats",
        "-- SRID: EPSG:4326 (WGS84) | Geometría: MultiPolygon",
        "-- ============================================================================",
        "",
        "-- 1. Habilitar extensión espacial PostGIS",
        "CREATE EXTENSION IF NOT EXISTS postgis;",
        "",
        "-- 2. Creación de la tabla de entidades administrativas",
        "DROP TABLE IF EXISTS chinandega_municipios CASCADE;",
        "CREATE TABLE chinandega_municipios (",
        "    id SERIAL PRIMARY KEY,",
        "    osm_id BIGINT UNIQUE NOT NULL,",
        "    nombre VARCHAR(150) NOT NULL,",
        "    admin_level INT NOT NULL,",
        "    tipo_entidad VARCHAR(50) NOT NULL,",
        "    iso3166_2 VARCHAR(20),",
        "    wikidata VARCHAR(50),",
        "    geom GEOMETRY(MultiPolygon, 4326) NOT NULL,",
        "    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP",
        ");",
        "",
        "-- 3. Índice espacial GIST para alto rendimiento en consultas geoespaciales",
        "CREATE INDEX IF NOT EXISTS idx_chinandega_municipios_geom ",
        "    ON chinandega_municipios USING GIST (geom);",
        "",
        "-- 4. Inserción de capas vectoriales",
    ]

    for feat in geojson_data.get("features", []):
        props = feat["properties"]
        geom_json_str = json.dumps(feat["geometry"]).replace("'", "''")
        osm_id = props["osm_id"]
        name = props["name"].replace("'", "''")
        admin_level = props["admin_level"]
        tipo = props["tipo_entidad"]
        iso = f"'{props['iso3166_2']}'" if props["iso3166_2"] else "NULL"
        wdata = f"'{props['wikidata']}'" if props["wikidata"] else "NULL"

        insert_stmt = (
            f"INSERT INTO chinandega_municipios (osm_id, nombre, admin_level, tipo_entidad, iso3166_2, wikidata, geom) "
            f"VALUES ({osm_id}, '{name}', {admin_level}, '{tipo}', {iso}, {wdata}, "
            f"ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON('{geom_json_str}'), 4326))) "
            f"ON CONFLICT (osm_id) DO UPDATE SET "
            f"nombre = EXCLUDED.nombre, admin_level = EXCLUDED.admin_level, geom = EXCLUDED.geom;"
        )
        sql_lines.append(insert_stmt)

    sql_lines.extend([
        "",
        "-- ============================================================================",
        "-- 5. VISTA DE MÉTRICAS ESPACIALES CALCULADAS (ÁREAS, PERÍMETRO Y CENTROIDES)",
        "-- ============================================================================",
        "CREATE OR REPLACE VIEW v_chinandega_metricas_espaciales AS",
        "SELECT ",
        "    osm_id,",
        "    nombre,",
        "    admin_level,",
        "    tipo_entidad,",
        "    iso3166_2,",
        "    -- Área geodésica en Kilómetros Cuadrados",
        "    ROUND((ST_Area(geom::geography) / 1000000.0)::numeric, 2) AS area_km2,",
        "    -- Área geodésica en Hectáreas",
        "    ROUND(((ST_Area(geom::geography) / 1000000.0) * 100.0)::numeric, 2) AS area_ha,",
        "    -- Perímetro geodésico en Kilómetros",
        "    ROUND((ST_Perimeter(geom::geography) / 1000.0)::numeric, 2) AS perimetro_km,",
        "    -- Coordenadas precisas del centroide",
        "    ROUND(ST_X(ST_Centroid(geom))::numeric, 6) AS centroide_lon,",
        "    ROUND(ST_Y(ST_Centroid(geom))::numeric, 6) AS centroide_lat,",
        "    -- Geometría del centroide (Point EPSG:4326)",
        "    ST_Centroid(geom) AS geom_centroide,",
        "    -- Geometría original del polígono",
        "    geom",
        "FROM chinandega_municipios",
        "ORDER BY admin_level ASC, nombre ASC;",
        "",
        "-- 6. Consulta de Verificación Rápida",
        "SELECT osm_id, nombre, admin_level, tipo_entidad, area_km2, area_ha, centroide_lon, centroide_lat",
        "FROM v_chinandega_metricas_espaciales;"
    ])

    return "\n".join(sql_lines)


# ------------------------------------------------------------------------------
# 5. INGESTA DIRECTA A POSTGRESQL (SI PSYCOPG2 O DB_URL DISPONIBLES)
# ------------------------------------------------------------------------------

def ingest_to_postgres(sql_script: str):
    """
    Intenta ejecutar la ingesta en PostgreSQL si los paquetes de conexión están configurados.
    """
    db_host = os.getenv("DB_HOST", "localhost")
    db_port = os.getenv("DB_PORT", "5432")
    db_name = os.getenv("DB_NAME", "agrostats")
    db_user = os.getenv("DB_USER", "postgres")
    db_password = os.getenv("DB_PASSWORD", "postgres123")

    print("\n[*] Intentando conexión con PostgreSQL...")
    try:
        import psycopg2
        conn = psycopg2.connect(
            host=db_host,
            port=db_port,
            dbname=db_name,
            user=db_user,
            password=db_password
        )
        conn.autocommit = True
        with conn.cursor() as cur:
            print(f"[OK] Conectado a {db_name} en {db_host}:{db_port}. Ejecutando migración PostGIS...")
            cur.execute(sql_script)
            print("[OK] Ingesta y creación de vista espacial completadas con éxito en PostgreSQL.")
            
            cur.execute("SELECT COUNT(*) FROM chinandega_municipios;")
            count = cur.fetchone()[0]
            print(f"[OK] Total de entidades insertadas en chinandega_municipios: {count}")
        conn.close()
    except ImportError:
        print("[i] 'psycopg2' no está instalado en el entorno Python local.")
        print("[i] El script SQL generado ha sido guardado para ejecución directa con psql / pgAdmin / DBeaver.")
    except Exception as e:
        print(f"[!] No se pudo conectar a PostgreSQL local ({e}).")
        print("[i] El script SQL ha sido generado correctamente y listo para ser ejecutado.")


# ------------------------------------------------------------------------------
# 6. EJECUCIÓN PRINCIPAL
# ------------------------------------------------------------------------------

def main():
    print("=" * 80)
    print(" PIPELINE DE EXTRACCIÓN Y PROCESAMIENTO SIG: CHINANDEGA, NICARAGUA")
    print(" OpenStreetMap Overpass API -> GeoJSON WGS84 -> PostgreSQL/PostGIS")
    print("=" * 80)

    # 1. Descarga desde Overpass API
    osm_raw = fetch_overpass_data(OVERPASS_QUERY)

    # 2. Conversión a GeoJSON
    print("\n[*] Ensamblando polígonos y generando GeoJSON estándar (EPSG:4326)...")
    geojson_data = osm_to_geojson(osm_raw)
    features_count = len(geojson_data.get("features", []))
    print(f"[OK] Capas vectoriales generadas: {features_count} entidades.")

    # Listar entidades encontradas
    for feat in geojson_data["features"]:
        p = feat["properties"]
        print(f"    • [{p['admin_level']}] {p['tipo_entidad']}: {p['name']} (OSM ID: {p['osm_id']})")

    # Guardar archivo GeoJSON
    with open(OUTPUT_GEOJSON_PATH, "w", encoding="utf-8") as f:
        json.dump(geojson_data, f, ensure_ascii=False, indent=2)
    print(f"\n[OK] Archivo GeoJSON guardado exitosamente en:\n    -> {OUTPUT_GEOJSON_PATH}")

    # 3. Generación del Script SQL de Ingesta y Vistas
    print("\n[*] Generando script SQL DDL + DML con métricas geodésicas (ST_Area, ST_Centroid)...")
    sql_script = generate_postgis_sql(geojson_data)
    with open(OUTPUT_SQL_PATH, "w", encoding="utf-8") as f:
        f.write(sql_script)
    print(f"[OK] Script SQL generado exitosamente en:\n    -> {OUTPUT_SQL_PATH}")

    # 4. Ingesta a Base de Datos (si aplica)
    ingest_to_postgres(sql_script)

    print("\n" + "=" * 80)
    print(" [OK] PIPELINE SIG EJECUTADO SATISFACTORIAMENTE")
    print("=" * 80)


if __name__ == "__main__":
    main()
