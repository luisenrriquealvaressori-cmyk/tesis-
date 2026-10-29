import psycopg2
import os

NEON_URI = "postgresql://neondb_owner:npg_dM8UfQ0kTbWw@ep-fancy-unit-axb2z72v.c-4.us-east-2.aws.neon.tech/neondb?sslmode=require"
SQL_FILE = os.path.join(os.path.dirname(__file__), "chinandega_admin_insert.sql")

def ingest_to_neon():
    print("=" * 80)
    print(" INGESTANDO CAPAS POSTGIS DE CHINANDEGA EN BASE DE DATOS NEON...")
    print("=" * 80)
    
    conn = psycopg2.connect(NEON_URI)
    conn.autocommit = True
    cur = conn.cursor()
    
    print("[*] Leyendo script SQL de polígonos e índices...")
    with open(SQL_FILE, "r", encoding="utf-8") as f:
        sql_content = f.read()
        
    print("[*] Ejecutando migración DDL, inserciones geométricas e índices GIST en Neon...")
    cur.execute(sql_content)
    print("[OK] Migración ejecutada con éxito.")
    
    # Verificar inserción
    cur.execute("SELECT COUNT(*) FROM chinandega_municipios;")
    count = cur.fetchone()[0]
    print(f"[OK] Total de entidades insertadas en chinandega_municipios: {count}")
    
    # Consultar vista de métricas
    cur.execute("""
        SELECT osm_id, nombre, admin_level, tipo_entidad, area_km2, area_ha, centroide_lon, centroide_lat 
        FROM v_chinandega_metricas_espaciales 
        ORDER BY admin_level ASC, area_km2 DESC;
    """)
    rows = cur.fetchall()
    print(f"\n[i] Entidades calculadas con PostGIS ({len(rows)}):")
    for r in rows:
        print(f"   • [{r[2]}] {r[3]}: {r[1].ljust(25)} | Área: {r[4]} km² ({r[5]} ha) | Centroide: ({r[6]}, {r[7]})")
        
    # Verificar asociación espacial con la Finca Alvares
    cur.execute("""
        SELECT 
            f.nombre AS finca, 
            f.comarca,
            f.latitud,
            f.longitud,
            m.nombre AS municipio_postgis,
            m.osm_id
        FROM fincas f
        LEFT JOIN chinandega_municipios m 
          ON m.admin_level = 6
         AND ST_Contains(m.geom, ST_SetSRID(ST_MakePoint(f.longitud, f.latitud), 4326));
    """)
    finca_rel = cur.fetchall()
    print("\n[i] Asociación espacial Point-in-Polygon de la Finca en Neon:")
    for fr in finca_rel:
        print(f"   • Finca '{fr[0]}' en {fr[1]} (GPS: {fr[2]}, {fr[3]}) -> Municipio PostGIS: {fr[4]} (OSM: {fr[5]})")
        
    conn.close()

if __name__ == "__main__":
    ingest_to_neon()
