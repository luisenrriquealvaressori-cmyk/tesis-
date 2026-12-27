import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import '../utils/zootecnia_helper.dart';

/// Base de datos SQLite local para uso offline-first.
/// Espejo del esquema PostgreSQL del servidor (Bloque B operativo).
/// Las tablas de catálogos (razas, enfermedades, etc.) se cachean
/// en tablas separadas de solo lectura para poblar los formularios.
class LocalDatabase {
  static final LocalDatabase instance = LocalDatabase._init();
  static Database? _database;

  LocalDatabase._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('agro_local.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getApplicationDocumentsDirectory();
    final path = join(dbPath.path, filePath);

    return await openDatabase(
      path,
      version: 9,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      // CRÍTICO: Habilitar integridad referencial en SQLite
      onOpen: (db) async {
        await db.execute('PRAGMA foreign_keys = ON;');
      },
    );
  }

  final StreamController<void> _changesController = StreamController<void>.broadcast();

  /// Stream reactivo emitido cada vez que cambian datos locales o estado de sync.
  Stream<void> get onDataChanged => _changesController.stream;

  void notifyDataChanged() {
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  Future<void> _addColumnIfMissing(
    DatabaseExecutor db,
    String table,
    String column,
    String definition,
  ) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    final exists = cols.any((c) => c['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition;');
    }
  }

