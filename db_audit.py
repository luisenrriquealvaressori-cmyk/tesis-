"""
db_audit.py — Consultar tablas, columnas y conteos de registros en NeonDB (PostgreSQL).
"""

import os, subprocess, sys
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

# Asegurar psycopg2
try:
    import psycopg2
except ImportError:
    print("Instalando psycopg2-binary...")
    subprocess.check_call([sys.executable, "-m", "pip", "install", "psycopg2-binary", "-q"])
    import psycopg2

# Cadena de conexión desde variable de entorno (nunca hardcodear credenciales)
DATABASE_URL = os.environ.get("DATABASE_URL")
if not DATABASE_URL:
    raise SystemExit("Error: define la variable de entorno DATABASE_URL (formato postgres://... o keyword=value).")

def bold(text): return f"\033[1m{text}\033[0m"
def green(text): return f"\033[92m{text}\033[0m"
def yellow(text): return f"\033[93m{text}\033[0m"
def red(text): return f"\033[91m{text}\033[0m"

try:
    print("\nConectando a PostgreSQL...")
    conn = psycopg2.connect(DATABASE_URL, connect_timeout=15)
    cur = conn.cursor()
    print(green("✔ Conectado exitosamente.\n"))

    # ──────────────────────────────────────────────
    # 1. Listar todas las tablas del schema public
    # ──────────────────────────────────────────────
    cur.execute("""
        SELECT tablename
        FROM pg_tables
        WHERE schemaname = 'public'
        ORDER BY tablename;
    """)
    tablas = [row[0] for row in cur.fetchall()]

    print(bold(f"{'='*55}"))
    print(bold("  BASE DE DATOS: PostgreSQL (DATABASE_URL)"))
    print(bold(f"  TOTAL DE TABLAS: {len(tablas)}"))
    print(bold(f"{'='*55}"))
    print()

    # ──────────────────────────────────────────────
    # 2. Para cada tabla: columnas y conteo de filas
    # ──────────────────────────────────────────────
    for tabla in tablas:
        # Contar filas
        cur.execute(f'SELECT COUNT(*) FROM "{tabla}";')
        count = cur.fetchone()[0]

        # Obtener columnas y sus tipos
        cur.execute("""
            SELECT column_name, data_type, is_nullable, column_default
            FROM information_schema.columns
            WHERE table_schema = 'public' AND table_name = %s
            ORDER BY ordinal_position;
        """, (tabla,))
        columnas = cur.fetchall()

        color = green if count > 0 else yellow
        print(color(f"  📋 {tabla}") + f"  ({count} registros)")
        for col_name, col_type, nullable, default in columnas:
            null_flag = "" if nullable == "YES" else bold(" NOT NULL")
            def_flag = f" [default: {default}]" if default else ""
            print(f"      ├─ {col_name:<30} {col_type}{null_flag}{def_flag}")
        print()

    # ──────────────────────────────────────────────
    # 3. Estado de migraciones EF Core
    # ──────────────────────────────────────────────
    cur.execute("""
        SELECT EXISTS (
            SELECT FROM pg_tables
            WHERE schemaname = 'public' AND tablename = '__EFMigrationsHistory'
        );
    """)
    tiene_historial = cur.fetchone()[0]

    if tiene_historial:
        cur.execute('SELECT migration_id, product_version FROM "__EFMigrationsHistory" ORDER BY migration_id;')
        migraciones = cur.fetchall()
        print(bold("  📜 MIGRACIONES APLICADAS:"))
        for m_id, m_ver in migraciones:
            print(green(f"      ✔ {m_id}") + f"  (EF {m_ver})")
        print()

    cur.close()
    conn.close()
    print(bold("Auditoría completada."))

except Exception as e:
    print(red(f"\n[ERROR] {e}"))
