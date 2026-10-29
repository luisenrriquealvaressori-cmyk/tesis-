import psycopg2
import os

NEON_URI = "postgresql://neondb_owner:npg_dM8UfQ0kTbWw@ep-fancy-unit-axb2z72v.c-4.us-east-2.aws.neon.tech/neondb?sslmode=require"

def inspect_neon():
    print("=" * 80)
    print(" CONECTANDO A BASE DE DATOS NEON POSTGRESQL / POSTGIS...")
    print("=" * 80)
    
    conn = psycopg2.connect(NEON_URI)
    conn.autocommit = True
    cur = conn.cursor()
    
    # 1. Habilitar extensión PostGIS
    print("[*] Habilitando extensión PostGIS en Neon...")
    cur.execute("CREATE EXTENSION IF NOT EXISTS postgis;")
    print("[OK] Extensión PostGIS habilitada.")
    
    # 2. Listar tablas existentes
    cur.execute("""
        SELECT table_name 
        FROM information_schema.tables 
        WHERE table_schema = 'public' 
        ORDER BY table_name;
    """)
    tables = [t[0] for t in cur.fetchall()]
    print(f"\n[i] Tablas encontradas en Neon ({len(tables)}):")
    for t in tables:
        print(f"   • {t}")
        
    # 3. Contar registros por tabla
    print("\n[i] Conteo de registros actuales en Neon:")
    for t in tables:
        try:
            cur.execute(f"SELECT COUNT(*) FROM {t};")
            count = cur.fetchone()[0]
            print(f"   • {t.ljust(30)}: {count} filas")
        except Exception as e:
            print(f"   • {t.ljust(30)}: Error ({e})")
            
    conn.close()

if __name__ == "__main__":
    inspect_neon()