  // =========================================================================
  // CREACIÓN DEL ESQUEMA v3
  // =========================================================================
  Future<void> _createDB(Database db, int version) async {
    // Activar FK en la sesión actual también
    await db.execute('PRAGMA foreign_keys = ON;');

    // -----------------------------------------------------------------
    // BLOQUE A: CATÁLOGOS (solo lectura, descargados del servidor)
    // -----------------------------------------------------------------

    /// Razas bovinas (Proposito: 1=Leche, 2=Carne, 3=Doble)
    await db.execute('''
CREATE TABLE IF NOT EXISTS razas (
  id          TEXT PRIMARY KEY,
  nombre      TEXT NOT NULL,
  proposito   INTEGER NOT NULL
)
''');

    /// Enfermedades clínicas
    await db.execute('''
CREATE TABLE IF NOT EXISTS enfermedades (
  id                       TEXT PRIMARY KEY,
  nombre                   TEXT NOT NULL,
  descripcion              TEXT NOT NULL,
  notificacion_obligatoria INTEGER NOT NULL DEFAULT 0
)
''');

    /// Síntomas vinculados a una enfermedad (enfermedad_id puede ser NULL si aplica a múltiples o en catálogos generales)
    await db.execute('''
CREATE TABLE IF NOT EXISTS sintomas (
  id             TEXT PRIMARY KEY,
  enfermedad_id  TEXT,
  nombre         TEXT NOT NULL,
  FOREIGN KEY (enfermedad_id) REFERENCES enfermedades(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');

    /// Medicamentos veterinarios
    await db.execute('''
CREATE TABLE IF NOT EXISTS medicamentos (
  id                   TEXT PRIMARY KEY,
  nombre_comercial     TEXT NOT NULL,
  principio_activo     TEXT NOT NULL,
  via_administracion   TEXT NOT NULL,
  dias_retiro_leche    INTEGER NOT NULL DEFAULT 0
)
''');

    /// Departamentos geográficos
    await db.execute('''
CREATE TABLE IF NOT EXISTS departamentos (
  id      TEXT PRIMARY KEY,
  nombre  TEXT NOT NULL
)
''');

    /// Municipios (dependen de Departamentos)
    await db.execute('''
CREATE TABLE IF NOT EXISTS municipios (
  id               TEXT PRIMARY KEY,
  departamento_id  TEXT NOT NULL,
  nombre           TEXT NOT NULL,
  FOREIGN KEY (departamento_id) REFERENCES departamentos(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');

    /// Comarcas (dependen de Municipios)
    await db.execute('''
CREATE TABLE IF NOT EXISTS comarcas (
  id            TEXT PRIMARY KEY,
  municipio_id  TEXT NOT NULL,
  nombre        TEXT NOT NULL,
  FOREIGN KEY (municipio_id) REFERENCES municipios(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');

    // -----------------------------------------------------------------
    // BLOQUE B: DATOS OPERATIVOS (generados en el móvil, se sincronizan)
    // -----------------------------------------------------------------

    /// Finca del ganadero
    /// is_synced: 0=Pendiente, 1=Sincronizado
    await db.execute('''
CREATE TABLE IF NOT EXISTS fincas (
  id              TEXT PRIMARY KEY,
  nombre          TEXT NOT NULL,
  municipio_id    TEXT NOT NULL,
  comarca         TEXT NOT NULL,
  latitud         REAL NOT NULL DEFAULT 0.0,
  longitud        REAL NOT NULL DEFAULT 0.0,
  created_at      TEXT NOT NULL,
  is_deleted      INTEGER NOT NULL DEFAULT 0,
  is_synced       INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (municipio_id) REFERENCES municipios(id)
    ON DELETE RESTRICT ON UPDATE NO ACTION
)
''');

    /// Animales registrados en una finca
    /// sexo: 1=Hembra, 2=Macho
    /// estado: 1=Sana, 2=Enferma, 3=En Tratamiento
    await db.execute('''
CREATE TABLE IF NOT EXISTS animales (
  id               TEXT PRIMARY KEY,
  finca_id         TEXT NOT NULL,
  raza_id          TEXT NOT NULL,
  identificacion   TEXT NOT NULL,
  sexo             INTEGER NOT NULL,
  fecha_nacimiento TEXT NOT NULL,
  estado           INTEGER NOT NULL DEFAULT 1,
  madre_id         TEXT,
  padre_id         TEXT,
  motivo_baja      TEXT,
  fecha_baja       TEXT,
  created_at       TEXT NOT NULL,
  is_deleted       INTEGER NOT NULL DEFAULT 0,
  is_synced        INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (finca_id)  REFERENCES fincas(id)
    ON DELETE CASCADE ON UPDATE NO ACTION,
  FOREIGN KEY (raza_id)   REFERENCES razas(id)
    ON DELETE RESTRICT ON UPDATE NO ACTION
)
''');

    /// Producción de leche por animal
    /// jornada: 1=AM, 2=PM
    await db.execute('''
CREATE TABLE IF NOT EXISTS produccion_leche (
  id             TEXT PRIMARY KEY,
  animal_id      TEXT NOT NULL,
  fecha          TEXT NOT NULL,
  jornada        INTEGER NOT NULL,
  volumen_litros REAL NOT NULL DEFAULT 0.0,
  created_at     TEXT NOT NULL,
  is_deleted     INTEGER NOT NULL DEFAULT 0,
  is_synced      INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id) REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');

    /// Registros de salud / eventos médicos de un animal
    await db.execute('''
CREATE TABLE IF NOT EXISTS registros_salud (
  id               TEXT PRIMARY KEY,
  animal_id        TEXT NOT NULL,
  enfermedad_id    TEXT NOT NULL,
  fecha_deteccion  TEXT NOT NULL,
  observaciones    TEXT,
  created_at       TEXT NOT NULL,
  is_deleted       INTEGER NOT NULL DEFAULT 0,
  is_synced        INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id)     REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION,
  FOREIGN KEY (enfermedad_id) REFERENCES enfermedades(id)
    ON DELETE RESTRICT ON UPDATE NO ACTION
)
''');

    /// Síntomas observados en un registro de salud (tabla pivote M:N)
    await db.execute('''
CREATE TABLE IF NOT EXISTS registro_salud_sintomas (
  registro_salud_id  TEXT NOT NULL,
  sintoma_id         TEXT NOT NULL,
  PRIMARY KEY (registro_salud_id, sintoma_id),
  FOREIGN KEY (registro_salud_id) REFERENCES registros_salud(id)
    ON DELETE CASCADE ON UPDATE NO ACTION,
  FOREIGN KEY (sintoma_id)        REFERENCES sintomas(id)
    ON DELETE RESTRICT ON UPDATE NO ACTION
)
''');

    /// Tratamientos aplicados dentro de un registro de salud
    await db.execute('''
CREATE TABLE IF NOT EXISTS tratamientos (
  id                 TEXT PRIMARY KEY,
  registro_salud_id  TEXT NOT NULL,
  medicamento_id     TEXT NOT NULL,
  dosis_aplicada     REAL NOT NULL DEFAULT 0.0,
  created_at         TEXT NOT NULL,
  is_synced          INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (registro_salud_id) REFERENCES registros_salud(id)
    ON DELETE CASCADE ON UPDATE NO ACTION,
  FOREIGN KEY (medicamento_id)    REFERENCES medicamentos(id)
    ON DELETE RESTRICT ON UPDATE NO ACTION
)
''');

    /// Registros reproductivos de un animal
    await db.execute('''
CREATE TABLE IF NOT EXISTS registros_reproductivos (
  id             TEXT PRIMARY KEY,
  animal_id      TEXT NOT NULL,
  tipo_evento    TEXT NOT NULL,
  fecha_evento   TEXT NOT NULL,
  toro_id        TEXT,
  observaciones  TEXT,
  created_at     TEXT,
  is_deleted     INTEGER NOT NULL DEFAULT 0,
  is_synced      INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id) REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');

    /// Control de pesaje corporal (Ganancia Media Diaria GDP)
    await db.execute('''
CREATE TABLE IF NOT EXISTS pesajes (
  id             TEXT PRIMARY KEY,
  animal_id      TEXT NOT NULL,
  fecha_pesaje   TEXT NOT NULL,
  peso_kg        REAL NOT NULL,
  metodo_pesaje  TEXT NOT NULL DEFAULT 'Báscula Digital',
  observaciones  TEXT,
  created_at     TEXT NOT NULL,
  is_deleted     INTEGER NOT NULL DEFAULT 0,
  is_synced      INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id) REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');

    /// Control de potreros y división de pastoreo
    await db.execute('''
CREATE TABLE IF NOT EXISTS potreros (
  id              TEXT PRIMARY KEY,
  finca_id        TEXT NOT NULL,
  nombre          TEXT NOT NULL,
  area_manzanas   REAL NOT NULL DEFAULT 0.0,
  tipo_pasto      TEXT,
  estado          INTEGER NOT NULL DEFAULT 1,
  created_at      TEXT NOT NULL,
  is_deleted      INTEGER NOT NULL DEFAULT 0,
  is_synced       INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (finca_id) REFERENCES fincas(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');

    // Índices optimizados (sin redundancia de prefijo izquierdo + índices genealógicos y parciales)
    await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_finca_deleted ON animales(finca_id, is_deleted)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_finca_arete ON animales(finca_id, identificacion)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_madre_id ON animales(madre_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_padre_id ON animales(padre_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_unsynced ON animales(id) WHERE is_synced = 0');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_produccion_animal_fecha ON produccion_leche(animal_id, fecha DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_produccion_fecha_animal ON produccion_leche(fecha, animal_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_tratamientos_registro_id ON tratamientos(registro_salud_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_tratamientos_medicamento_id ON tratamientos(medicamento_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sintomas_enfermedad_id ON sintomas(enfermedad_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_municipios_depto_id ON municipios(departamento_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_comarcas_municipio_id ON comarcas(municipio_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_reproductivos_animal_evento ON registros_reproductivos(animal_id, tipo_evento, fecha_evento DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_reproductivos_toro_id ON registros_reproductivos(toro_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pesajes_animal_fecha ON pesajes(animal_id, fecha_pesaje DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_fincas_unsynced ON fincas(id) WHERE is_synced = 0');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_prod_unsynced ON produccion_leche(id) WHERE is_synced = 0');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_salud_unsynced ON registros_salud(id) WHERE is_synced = 0');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_repro_unsynced ON registros_reproductivos(id) WHERE is_synced = 0');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pesajes_unsynced ON pesajes(id) WHERE is_synced = 0');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_salud_animal_deleted_fecha ON registros_salud(animal_id, is_deleted, fecha_deteccion DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_potreros_finca_deleted ON potreros(finca_id, is_deleted)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_potreros_unsynced ON potreros(id) WHERE is_synced = 0');
  }

  // =========================================================================
  // MIGRACIÓN v1 → v3 (para instancias existentes)
  // =========================================================================
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Eliminar tablas antiguas con nombres distintos
      await db.execute('DROP TABLE IF EXISTS farms');
      await db.execute('DROP TABLE IF EXISTS animals');
      await db.execute('DROP TABLE IF EXISTS health_records');
      await db.execute('DROP TABLE IF EXISTS milking_records');
      // Crear el esquema nuevo
      await _createDB(db, newVersion);
    }
    
    if (oldVersion == 2) {
      // Modificar tabla existente de animales para añadir 'estado'
      await db.execute('ALTER TABLE animales ADD COLUMN estado INTEGER NOT NULL DEFAULT 1;');
    }

    if (oldVersion < 4) {
      // Recrear tabla sintomas sin restricción NOT NULL en enfermedad_id
      await db.execute('DROP TABLE IF EXISTS registro_salud_sintomas;');
      await db.execute('DROP TABLE IF EXISTS sintomas;');
      await db.execute('''
CREATE TABLE IF NOT EXISTS sintomas (
  id             TEXT PRIMARY KEY,
  enfermedad_id  TEXT,
  nombre         TEXT NOT NULL,
  FOREIGN KEY (enfermedad_id) REFERENCES enfermedades(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');
      await db.execute('''
CREATE TABLE IF NOT EXISTS registro_salud_sintomas (
  registro_salud_id  TEXT NOT NULL,
  sintoma_id         TEXT NOT NULL,
  PRIMARY KEY (registro_salud_id, sintoma_id),
  FOREIGN KEY (registro_salud_id) REFERENCES registros_salud(id)
    ON DELETE CASCADE ON UPDATE NO ACTION,
  FOREIGN KEY (sintoma_id)        REFERENCES sintomas(id)
    ON DELETE RESTRICT ON UPDATE NO ACTION
)
''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_sintomas_enfermedad_id ON sintomas(enfermedad_id);');
    }

    if (oldVersion < 5) {
      await db.execute('''
CREATE TABLE IF NOT EXISTS registros_reproductivos (
  id             TEXT PRIMARY KEY,
  animal_id      TEXT NOT NULL,
  tipo_evento    TEXT NOT NULL,
  fecha_evento   TEXT NOT NULL,
  toro_id        TEXT,
  observaciones  TEXT,
  created_at     TEXT,
  is_deleted     INTEGER NOT NULL DEFAULT 0,
  is_synced      INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id) REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_reproductivos_animal_id ON registros_reproductivos(animal_id)');
    }

    if (oldVersion < 6) {
      await db.execute('''
CREATE TABLE IF NOT EXISTS pesajes (
  id             TEXT PRIMARY KEY,
  animal_id      TEXT NOT NULL,
  fecha_pesaje   TEXT NOT NULL,
  peso_kg        REAL NOT NULL,
  metodo_pesaje  TEXT NOT NULL DEFAULT 'Báscula Digital',
  observaciones  TEXT,
  created_at     TEXT NOT NULL,
  is_deleted     INTEGER NOT NULL DEFAULT 0,
  is_synced      INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id) REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_pesajes_animal_id ON pesajes(animal_id)');
    }

    if (oldVersion < 7) {
      await _addColumnIfMissing(db, 'animales', 'madre_id', 'TEXT');
      await _addColumnIfMissing(db, 'animales', 'padre_id', 'TEXT');
      await _addColumnIfMissing(db, 'animales', 'motivo_baja', 'TEXT');
      await _addColumnIfMissing(db, 'animales', 'fecha_baja', 'TEXT');
      await _addColumnIfMissing(
          db, 'registros_reproductivos', 'is_deleted', 'INTEGER NOT NULL DEFAULT 0');
      await _addColumnIfMissing(db, 'registros_reproductivos', 'created_at', 'TEXT');

      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_fincas_unsynced ON fincas(id) WHERE is_synced = 0');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_prod_unsynced ON produccion_leche(id) WHERE is_synced = 0');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_salud_unsynced ON registros_salud(id) WHERE is_synced = 0');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_repro_unsynced ON registros_reproductivos(id) WHERE is_synced = 0');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_pesajes_unsynced ON pesajes(id) WHERE is_synced = 0');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_produccion_fecha_animal ON produccion_leche(fecha, animal_id)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_salud_animal_deleted_fecha ON registros_salud(animal_id, is_deleted, fecha_deteccion DESC)');
    }

    if (oldVersion < 8) {
      await db.execute('''
CREATE TABLE IF NOT EXISTS pesajes (
  id             TEXT PRIMARY KEY,
  animal_id      TEXT NOT NULL,
  fecha_pesaje   TEXT NOT NULL,
  peso_kg        REAL NOT NULL,
  metodo_pesaje  TEXT NOT NULL DEFAULT 'Báscula Digital',
  observaciones  TEXT,
  created_at     TEXT NOT NULL,
  is_deleted     INTEGER NOT NULL DEFAULT 0,
  is_synced      INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id) REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');
      await db.execute('''
CREATE TABLE IF NOT EXISTS registros_reproductivos (
  id             TEXT PRIMARY KEY,
  animal_id      TEXT NOT NULL,
  tipo_evento    TEXT NOT NULL,
  fecha_evento   TEXT NOT NULL,
  toro_id        TEXT,
  observaciones  TEXT,
  created_at     TEXT,
  is_deleted     INTEGER NOT NULL DEFAULT 0,
  is_synced      INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (animal_id) REFERENCES animales(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');
      await db.execute('''
CREATE TABLE IF NOT EXISTS potreros (
  id              TEXT PRIMARY KEY,
  finca_id        TEXT NOT NULL,
  nombre          TEXT NOT NULL,
  area_manzanas   REAL NOT NULL DEFAULT 0.0,
  tipo_pasto      TEXT,
  estado          INTEGER NOT NULL DEFAULT 1,
  created_at      TEXT NOT NULL,
  is_deleted      INTEGER NOT NULL DEFAULT 0,
  is_synced       INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (finca_id) REFERENCES fincas(id)
    ON DELETE CASCADE ON UPDATE NO ACTION
)
''');
      await _addColumnIfMissing(db, 'animales', 'madre_id', 'TEXT');
      await _addColumnIfMissing(db, 'animales', 'padre_id', 'TEXT');
      await _addColumnIfMissing(db, 'animales', 'motivo_baja', 'TEXT');
      await _addColumnIfMissing(db, 'animales', 'fecha_baja', 'TEXT');
      await _addColumnIfMissing(
          db, 'registros_reproductivos', 'is_deleted', 'INTEGER NOT NULL DEFAULT 0');
      await _addColumnIfMissing(db, 'registros_reproductivos', 'created_at', 'TEXT');

      await db.execute('CREATE INDEX IF NOT EXISTS idx_pesajes_animal_id ON pesajes(animal_id)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_reproductivos_animal_id ON registros_reproductivos(animal_id)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_reproductivos_animal_evento ON registros_reproductivos(animal_id, tipo_evento, fecha_evento DESC)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_pesajes_animal_fecha ON pesajes(animal_id, fecha_pesaje DESC)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_produccion_animal_fecha ON produccion_leche(animal_id, fecha DESC)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_finca_deleted ON animales(finca_id, is_deleted)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_finca_arete ON animales(finca_id, identificacion)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_fincas_unsynced ON fincas(id) WHERE is_synced = 0');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_prod_unsynced ON produccion_leche(id) WHERE is_synced = 0');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_salud_unsynced ON registros_salud(id) WHERE is_synced = 0');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_repro_unsynced ON registros_reproductivos(id) WHERE is_synced = 0');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_pesajes_unsynced ON pesajes(id) WHERE is_synced = 0');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_produccion_fecha_animal ON produccion_leche(fecha, animal_id)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_salud_animal_deleted_fecha ON registros_salud(animal_id, is_deleted, fecha_deteccion DESC)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_potreros_finca_deleted ON potreros(finca_id, is_deleted)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_potreros_unsynced ON potreros(id) WHERE is_synced = 0');
    }

    if (oldVersion < 9) {
      // Retirar 6 índices redundantes por prefijo izquierdo + índice completo de is_synced
      await db.execute('DROP INDEX IF EXISTS idx_animales_finca_id');
      await db.execute('DROP INDEX IF EXISTS idx_animales_is_synced');
      await db.execute('DROP INDEX IF EXISTS idx_produccion_animal_id');
      await db.execute('DROP INDEX IF EXISTS idx_produccion_fecha');
      await db.execute('DROP INDEX IF EXISTS idx_registros_salud_animal_id');
      await db.execute('DROP INDEX IF EXISTS idx_reproductivos_animal_id');
      await db.execute('DROP INDEX IF EXISTS idx_pesajes_animal_id');

      // Crear índices faltantes para genealogía, tratamientos y sync parcial
      await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_unsynced ON animales(id) WHERE is_synced = 0');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_madre_id ON animales(madre_id)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_animales_padre_id ON animales(padre_id)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_reproductivos_toro_id ON registros_reproductivos(toro_id)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_tratamientos_medicamento_id ON tratamientos(medicamento_id)');
    }
  }

  // =========================================================================
  // CRUD: CATÁLOGOS (escritura batch desde sync con el servidor)
  // =========================================================================

  /// Reemplaza todos los catálogos descargados del servidor.
  /// Si [clearFirst] es true, limpia las tablas locales antes de insertar
  /// para reflejar únicamente lo que existe en la base de datos remota.
  Future<void> upsertCatalogoBatch({
    List<Map<String, dynamic>> razas = const [],
    List<Map<String, dynamic>> enfermedades = const [],
    List<Map<String, dynamic>> sintomas = const [],
    List<Map<String, dynamic>> medicamentos = const [],
    List<Map<String, dynamic>> departamentos = const [],
    List<Map<String, dynamic>> municipios = const [],
    List<Map<String, dynamic>> comarcas = const [],
    bool clearFirst = false,
  }) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      if (clearFirst) {
        // Borrar en orden jerárquico inverso para evitar violaciones de clave foránea
        if (comarcas.isNotEmpty) await txn.delete('comarcas');
        if (municipios.isNotEmpty) await txn.delete('municipios');
        if (departamentos.isNotEmpty) await txn.delete('departamentos');
        if (medicamentos.isNotEmpty) await txn.delete('medicamentos');
        if (sintomas.isNotEmpty) await txn.delete('sintomas');
        if (enfermedades.isNotEmpty) await txn.delete('enfermedades');
        if (razas.isNotEmpty) await txn.delete('razas');
      }

      for (final d in departamentos) {
        await _upsert(txn, 'departamentos', d);
      }
      for (final m in municipios) {
        final item = Map<String, dynamic>.from(m);
        if (item['departamento_id'] is String && (item['departamento_id'] as String).trim().isEmpty) {
          item['departamento_id'] = null;
        }
        await _upsert(txn, 'municipios', item);
      }
      for (final c in comarcas) {
        final item = Map<String, dynamic>.from(c);
        if (item['municipio_id'] is String && (item['municipio_id'] as String).trim().isEmpty) {
          item['municipio_id'] = null;
        }
        await _upsert(txn, 'comarcas', item);
      }
      for (final r in razas) {
        await _upsert(txn, 'razas', r);
      }
      for (final e in enfermedades) {
        await _upsert(txn, 'enfermedades', e);
      }
      for (final s in sintomas) {
        final item = Map<String, dynamic>.from(s);
        if (item['enfermedad_id'] is String && (item['enfermedad_id'] as String).trim().isEmpty) {
          item['enfermedad_id'] = null;
        }
        await _upsert(txn, 'sintomas', item);
      }
      for (final m in medicamentos) {
        await _upsert(txn, 'medicamentos', m);
      }
    });
  }

  Future<List<Map<String, dynamic>>> getRazas() async {
    final db = await instance.database;
    return await db.query('razas', orderBy: 'nombre ASC');
  }

  Future<List<Map<String, dynamic>>> getEnfermedades() async {
    final db = await instance.database;
    return await db.query('enfermedades', orderBy: 'nombre ASC');
  }

  Future<List<Map<String, dynamic>>> getSintomasByEnfermedad(String enfermedadId) async {
    final db = await instance.database;
    return await db.query(
      'sintomas',
      where: 'enfermedad_id = ? OR enfermedad_id IS NULL OR enfermedad_id = ""',
      whereArgs: [enfermedadId],
      orderBy: 'nombre ASC',
    );
  }

  Future<List<Map<String, dynamic>>> getMedicamentos() async {
    final db = await instance.database;
    return await db.query('medicamentos', orderBy: 'nombre_comercial ASC');
  }

  Future<List<Map<String, dynamic>>> getMunicipios() async {
    final db = await instance.database;
    return await db.query('municipios', orderBy: 'nombre ASC');
  }

  Future<List<Map<String, dynamic>>> getComarcasByMunicipio(String municipioId) async {
    final db = await instance.database;
    return await db.query('comarcas', where: 'municipio_id = ?', whereArgs: [municipioId]);
  }

  // =========================================================================
  // CRUD: FINCAS
  // =========================================================================

  /// Upsert real (UPDATE y, si no existía, INSERT).
  /// IMPORTANTE: no usar `ConflictAlgorithm.replace` en tablas padre: con
  /// `PRAGMA foreign_keys = ON` el REPLACE elimina la fila y dispara
  /// `ON DELETE CASCADE`, borrando los registros hijos locales.
  Future<void> _upsert(DatabaseExecutor txn, String table, Map<String, dynamic> data) async {
    final updated = await txn.update(table, data, where: 'id = ?', whereArgs: [data['id']]);
    if (updated == 0) {
      await txn.insert(table, data);
    }
  }

  Future<void> insertFinca(Map<String, dynamic> data) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await _upsert(txn, 'fincas', data);
    });
    notifyDataChanged();
  }

  Future<Map<String, dynamic>?> getFinca() async {
    final db = await instance.database;
    final result = await db.query('fincas', where: 'is_deleted = ?', whereArgs: [0], limit: 1);
    return result.isNotEmpty ? result.first : null;
  }

  // =========================================================================
  // CRUD: ANIMALES
  // =========================================================================

  Future<void> insertAnimal(Map<String, dynamic> data) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await _upsert(txn, 'animales', data);
    });
    notifyDataChanged();
  }

  Future<List<Map<String, dynamic>>> getAnimalesByFinca(String fincaId) async {
    final db = await instance.database;
    return await db.query('animales',
        where: 'finca_id = ? AND is_deleted = ?', whereArgs: [fincaId, 0]);
  }

  /// Animales con nombre de raza incluido (JOIN) para la pantalla Mi Ganado.
  Future<List<Map<String, dynamic>>> getAnimalesConRaza(String fincaId) async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT
        a.id,
        a.finca_id,
        a.raza_id,
        a.identificacion,
        a.sexo,
        a.fecha_nacimiento,
        a.estado,
        a.madre_id,
        a.padre_id,
        a.is_synced,
        r.nombre      AS raza_nombre,
        r.proposito   AS raza_proposito
      FROM animales a
      LEFT JOIN razas r ON a.raza_id = r.id
      WHERE a.finca_id = ? AND a.is_deleted = 0
      ORDER BY a.identificacion ASC
    ''', [fincaId]);
  }

  /// Total de animales activos en una finca.
  Future<int> getTotalAnimales(String fincaId) async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) FROM animales WHERE finca_id = ? AND is_deleted = 0',
      [fincaId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Litros totales de leche del día de hoy (AM + PM).
  Future<double> getLitrosHoy(String fincaId) async {
    final db = await instance.database;
    final hoy = DateTime.now();
    final fechaStr = ZootecniaHelper.formatYmd(hoy);
    final nextStr = ZootecniaHelper.nextYmd(hoy);
    final result = await db.rawQuery('''
      SELECT COALESCE(SUM(pl.volumen_litros), 0.0) AS total
      FROM produccion_leche pl
      INNER JOIN animales a ON pl.animal_id = a.id
      WHERE a.finca_id = ?
        AND a.is_deleted = 0
        AND pl.is_deleted = 0
        AND pl.fecha >= ?
        AND pl.fecha < ?
    ''', [fincaId, fechaStr, nextStr]);
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  /// Registros de salud de la finca (para dashboard y consulta).
  Future<List<Map<String, dynamic>>> getUltimosRegistrosSalud(
      String fincaId, {int? limite}) async {
    final db = await instance.database;
    final limitClause = (limite != null && limite > 0) ? 'LIMIT $limite' : '';
    return await db.rawQuery('''
      SELECT
        rs.id,
        rs.fecha_deteccion,
        rs.observaciones,
        a.identificacion  AS animal_id,
        e.nombre          AS enfermedad_nombre,
        e.notificacion_obligatoria
      FROM registros_salud rs
      INNER JOIN animales   a ON rs.animal_id     = a.id
      INNER JOIN enfermedades e ON rs.enfermedad_id = e.id
      WHERE a.finca_id = ? AND rs.is_deleted = 0
      ORDER BY rs.fecha_deteccion DESC
      $limitClause
    ''', [fincaId]);
  }

  /// Historial médico de un animal específico con enfermedad y medicamentos.
  Future<List<Map<String, dynamic>>> getHistorialSaludAnimal(
      String animalId) async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT
        rs.id,
        rs.fecha_deteccion,
        rs.observaciones,
        e.nombre     AS enfermedad_nombre,
        e.notificacion_obligatoria,
        m.nombre_comercial,
        m.dias_retiro_leche,
        t.dosis_aplicada
      FROM registros_salud rs
      INNER JOIN enfermedades e ON rs.enfermedad_id = e.id
      LEFT  JOIN tratamientos t ON t.registro_salud_id = rs.id
      LEFT  JOIN medicamentos  m ON t.medicamento_id   = m.id
      WHERE rs.animal_id = ? AND rs.is_deleted = 0
      ORDER BY rs.fecha_deteccion DESC
    ''', [animalId]);
  }

  // =========================================================================
  // FÓRMULAS GANADERAS E INDICADORES KPI
  // =========================================================================

  /// 1. Cálculo de Unidades de Ganado Mayor (UGM) de la finca.
  /// Si el animal tiene pesaje registrado, usa PesoKg / 450.0 (estándar FAO/IICA 1 UGM = 450 kg PV).
  /// Si no tiene pesaje, usa factores de conversión por edad y sexo:
  /// - Toro reproductor (Macho >= 24 meses): 1.2 UGM
  /// - Vaca adulta (Hembra >= 24 meses): 1.0 UGM
  /// - Novillo / Vaquilla (12 - 24 meses): 0.7 UGM
  /// - Ternero / Ternera (< 12 meses): 0.4 UGM
  Future<double> getUnidadesGanadoMayor(String fincaId) async {
    final animales = await getAnimalesByFinca(fincaId);
    if (animales.isEmpty) return 0.0;

    final ultimoPesoMap = await getUltimosPesajesFinca(fincaId);
    final ahora = DateTime.now();
    double totalUGM = 0.0;

    for (final animal in animales) {
      final id = animal['id'] as String? ?? '';
      totalUGM += ZootecniaHelper.calcularUgm(
        fechaNacimiento: animal['fecha_nacimiento'],
        sexo: animal['sexo'],
        ultimoPesoKg: ultimoPesoMap[id],
        referencia: ahora,
      );
    }
    return double.parse(totalUGM.toStringAsFixed(1));
  }

  /// 2. Animales actualmente en período de retiro sanitario de leche (Tiempo de Carencia).
  /// Si un animal tiene múltiples tratamientos activos, conserva siempre el que vence MÁS TARDE
  /// (mayor días restantes) para evitar liberar leche contaminada antes de tiempo.
  Future<List<Map<String, dynamic>>> getAnimalesEnRetiroLeche(String fincaId) async {
    final db = await instance.database;
    final hoy = DateTime.now();
    final hoySoloFecha = DateTime(hoy.year, hoy.month, hoy.day);
    final ahoraStr = ZootecniaHelper.formatYmd(hoy);

    final rows = await db.rawQuery('''
      SELECT
        a.id AS animal_id,
        a.identificacion,
        e.nombre AS enfermedad_nombre,
        m.nombre_comercial AS medicamento_nombre,
        m.dias_retiro_leche,
        rs.fecha_deteccion
      FROM registros_salud rs
      INNER JOIN animales a ON rs.animal_id = a.id
      INNER JOIN enfermedades e ON rs.enfermedad_id = e.id
      INNER JOIN tratamientos t ON t.registro_salud_id = rs.id
      INNER JOIN medicamentos m ON t.medicamento_id = m.id
      WHERE a.finca_id = ?
        AND a.is_deleted = 0
        AND rs.is_deleted = 0
        AND m.dias_retiro_leche > 0
        AND date(substr(rs.fecha_deteccion, 1, 10), '+' || m.dias_retiro_leche || ' days') >= date(?)
      ORDER BY rs.fecha_deteccion DESC
    ''', [fincaId, ahoraStr]);

    // Deduplicar por animal_id conservando el tratamiento con mayor fecha de fin de retiro
    final Map<String, Map<String, dynamic>> porAnimal = {};
    for (final r in rows) {
      final animalId = r['animal_id'] as String?;
      if (animalId == null) continue;
      final fechaDetParsed = DateTime.tryParse(r['fecha_deteccion'] as String? ?? '');
      if (fechaDetParsed == null) continue;
      final diasRetiro = (r['dias_retiro_leche'] as num?)?.toInt() ?? 0;
      final retiro = ZootecniaHelper.calcularRetiroActivo(
        fechaDetParsed,
        diasRetiro,
        hoy: hoySoloFecha,
      );
      if (retiro == null) continue;

      final existente = porAnimal[animalId];
      final diasExistentes = existente != null ? (existente['dias_restantes'] as int? ?? -1) : -1;
      if (existente == null || retiro.diasRestantes > diasExistentes) {
        porAnimal[animalId] = {
          ...r,
          'dias_restantes': retiro.diasRestantes,
          'fecha_fin_retiro': ZootecniaHelper.formatYmd(retiro.fechaFinRetiro),
        };
      }
    }

    return porAnimal.values.toList();
  }

  /// 3. Resumen completo de KPIs Ganaderos y Producción (Leche, UGM, Retiro, Promedios).
  Future<Map<String, dynamic>> getKPIsProduccion(String fincaId) async {
    final db = await instance.database;
    final hoy = DateTime.now();
    final fechaStr = ZootecniaHelper.formatYmd(hoy);
    final nextStr = ZootecniaHelper.nextYmd(hoy);

    // Consulta única indexada por rango [hoy, mañana) agrupada por animal
    final prodHoyRows = await db.rawQuery('''
      SELECT pl.animal_id, SUM(pl.volumen_litros) AS litros
      FROM produccion_leche pl
      INNER JOIN animales a ON pl.animal_id = a.id
      WHERE a.finca_id = ?
        AND a.is_deleted = 0
        AND pl.is_deleted = 0
        AND pl.fecha >= ?
        AND pl.fecha < ?
      GROUP BY pl.animal_id
    ''', [fincaId, fechaStr, nextStr]);

    // Total UGM y vacas en retiro por tratamiento médico
    final totalUGM = await getUnidadesGanadoMayor(fincaId);
    final vacasEnRetiro = await getAnimalesEnRetiroLeche(fincaId);
    final idsRetiro = vacasEnRetiro.map((r) => r['animal_id'] as String).toSet();

    double litrosHoy = 0.0;
    double litrosRetiroHoy = 0.0;
    for (final row in prodHoyRows) {
      final aId = row['animal_id'] as String?;
      final litros = (row['litros'] as num?)?.toDouble() ?? 0.0;
      litrosHoy += litros;
      if (aId != null && idsRetiro.contains(aId)) {
        litrosRetiroHoy += litros;
      }
    }

    final vacasOrdenadasHoy = prodHoyRows.length;
    final kgLecheHoy = double.parse(
      (litrosHoy * ZootecniaHelper.factorDensidadLecheKgPorL).toStringAsFixed(1),
    );
    final promedioVaca = vacasOrdenadasHoy > 0
        ? double.parse((litrosHoy / vacasOrdenadasHoy).toStringAsFixed(1))
        : 0.0;
    final litrosComercializablesHoy = double.parse(
      (litrosHoy - litrosRetiroHoy).clamp(0.0, double.infinity).toStringAsFixed(1),
    );

    return {
      'litrosHoy': double.parse(litrosHoy.toStringAsFixed(1)),
      'litrosComercializablesHoy': litrosComercializablesHoy,
      'litrosRetiroHoy': double.parse(litrosRetiroHoy.toStringAsFixed(1)),
      'kgLecheHoy': kgLecheHoy,
      'vacasOrdenadasHoy': vacasOrdenadasHoy,
      'promedioVacaDia': promedioVaca,
      'totalUGM': totalUGM,
      'vacasEnRetiroCount': vacasEnRetiro.length,
      'vacasEnRetiro': vacasEnRetiro,
    };
  }

  /// Evalúa el estado reproductivo real por vaca (máquina de estados unificada):
  /// Una vaca está en gestación/servicio activo SOLO si su último evento reproductivo
  /// es 'Preñez', 'Inseminación' o 'Monta' (no 'Parto', 'Aborto' ni 'Celo').
  /// Si el último evento es 'Preñez', busca el último servicio ('Inseminación' o 'Monta')
  /// posterior a cualquier 'Parto'/'Aborto' previo para calcular los 283 días desde el servicio.
  Future<Map<String, Map<String, dynamic>>> getEstadoReproductivoFinca(String fincaId) async {
    final db = await instance.database;
    final rows = await db.rawQuery('''
      SELECT rr.*
      FROM registros_reproductivos rr
      INNER JOIN animales a ON rr.animal_id = a.id
      WHERE a.finca_id = ? AND a.is_deleted = 0 AND a.sexo = 1 AND rr.is_deleted = 0
      ORDER BY rr.fecha_evento DESC, rr.rowid DESC
    ''', [fincaId]);

    final Map<String, List<Map<String, dynamic>>> porAnimal = {};
    for (final r in rows) {
      final id = r['animal_id'] as String?;
      if (id == null) continue;
      porAnimal.putIfAbsent(id, () => []).add(r);
    }

    final hoy = DateTime.now();
    final hoySoloFecha = DateTime(hoy.year, hoy.month, hoy.day);
    final Map<String, Map<String, dynamic>> resultado = {};

    for (final entry in porAnimal.entries) {
      final animalId = entry.key;
      final historial = entry.value;
      final ultimo = historial.first;
      final tipo = (ultimo['tipo_evento'] as String? ?? '').trim();
      final tipoLower = tipo.toLowerCase();

      if (!ZootecniaHelper.esServicioOGestacion(tipo)) {
        resultado[animalId] = {
          'en_gestacion': false,
          'ultimo_evento': tipo,
          'fecha_ultimo_evento': ultimo['fecha_evento'],
        };
        continue;
      }

      DateTime fechaBase = DateTime.tryParse(ultimo['fecha_evento'] as String? ?? '') ?? hoy;
      if (tipoLower.contains('preñ') || tipoLower.contains('pren')) {
        for (final prev in historial.skip(1)) {
          final prevTipo = (prev['tipo_evento'] as String? ?? '').toLowerCase().trim();
          if (prevTipo.contains('parto') || prevTipo.contains('aborto')) {
            break;
          }
          if (prevTipo.contains('insemin') || prevTipo.contains('monta')) {
            final prevFecha = DateTime.tryParse(prev['fecha_evento'] as String? ?? '');
            if (prevFecha != null) {
              final diff = fechaBase.difference(prevFecha).inDays;
              if (diff >= 0 && diff <= 280) {
                fechaBase = prevFecha;
                break;
              }
            }
          }
        }
      }

      final fechaBaseDia = DateTime(fechaBase.year, fechaBase.month, fechaBase.day);
      final diasGestacion = hoySoloFecha.difference(fechaBaseDia).inDays;
      final fechaParto = fechaBaseDia.add(const Duration(days: 283));
      final diasRestantesParto = fechaParto.difference(hoySoloFecha).inDays;

      resultado[animalId] = {
        'en_gestacion': diasGestacion >= 0 && diasGestacion <= 330,
        'confirmada_prenez': tipoLower.contains('preñ') || tipoLower.contains('pren'),
        'ultimo_evento': tipo,
        'fecha_servicio_base': fechaBaseDia.toIso8601String(),
        'dias_gestacion': diasGestacion,
        'dias_restantes_parto': diasRestantesParto,
        'fecha_estimada_parto': fechaParto.toIso8601String(),
      };
    }

    return resultado;
  }

  /// Obtiene el desglose informativo completo del hato por estados (Producción, Gestación, Enfermas, Terneros)
  Future<Map<String, dynamic>> getResumenDesgloseInformativo(
    String fincaId, {
    int? vacasOrdenadasHoyPrecalculadas,
  }) async {
    final animales = await getAnimalesByFinca(fincaId);
    
    int vacasProduccion = 0;
    int vacasGestantes = 0;
    int animalesEnfermos = 0;
    int ternerosCrias = 0;
    int hembrasTotales = 0;
    int machosTotales = 0;

    final ahora = DateTime.now();

    for (final a in animales) {
      final sexo = a['sexo'] as int? ?? 1;
      if (sexo == 1) {
        hembrasTotales++;
      } else {
        machosTotales++;
      }

      final estadoSalud = a['estado'] as int? ?? 1;
      if (estadoSalud == 2 || estadoSalud == 3) {
        animalesEnfermos++;
      }

      final fechaNac = DateTime.tryParse(a['fecha_nacimiento'] as String? ?? '') ?? ahora;
      final edadMeses = (ahora.difference(fechaNac).inDays / 30.4375).floor();
      if (edadMeses < 12) {
        ternerosCrias++;
      }
    }

    // Gestantes activas de esta finca (excluye vacas que ya parieron o abortaron)
    final estadoRepro = await getEstadoReproductivoFinca(fincaId);
    vacasGestantes = estadoRepro.values.where((e) => e['en_gestacion'] == true).length;

    // Producción activa hoy (reutiliza el cálculo del KPI si ya está disponible)
    if (vacasOrdenadasHoyPrecalculadas != null) {
      vacasProduccion = vacasOrdenadasHoyPrecalculadas;
    } else {
      final kpis = await getKPIsProduccion(fincaId);
      vacasProduccion = kpis['vacasOrdenadasHoy'] as int? ?? 0;
    }

    return {
      'vacasProduccion': vacasProduccion,
      'vacasGestantes': vacasGestantes,
      'animalesEnfermos': animalesEnfermos,
      'ternerosCrias': ternerosCrias,
      'hembrasTotales': hembrasTotales,
      'machosTotales': machosTotales,
    };
  }

  /// Producción de los últimos 7 días agrupada por fecha para la gráfica
  Future<List<Map<String, dynamic>>> getProduccionUltimos7Dias(String fincaId) async {
    final db = await instance.database;
    final hoy = DateTime.now();
    final hace7Dias = hoy.subtract(const Duration(days: 6));
    final fechaInicioStr = ZootecniaHelper.formatYmd(hace7Dias);
    final nextStr = ZootecniaHelper.nextYmd(hoy);

    return await db.rawQuery('''
      SELECT 
        substr(pl.fecha, 1, 10) AS fecha_corta,
        SUM(pl.volumen_litros) AS total_litros
      FROM produccion_leche pl
      INNER JOIN animales a ON pl.animal_id = a.id
      WHERE a.finca_id = ?
        AND a.is_deleted = 0
        AND pl.is_deleted = 0
        AND pl.fecha >= ?
        AND pl.fecha < ?
      GROUP BY substr(pl.fecha, 1, 10)
      ORDER BY substr(pl.fecha, 1, 10) ASC
    ''', [fincaId, fechaInicioStr, nextStr]);
  }

  /// Promedio diario real (sumando AM + PM por día) de leche en los últimos [dias] días por animal.
  Future<Map<String, double>> getPromedioLecheDiarioPorFinca(
    String fincaId, {
    int dias = 14,
  }) async {
    final db = await instance.database;
    final hoy = DateTime.now();
    final inicio = hoy.subtract(Duration(days: dias));
    final inicioStr = ZootecniaHelper.formatYmd(inicio);
    final nextStr = ZootecniaHelper.nextYmd(hoy);

    final rows = await db.rawQuery('''
      SELECT animal_id, AVG(litros_dia) AS prom_litros_dia
      FROM (
        SELECT
          pl.animal_id AS animal_id,
          substr(pl.fecha, 1, 10) AS fecha_dia,
          SUM(pl.volumen_litros) AS litros_dia
        FROM produccion_leche pl
        INNER JOIN animales a ON pl.animal_id = a.id
        WHERE a.finca_id = ?
          AND a.is_deleted = 0
          AND pl.is_deleted = 0
          AND pl.fecha >= ?
          AND pl.fecha < ?
        GROUP BY pl.animal_id, substr(pl.fecha, 1, 10)
      )
      GROUP BY animal_id
    ''', [fincaId, inicioStr, nextStr]);

    final Map<String, double> mapa = {};
    for (final r in rows) {
      final aId = r['animal_id'] as String?;
      final prom = (r['prom_litros_dia'] as num?)?.toDouble() ?? 0.0;
      if (aId != null && prom > 0) {
        mapa[aId] = prom;
      }
    }
    return mapa;
  }

  /// Medicamentos sugeridos para una enfermedad (basado en historial de la finca).
  /// Devuelve los medicamentos más usados para esa enfermedad en orden de frecuencia.
  Future<List<Map<String, dynamic>>> getMedicamentosSugeridos(
      String enfermedadId) async {
    final db = await instance.database;
    // Primero intentar con historial real de la finca
    final historial = await db.rawQuery('''
      SELECT
        m.id,
        m.nombre_comercial,
        m.principio_activo,
        m.via_administracion,
        m.dias_retiro_leche,
        COUNT(*) AS frecuencia
      FROM tratamientos t
      INNER JOIN medicamentos  m  ON t.medicamento_id   = m.id
      INNER JOIN registros_salud rs ON t.registro_salud_id = rs.id
      WHERE rs.enfermedad_id = ?
      GROUP BY m.id
      ORDER BY frecuencia DESC
      LIMIT 3
    ''', [enfermedadId]);
    // Si no hay historial, devolver lista vacía (se usará el dropdown normal)
    return historial;
  }

  Future<List<Map<String, dynamic>>> getUnsyncedAnimales() async {
    final db = await instance.database;
    return await db.query('animales', where: 'is_synced = ?', whereArgs: [0]);
  }

  // =========================================================================
  // CRUD: PRODUCCIÓN DE LECHE
  // =========================================================================

  Future<void> insertProduccionLeche(Map<String, dynamic> data) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.insert('produccion_leche', data, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    notifyDataChanged();
  }

  /// Inserta varios registros de producción en una sola transacción (todo o nada).
  Future<void> insertProduccionesLeche(List<Map<String, dynamic>> registros) async {
    if (registros.isEmpty) return;
    final db = await instance.database;
    await db.transaction((txn) async {
      for (final data in registros) {
        await txn.insert('produccion_leche', data, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    notifyDataChanged();
  }

  Future<List<Map<String, dynamic>>> getProduccionByAnimal(String animalId) async {
    final db = await instance.database;
    return await db.query('produccion_leche',
        where: 'animal_id = ? AND is_deleted = ?',
        whereArgs: [animalId, 0],
        orderBy: 'fecha DESC');
  }

  Future<List<Map<String, dynamic>>> getUnsyncedProduccion() async {
    final db = await instance.database;
    return await db.query('produccion_leche', where: 'is_synced = ?', whereArgs: [0]);
  }

  // =========================================================================
  // CRUD: REGISTROS DE SALUD
  // =========================================================================

  Future<void> insertRegistroSalud(
    Map<String, dynamic> registro,
    List<String> sintomaIds,
    List<Map<String, dynamic>> tratamientos,
  ) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await _upsert(txn, 'registros_salud', registro);

      final regId = registro['id'] as String;
      await txn.delete('registro_salud_sintomas',
          where: 'registro_salud_id = ?', whereArgs: [regId]);
      await txn.delete('tratamientos',
          where: 'registro_salud_id = ?', whereArgs: [regId]);

      for (final sintomaId in sintomaIds) {
        await txn.insert('registro_salud_sintomas', {
          'registro_salud_id': regId,
          'sintoma_id': sintomaId,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      for (final tratamiento in tratamientos) {
        await txn.insert('tratamientos', tratamiento,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    notifyDataChanged();
  }

  Future<List<Map<String, dynamic>>> getRegistrosSaludByAnimal(String animalId) async {
    final db = await instance.database;
    return await db.query('registros_salud',
        where: 'animal_id = ? AND is_deleted = ?',
        whereArgs: [animalId, 0],
        orderBy: 'fecha_deteccion DESC');
  }

  Future<List<Map<String, dynamic>>> getUnsyncedRegistrosSalud() async {
    final db = await instance.database;
    final registros = await db.query('registros_salud', where: 'is_synced = ?', whereArgs: [0]);
    if (registros.isEmpty) return [];

    final ids = registros.map((r) => r['id'] as String).toList();
    final Map<String, List<dynamic>> sintomasByReg = {};
    final Map<String, List<Map<String, dynamic>>> tratByReg = {};

    const chunkSize = 400;
    for (int i = 0; i < ids.length; i += chunkSize) {
      final end = (i + chunkSize) > ids.length ? ids.length : i + chunkSize;
      final chunk = ids.sublist(i, end);
      final placeholders = List.filled(chunk.length, '?').join(',');

      final sintomasRows = await db.rawQuery(
        'SELECT registro_salud_id, sintoma_id FROM registro_salud_sintomas WHERE registro_salud_id IN ($placeholders)',
        chunk,
      );
      for (final s in sintomasRows) {
        final rId = s['registro_salud_id'] as String?;
        if (rId != null) {
          sintomasByReg.putIfAbsent(rId, () => []).add(s['sintoma_id']);
        }
      }

      final tratRows = await db.rawQuery(
        'SELECT * FROM tratamientos WHERE registro_salud_id IN ($placeholders)',
        chunk,
      );
      for (final t in tratRows) {
        final rId = t['registro_salud_id'] as String?;
        if (rId != null) {
          tratByReg.putIfAbsent(rId, () => []).add(t);
        }
      }
    }

    return registros.map((rs) {
      final rId = rs['id'] as String;
      final registroModificable = Map<String, dynamic>.from(rs);
      registroModificable['sintomasIdsMarcados'] = sintomasByReg[rId] ?? <dynamic>[];
      registroModificable['tratamientosNuevos'] = tratByReg[rId] ?? <Map<String, dynamic>>[];
      return registroModificable;
    }).toList();
  }

  // =========================================================================
  // REGISTROS REPRODUCTIVOS
  // =========================================================================
  Future<void> insertRegistroReproductivo(Map<String, dynamic> registro) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await _upsert(txn, 'registros_reproductivos', registro);
    });
    notifyDataChanged();
  }

  Future<List<Map<String, dynamic>>> getRegistrosReproductivosByAnimal(String animalId) async {
    final db = await instance.database;
    return await db.query('registros_reproductivos',
        where: 'animal_id = ? AND is_deleted = 0',
        whereArgs: [animalId],
        orderBy: 'fecha_evento DESC');
  }

  Future<List<Map<String, dynamic>>> getTodosRegistrosReproductivos(String fincaId) async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT
        rr.id,
        rr.animal_id,
        rr.tipo_evento,
        rr.fecha_evento,
        rr.toro_id,
        rr.observaciones,
        rr.is_synced,
        a.identificacion AS animal_identificacion,
        t.identificacion AS toro_identificacion
      FROM registros_reproductivos rr
      INNER JOIN animales a ON rr.animal_id = a.id
      LEFT JOIN animales t ON rr.toro_id = t.id
      WHERE a.finca_id = ? AND rr.is_deleted = 0
      ORDER BY rr.fecha_evento DESC
    ''', [fincaId]);
  }

  Future<List<Map<String, dynamic>>> getUnsyncedRegistrosReproductivos() async {
    final db = await instance.database;
    return await db.query('registros_reproductivos', where: 'is_synced = ?', whereArgs: [0]);
  }

  // =========================================================================
  // CONTROL DE PESAJE Y GANANCIA MEDIA DIARIA (GDP)
  // =========================================================================
  Future<void> insertPesaje(Map<String, dynamic> pesaje) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.insert('pesajes', pesaje, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    notifyDataChanged();
  }

  Future<List<Map<String, dynamic>>> getPesajesByAnimal(String animalId) async {
    final db = await instance.database;
    return await db.query('pesajes',
        where: 'animal_id = ? AND is_deleted = ?',
        whereArgs: [animalId, 0],
        orderBy: 'fecha_pesaje DESC');
  }

  Future<Map<String, dynamic>?> getUltimoPesaje(String animalId) async {
    final list = await getPesajesByAnimal(animalId);
    if (list.isNotEmpty) return list.first;
    return null;
  }

  Future<List<Map<String, dynamic>>> getUnsyncedPesajes() async {
    final db = await instance.database;
    return await db.query('pesajes', where: 'is_synced = ?', whereArgs: [0]);
  }

  // =========================================================================
  // SYNC: Conteo de registros pendientes
  // =========================================================================

  Future<int> getPendingSyncCount() async {
    final db = await instance.database;
    try {
      final result = await db.rawQuery('''
        SELECT
          (SELECT COUNT(*) FROM fincas WHERE is_synced = 0) +
          (SELECT COUNT(*) FROM animales WHERE is_synced = 0) +
          (SELECT COUNT(*) FROM produccion_leche WHERE is_synced = 0) +
          (SELECT COUNT(*) FROM registros_salud WHERE is_synced = 0) +
          (SELECT COUNT(*) FROM registros_reproductivos WHERE is_synced = 0) +
          (SELECT COUNT(*) FROM pesajes WHERE is_synced = 0) AS total
      ''');
      return Sqflite.firstIntValue(result) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Verifica si una identificación/arete ya existe en la misma finca (evitar duplicados locales)
  Future<bool> existeIdentificacion(String fincaId, String identificacion) async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) FROM animales WHERE finca_id = ? AND LOWER(identificacion) = LOWER(?) AND is_deleted = 0',
      [fincaId, identificacion.trim()],
    );
    final count = Sqflite.firstIntValue(result) ?? 0;
    return count > 0;
  }

  /// Marca un registro como sincronizado
  Future<void> markAsSynced(String table, String id) async {
    final db = await instance.database;
    await db.update(table, {'is_synced': 1}, where: 'id = ?', whereArgs: [id]);
    notifyDataChanged();
  }

  /// Marca los tratamientos de un registro de salud como sincronizados
  Future<void> markTratamientosAsSyncedByRegistro(String registroSaludId) async {
    final db = await instance.database;
    await db.update('tratamientos', {'is_synced': 1},
        where: 'registro_salud_id = ?', whereArgs: [registroSaludId]);
    notifyDataChanged();
  }

  /// Marca todos los lotes subidos en un Push en una sola transacción.
  Future<void> markBatchAsSynced({
    List<String> fincaIds = const [],
    List<String> animalIds = const [],
    List<String> produccionIds = const [],
    List<String> saludIds = const [],
    List<String> reproIds = const [],
    List<String> pesajeIds = const [],
  }) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in fincaIds) {
        batch.update('fincas', {'is_synced': 1}, where: 'id = ?', whereArgs: [id]);
      }
      for (final id in animalIds) {
        batch.update('animales', {'is_synced': 1}, where: 'id = ?', whereArgs: [id]);
      }
      for (final id in produccionIds) {
        batch.update('produccion_leche', {'is_synced': 1}, where: 'id = ?', whereArgs: [id]);
      }
      for (final id in saludIds) {
        batch.update('registros_salud', {'is_synced': 1}, where: 'id = ?', whereArgs: [id]);
        batch.update('tratamientos', {'is_synced': 1},
            where: 'registro_salud_id = ?', whereArgs: [id]);
      }
      for (final id in reproIds) {
        batch.update('registros_reproductivos', {'is_synced': 1},
            where: 'id = ?', whereArgs: [id]);
      }
      for (final id in pesajeIds) {
        batch.update('pesajes', {'is_synced': 1}, where: 'id = ?', whereArgs: [id]);
      }
      await batch.commit(noResult: true);
    });
    notifyDataChanged();
  }

  Future<({Set<String> existing, Set<String> unsynced})> _loadSyncIds(
    Transaction txn,
    String table,
  ) async {
    final rows = await txn.rawQuery('SELECT id, is_synced FROM $table');
    final existing = <String>{};
    final unsynced = <String>{};
    for (final r in rows) {
      final id = r['id'] as String?;
      if (id == null) continue;
      existing.add(id);
      if ((r['is_synced'] as int? ?? 1) == 0) {
        unsynced.add(id);
      }
    }
    return (existing: existing, unsynced: unsynced);
  }

  /// Aplica los datos descargados del Pull en una única transacción Batch,
  /// protegiendo registros locales con `is_synced = 0` para no sobrescribir cambios pendientes.
  Future<void> applyServerPullBatch(Map<String, dynamic> data) async {
    final db = await instance.database;
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final fincaIds = await _loadSyncIds(txn, 'fincas');
      final animalIds = await _loadSyncIds(txn, 'animales');
      final prodIds = await _loadSyncIds(txn, 'produccion_leche');
      final reproIds = await _loadSyncIds(txn, 'registros_reproductivos');
      final pesajeIds = await _loadSyncIds(txn, 'pesajes');
      final saludIds = await _loadSyncIds(txn, 'registros_salud');

      final batch = txn.batch();

      final fincas = (data['fincas'] as List<dynamic>?) ?? const [];
      for (final f in fincas) {
        final id = f['id'] as String?;
        if (id == null || fincaIds.unsynced.contains(id)) continue;
        final row = <String, dynamic>{
          'id': id,
          'nombre': f['nombre'],
          'municipio_id': f['municipioId'],
          'comarca': f['comarca'] ?? '',
          'latitud': (f['latitud'] as num?)?.toDouble() ?? 0.0,
          'longitud': (f['longitud'] as num?)?.toDouble() ?? 0.0,
          'created_at': f['createdAt'] ?? nowIso,
          'is_deleted': (f['isDeleted'] == true) ? 1 : 0,
          'is_synced': 1,
        };
        if (fincaIds.existing.contains(id)) {
          batch.update('fincas', row, where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('fincas', row);
        }
      }

      final animales = (data['animales'] as List<dynamic>?) ?? const [];
      for (final a in animales) {
        final id = a['id'] as String?;
        if (id == null || animalIds.unsynced.contains(id)) continue;
        final row = <String, dynamic>{
          'id': id,
          'finca_id': a['fincaId'],
          'raza_id': a['razaId'],
          'identificacion': a['identificacion'],
          'sexo': a['sexo'],
          'fecha_nacimiento': a['fechaNacimiento'],
          'estado': a['estado'] ?? 1,
          'madre_id': a['madreId'],
          'padre_id': a['padreId'],
          'motivo_baja': a['motivoBaja'],
          'fecha_baja': a['fechaBaja'],
          'created_at': a['createdAt'] ?? nowIso,
          'is_deleted': (a['isDeleted'] == true) ? 1 : 0,
          'is_synced': 1,
        };

        if (animalIds.existing.contains(id)) {
          batch.update('animales', row, where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('animales', row);
        }
      }

      final produccion = (data['produccion'] as List<dynamic>?) ?? const [];
      for (final p in produccion) {
        final id = p['id'] as String?;
        if (id == null || prodIds.unsynced.contains(id)) continue;
        final row = <String, dynamic>{
          'id': id,
          'animal_id': p['animalId'],
          'fecha': p['fecha'],
          'jornada': p['jornada'],
          'volumen_litros': (p['volumenLitros'] as num?)?.toDouble() ?? 0.0,
          'created_at': p['createdAt'] ?? nowIso,
          'is_deleted': (p['isDeleted'] == true) ? 1 : 0,
          'is_synced': 1,
        };
        if (prodIds.existing.contains(id)) {
          batch.update('produccion_leche', row, where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('produccion_leche', row);
        }
      }

      final reproduccion = (data['reproduccion'] as List<dynamic>?) ?? const [];
      for (final r in reproduccion) {
        final id = r['id'] as String?;
        if (id == null || reproIds.unsynced.contains(id)) continue;
        final row = <String, dynamic>{
          'id': id,
          'animal_id': r['animalId'],
          'tipo_evento': r['tipoEvento'],
          'fecha_evento': r['fechaEvento'],
          'toro_id': r['toroId'],
          'observaciones': r['observaciones'],
          'created_at': r['createdAt'] ?? nowIso,
          'is_deleted': (r['isDeleted'] == true) ? 1 : 0,
          'is_synced': 1,
        };
        if (reproIds.existing.contains(id)) {
          batch.update('registros_reproductivos', row, where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('registros_reproductivos', row);
        }
      }

      final pesajes = (data['pesajes'] as List<dynamic>?) ?? const [];
      for (final ps in pesajes) {
        final id = ps['id'] as String?;
        if (id == null || pesajeIds.unsynced.contains(id)) continue;
        final row = <String, dynamic>{
          'id': id,
          'animal_id': ps['animalId'],
          'fecha_pesaje': ps['fechaPesaje'],
          'peso_kg': (ps['pesoKg'] as num?)?.toDouble() ?? 0.0,
          'metodo_pesaje': ps['metodoPesaje'] ?? 'Báscula Digital',
          'observaciones': ps['observaciones'],
          'created_at': ps['createdAt'] ?? nowIso,
          'is_deleted': (ps['isDeleted'] == true) ? 1 : 0,
          'is_synced': 1,
        };
        if (pesajeIds.existing.contains(id)) {
          batch.update('pesajes', row, where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('pesajes', row);
        }
      }

      final salud = (data['salud'] as List<dynamic>?) ?? const [];
      for (final s in salud) {
        final id = s['id'] as String?;
        if (id == null || saludIds.unsynced.contains(id)) continue;
        final row = <String, dynamic>{
          'id': id,
          'animal_id': s['animalId'],
          'enfermedad_id': s['enfermedadId'],
          'fecha_deteccion': s['fechaDeteccion'],
          'observaciones': s['observaciones'],
          'created_at': s['createdAt'] ?? nowIso,
          'is_deleted': (s['isDeleted'] == true) ? 1 : 0,
          'is_synced': 1,
        };
        if (saludIds.existing.contains(id)) {
          batch.update('registros_salud', row, where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('registros_salud', row);
        }

        batch.delete('registro_salud_sintomas',
            where: 'registro_salud_id = ?', whereArgs: [id]);
        final sintomasIds = (s['sintomasIds'] as List<dynamic>?) ?? const [];
        for (final sintomaId in sintomasIds) {
          batch.insert(
            'registro_salud_sintomas',
            {'registro_salud_id': id, 'sintoma_id': sintomaId.toString()},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        batch.delete('tratamientos',
            where: 'registro_salud_id = ?', whereArgs: [id]);
        final tratamientos = (s['tratamientos'] as List<dynamic>?) ?? const [];
        for (final t in tratamientos) {
          batch.insert(
            'tratamientos',
            {
              'id': t['id'],
              'registro_salud_id': id,
              'medicamento_id': t['medicamentoId'],
              'dosis_aplicada': (t['dosisAplicada'] as num?)?.toDouble() ?? 0.0,
              'created_at': nowIso,
              'is_synced': 1,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      await batch.commit(noResult: true);
    });
    notifyDataChanged();
  }

  // =========================================================================
  // ANULACIÓN / BAJA Y EDICIÓN DE ESTADO (CORRECCIÓN DE CAPTURAS EN CAMPO)
  // =========================================================================

  /// Da de baja lógica un animal con motivo y fecha explícita, marcado para sync.
  Future<void> darBajaAnimal(String animalId, String motivo, String fechaBaja) async {
    final db = await instance.database;
    await db.update(
      'animales',
      {
        'is_deleted': 1,
        'motivo_baja': motivo,
        'fecha_baja': fechaBaja,
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [animalId],
    );
    notifyDataChanged();
  }

  /// Actualiza el estado de salud del animal (1=Sano, 2=Enfermo, 3=En Tratamiento).
  Future<void> actualizarEstadoSaludAnimal(String animalId, int nuevoEstado) async {
    final db = await instance.database;
    await db.update(
      'animales',
      {'estado': nuevoEstado, 'is_synced': 0},
      where: 'id = ?',
      whereArgs: [animalId],
    );
    notifyDataChanged();
  }

  /// Anula lógicamente un registro de producción de leche.
  Future<void> anularProduccionLeche(String id) async {
    final db = await instance.database;
    await db.update(
      'produccion_leche',
      {'is_deleted': 1, 'is_synced': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyDataChanged();
  }

  /// Anula lógicamente un pesaje.
  Future<void> anularPesaje(String id) async {
    final db = await instance.database;
    await db.update(
      'pesajes',
      {'is_deleted': 1, 'is_synced': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyDataChanged();
  }

  /// Anula lógicamente un registro de salud.
  Future<void> anularRegistroSalud(String id) async {
    final db = await instance.database;
    await db.update(
      'registros_salud',
      {'is_deleted': 1, 'is_synced': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyDataChanged();
  }

  /// Anula lógicamente un evento reproductivo.
  Future<void> anularRegistroReproductivo(String id) async {
    final db = await instance.database;
    await db.update(
      'registros_reproductivos',
      {'is_deleted': 1, 'is_synced': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyDataChanged();
  }

  /// Obtiene la producción ya registrada para una fecha (yyyy-MM-dd) y jornada (1=AM, 2=PM).
  Future<Map<String, dynamic>> getProduccionJornadaFecha(
    String fincaId,
    String fechaYmd,
    int jornada,
  ) async {
    final db = await instance.database;
    final nextYmd = ZootecniaHelper.nextYmdFromStr(fechaYmd);
    final rows = await db.rawQuery('''
      SELECT pl.animal_id, SUM(pl.volumen_litros) AS litros, COUNT(*) AS cnt
      FROM produccion_leche pl
      INNER JOIN animales a ON pl.animal_id = a.id
      WHERE a.finca_id = ?
        AND a.is_deleted = 0
        AND pl.is_deleted = 0
        AND pl.jornada = ?
        AND pl.fecha >= ?
        AND pl.fecha < ?
      GROUP BY pl.animal_id
    ''', [fincaId, jornada, fechaYmd, nextYmd]);

    double totalLitros = 0.0;
    int totalRegistros = 0;
    final Map<String, double> porAnimal = {};
    for (final row in rows) {
      final animalId = row['animal_id'] as String?;
      final litros = (row['volumen_litros'] as num?)?.toDouble() ??
          (row['litros'] as num?)?.toDouble() ??
          0.0;
      final cnt = (row['cnt'] as num?)?.toInt() ?? 0;
      totalLitros += litros;
      totalRegistros += cnt;
      if (animalId != null) {
        porAnimal[animalId] = litros;
      }
    }
    return {
      'totalLitros': totalLitros,
      'count': totalRegistros,
      'porAnimal': porAnimal,
    };
  }

  /// Consulta madre, padre e hijos activos de un animal.
  Future<Map<String, dynamic>> getGenealogiaAnimal(String animalId) async {
    final db = await instance.database;
    final currentRows = await db.rawQuery('''
      SELECT a.*, r.nombre AS raza_nombre
      FROM animales a
      LEFT JOIN razas r ON a.raza_id = r.id
      WHERE a.id = ?
      LIMIT 1
    ''', [animalId]);
    final animal = currentRows.isNotEmpty ? currentRows.first : null;
    if (animal == null) {
      return {
        'animal': null,
        'madre': null,
        'padre': null,
        'hijos': <Map<String, dynamic>>[],
      };
    }

    Map<String, dynamic>? madre;
    final madreId = animal['madre_id'] as String?;
    if (madreId != null && madreId.isNotEmpty) {
      final mRows = await db.query('animales', where: 'id = ?', whereArgs: [madreId], limit: 1);
      if (mRows.isNotEmpty) madre = mRows.first;
    }

    Map<String, dynamic>? padre;
    final padreId = animal['padre_id'] as String?;
    if (padreId != null && padreId.isNotEmpty) {
      final pRows = await db.query('animales', where: 'id = ?', whereArgs: [padreId], limit: 1);
      if (pRows.isNotEmpty) padre = pRows.first;
    }

    final hijos = await db.rawQuery('''
      SELECT a.id, a.identificacion, a.sexo, a.fecha_nacimiento, a.madre_id, a.padre_id,
             r.nombre AS raza_nombre
      FROM animales a
      LEFT JOIN razas r ON a.raza_id = r.id
      WHERE (a.madre_id = ? OR a.padre_id = ?) AND a.is_deleted = 0
      ORDER BY a.fecha_nacimiento DESC
    ''', [animalId, animalId]);

    return {
      'animal': animal,
      'madre': madre,
      'padre': padre,
      'hijos': hijos,
    };
  }

  // =========================================================================
  // GESTIÓN DE SESIÓN: Limpieza de datos al cambiar de usuario
  // =========================================================================

  /// Borra **únicamente los datos operativos** del usuario (Bloque B):
  /// fincas, animales, producción de leche, registros de salud, tratamientos, reproducción y pesajes.
  ///
  /// Los catálogos (razas, enfermedades, medicamentos, geografía) se conservan
  /// ya que son datos globales del sistema, no pertenecen a ningún usuario.
  Future<void> clearUserData() async {
    final db = await instance.database;
    await db.transaction((txn) async {
      // Orden importante: respetar FK (hijos antes que padres)
      await txn.delete('registro_salud_sintomas');
      await txn.delete('tratamientos');
      await txn.delete('registros_salud');
      await txn.delete('registros_reproductivos');
      await txn.delete('pesajes');
      await txn.delete('produccion_leche');
      await txn.delete('potreros');
      await txn.delete('animales');
      await txn.delete('fincas');
    });
    notifyDataChanged();
  }

  /// Obtiene todos los registros de una tabla catálogo sin filtros.
  Future<List<Map<String, dynamic>>> getAll(String table) async {
    final db = await instance.database;
    return await db.query(table, orderBy: 'nombre ASC');
  }

  /// Municipios filtrados por departamento (para el dropdown en cascada de farm_setup).
  Future<List<Map<String, dynamic>>> getMunicipiosByDepartamento(
      String departamentoId) async {
    final db = await instance.database;
    return await db.query(
      'municipios',
      where: 'departamento_id = ?',
      whereArgs: [departamentoId],
      orderBy: 'nombre ASC',
    );
  }

  /// Fincas pendientes de sincronizar.
  Future<List<Map<String, dynamic>>> getUnsyncedFincas() async {
    final db = await instance.database;
    return await db.query('fincas', where: 'is_synced = ?', whereArgs: [0]);
  }

  // =========================================================================
  // ASISTENCIA INTELIGENTE: HISTÓRICOS Y CÁLCULOS ZOOTÉCNICOS
  // =========================================================================

  /// Obtiene la última producción de leche de un animal específico
  Future<Map<String, dynamic>?> getUltimaProduccionByAnimal(String animalId) async {
    final db = await instance.database;
    final results = await db.query(
      'produccion_leche',
      where: 'animal_id = ? AND is_deleted = 0',
      whereArgs: [animalId],
      orderBy: 'fecha DESC, created_at DESC',
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  /// Obtiene un mapa con la última producción de leche para cada hembra de la finca
  Future<Map<String, Map<String, dynamic>>> getUltimasProduccionesFinca(String fincaId) async {
    final db = await instance.database;
    List<Map<String, dynamic>> results;
    try {
      results = await db.rawQuery('''
        SELECT animal_id, volumen_litros, jornada, fecha, created_at
        FROM (
          SELECT pl.animal_id, pl.volumen_litros, pl.jornada, pl.fecha, pl.created_at,
                 ROW_NUMBER() OVER (
                   PARTITION BY pl.animal_id
                   ORDER BY pl.fecha DESC, pl.created_at DESC, pl.rowid DESC
                 ) AS rn
          FROM produccion_leche pl
          INNER JOIN animales a ON pl.animal_id = a.id
          WHERE a.finca_id = ? AND pl.is_deleted = 0
        )
        WHERE rn = 1
      ''', [fincaId]);
    } catch (_) {
      results = await db.rawQuery('''
        SELECT p1.animal_id, p1.volumen_litros, p1.jornada, p1.fecha, p1.created_at
        FROM produccion_leche p1
        INNER JOIN animales a ON p1.animal_id = a.id
        WHERE a.finca_id = ? AND p1.is_deleted = 0
          AND p1.id = (
            SELECT p2.id FROM produccion_leche p2
            WHERE p2.animal_id = p1.animal_id AND p2.is_deleted = 0
            ORDER BY p2.fecha DESC, p2.created_at DESC, p2.rowid DESC
            LIMIT 1
          )
      ''', [fincaId]);
    }

    final Map<String, Map<String, dynamic>> map = {};
    for (final row in results) {
      final animalId = row['animal_id'] as String?;
      if (animalId != null && !map.containsKey(animalId)) {
        map[animalId] = row;
      }
    }
    return map;
  }

  /// Obtiene el último parto registrado de una vaca para cálculo de días abiertos
  Future<Map<String, dynamic>?> getUltimoParto(String animalId) async {
    final db = await instance.database;
    final results = await db.query(
      'registros_reproductivos',
      where: 'animal_id = ? AND LOWER(tipo_evento) = ? AND is_deleted = 0',
      whereArgs: [animalId, 'parto'],
      orderBy: 'fecha_evento DESC',
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  /// Obtiene el último evento reproductivo (celo, monta, inseminación, parto, etc.)
  Future<Map<String, dynamic>?> getUltimoEventoReproductivo(String animalId) async {
    final db = await instance.database;
    final results = await db.query(
      'registros_reproductivos',
      where: 'animal_id = ? AND is_deleted = 0',
      whereArgs: [animalId],
      orderBy: 'fecha_evento DESC',
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  /// Obtiene un mapa con el último peso registrado para cada animal de la finca
  Future<Map<String, double>> getUltimosPesajesFinca(String fincaId) async {
    final db = await instance.database;
    List<Map<String, dynamic>> results;
    try {
      results = await db.rawQuery('''
        SELECT animal_id, peso_kg
        FROM (
          SELECT p.animal_id, p.peso_kg,
                 ROW_NUMBER() OVER (
                   PARTITION BY p.animal_id
                   ORDER BY p.fecha_pesaje DESC, p.created_at DESC, p.rowid DESC
                 ) AS rn
          FROM pesajes p
          INNER JOIN animales a ON p.animal_id = a.id
          WHERE a.finca_id = ? AND p.is_deleted = 0
        )
        WHERE rn = 1
      ''', [fincaId]);
    } catch (_) {
      results = await db.rawQuery('''
        SELECT p1.animal_id, p1.peso_kg
        FROM pesajes p1
        INNER JOIN animales a ON p1.animal_id = a.id
        WHERE a.finca_id = ? AND p1.is_deleted = 0
          AND p1.id = (
            SELECT p2.id FROM pesajes p2
            WHERE p2.animal_id = p1.animal_id AND p2.is_deleted = 0
            ORDER BY p2.fecha_pesaje DESC, p2.created_at DESC, p2.rowid DESC
            LIMIT 1
          )
      ''', [fincaId]);
    }

    final Map<String, double> map = {};
    for (final row in results) {
      final aId = row['animal_id'] as String?;
      final peso = (row['peso_kg'] as num?)?.toDouble();
      if (aId != null && peso != null && !map.containsKey(aId)) {
        map[aId] = peso;
      }
    }
    return map;
  }
}
