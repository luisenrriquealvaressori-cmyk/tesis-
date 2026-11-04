import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import '../data/local_database.dart';
import '../config/api_config.dart';

enum SyncState {
  synced,  // Internet OK, sin datos pendientes
  pending, // Hay datos pendientes por sincronizar
  offline, // Sin conexión a internet
  syncing, // Sincronización en progreso
}

class SyncProvider extends ChangeNotifier {
  SyncState _currentState = SyncState.offline;
  int _pendingCount = 0;
  bool _isConnected = false;
  String? _lastError;

  late StreamSubscription<List<ConnectivityResult>> _connectivitySubscription;

  static String get _baseUrl => ApiConfig.baseUrl;

  bool _isServerOnline = false;
  bool _isCheckingServer = false;

  SyncState get currentState => _currentState;
  int get pendingCount => _pendingCount;
  bool get isConnected => _isConnected;
  bool get isServerOnline => _isServerOnline;
  bool get isCheckingServer => _isCheckingServer;
  String? get lastError => _lastError;

  SyncProvider() {
    _initConnectivity();
  }

  Future<void> _initConnectivity() async {
    final results = await Connectivity().checkConnectivity();
    _updateConnectionStatus(results);

    _connectivitySubscription =
        Connectivity().onConnectivityChanged.listen(_updateConnectionStatus);

    await refreshPendingCount();
    await checkServerOnlineStatus();
  }

  void _updateConnectionStatus(List<ConnectivityResult> results) {
    _isConnected = !results.contains(ConnectivityResult.none);
    _evaluateState();
    if (_isConnected) {
      checkServerOnlineStatus();
    }
  }

  /// Realiza un PING HTTP real al servidor backend en Render (Neon DB)
  /// para verificar en tiempo real si el servidor está en línea o inaccesible.
  Future<bool> checkServerOnlineStatus() async {
    if (!_isConnected) {
      _isServerOnline = false;
      notifyListeners();
      return false;
    }

    _isCheckingServer = true;
    notifyListeners();

    try {
      // /api/sync/health es un ping ligero; antes se descargaban todos los catálogos (/pull).
      // Cualquier respuesta < 500 (incluido 404 de un servidor aún sin actualizar) indica que el servidor está vivo.
      final response = await http
          .get(Uri.parse('$_baseUrl/api/sync/health'))
          .timeout(const Duration(seconds: 15));
      _isServerOnline = response.statusCode < 500;
    } catch (_) {
      _isServerOnline = false;
    } finally {
      _isCheckingServer = false;
      notifyListeners();
    }
    return _isServerOnline;
  }

  Future<void> refreshPendingCount() async {
    _pendingCount = await LocalDatabase.instance.getPendingSyncCount();
    _evaluateState();
  }

  void _evaluateState() {
    if (_currentState == SyncState.syncing) return; // No interrumpir sync en curso
    if (!_isConnected) {
      _currentState = SyncState.offline;
    } else if (_pendingCount > 0) {
      _currentState = SyncState.pending;
    } else {
      _currentState = SyncState.synced;
    }
    notifyListeners();
  }

  /// Helper para reintentos con backoff exponencial
  Future<http.Response> _retryWithBackoff(
    Future<http.Response> Function() action, {
    int maxRetries = 3,
  }) async {
    int retryCount = 0;
    while (true) {
      try {
        final response = await action();
        // Si la respuesta es exitosa o es un error del cliente (ej. 400, 401), no reintentar
        if (response.statusCode < 500) {
          return response;
        }
        if (retryCount >= maxRetries) return response;
      } catch (e) {
        if (retryCount >= maxRetries) rethrow;
      }
      
      retryCount++;
      final delaySeconds = 1 << retryCount; // 2, 4, 8 segundos
      await Future.delayed(Duration(seconds: delaySeconds));
    }
  }

  /// Sincroniza todos los registros pendientes con el servidor.
  /// Retorna `true` si fue exitoso.
  Future<bool> syncDataNow(String usuarioId, String token) async {
    if (!_isConnected || _pendingCount == 0) return false;

    _currentState = SyncState.syncing;
    _lastError = null;
    notifyListeners();

    try {
      // 1. Recopilar todos los datos pendientes de SQLite
      final fincas = await LocalDatabase.instance.getUnsyncedFincas();
      final animales = await LocalDatabase.instance.getUnsyncedAnimales();
      final produccion = await LocalDatabase.instance.getUnsyncedProduccion();
      final registrosSalud =
          await LocalDatabase.instance.getUnsyncedRegistrosSalud();
      final registrosReproductivos =
          await LocalDatabase.instance.getUnsyncedRegistrosReproductivos();
      final pesajes = await LocalDatabase.instance.getUnsyncedPesajes();

      // 2. Construir el payload para POST /api/sync/push
      final payload = {
        'usuarioId': usuarioId,
        'fincasNuevas': fincas.map(_mapFinca).toList(),
        'animalesNuevos': animales.map(_mapAnimal).toList(),
        'produccionLecheNuevos': produccion.map(_mapProduccion).toList(),
        'registrosSaludNuevos': registrosSalud.map(_mapRegistroSalud).toList(),
        'registrosReproductivosNuevos': registrosReproductivos.map(_mapRegistroReproductivo).toList(),
        'pesajesNuevos': pesajes.map(_mapPesaje).toList(),
      };

      // 3. Enviar al servidor con backoff exponencial
      final response = await _retryWithBackoff(() => http
          .post(
            Uri.parse('$_baseUrl/api/sync/push'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 60)));

      if (response.statusCode == 200) {
        // 4. Marcar todos los registros como sincronizados en SQLite
        for (final f in fincas) {
          await LocalDatabase.instance.markAsSynced('fincas', f['id'] as String);
        }
        for (final a in animales) {
          await LocalDatabase.instance.markAsSynced('animales', a['id'] as String);
        }
        for (final p in produccion) {
          await LocalDatabase.instance
              .markAsSynced('produccion_leche', p['id'] as String);
        }
        for (final rs in registrosSalud) {
          await LocalDatabase.instance
              .markAsSynced('registros_salud', rs['id'] as String);
          await LocalDatabase.instance
              .markTratamientosAsSyncedByRegistro(rs['id'] as String);
        }
        for (final rr in registrosReproductivos) {
          await LocalDatabase.instance
              .markAsSynced('registros_reproductivos', rr['id'] as String);
        }
        for (final ps in pesajes) {
          await LocalDatabase.instance.markAsSynced('pesajes', ps['id'] as String);
        }

        await refreshPendingCount();
        return true;
      } else if (response.statusCode == 401) {
        _lastError =
            'Sesión expirada o no autorizada (401). Cierra sesión y vuelve a ingresar.';
        _currentState = SyncState.pending;
        notifyListeners();
        return false;
      } else {
        String err = 'Error del servidor (${response.statusCode})';
        String detail = '';
        if (response.body.trim().isNotEmpty) {
          try {
            final body = jsonDecode(response.body);
            if (body is Map) {
              err = (body['error'] ?? err).toString();
              detail = (body['detail'] ?? body['message'] ?? '').toString();
            }
          } catch (_) {
            detail = response.body.trim();
          }
        }
        _lastError = detail.trim().isNotEmpty ? '$err (${detail.trim()})' : err;
        _currentState = SyncState.pending;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _lastError = 'Error de conexión: ${e.toString()}';
      _currentState = SyncState.pending;
      notifyListeners();
      return false;
    }
  }

  /// Sincronización bidireccional completa (Móvil <-> Servidor <-> Web).
  /// 1. PUSH: Envía cambios locales pendientes (Móvil -> Servidor/Web).
  /// 2. PULL: Descarga actualizaciones más recientes (Web/Servidor -> Móvil).
  Future<bool> syncFullBidirectional(String usuarioId, String token) async {
    if (!_isConnected) {
      _lastError = 'Sin conexión a internet';
      _currentState = SyncState.offline;
      notifyListeners();
      return false;
    }

    _currentState = SyncState.syncing;
    _lastError = null;
    notifyListeners();

    try {
      // 1. PUSH: Enviar primero cambios locales si hay pendientes
      if (_pendingCount > 0) {
        final pushSuccess = await syncDataNow(usuarioId, token);
        if (!pushSuccess) {
          _currentState = SyncState.pending;
          notifyListeners();
          return false;
        }
      }

      // 2. PULL: Descargar cambios actualizados desde el servidor/web hacia SQLite
      final pullSuccess = await pullUserData(token);

      await refreshPendingCount();
      _currentState = SyncState.synced;
      notifyListeners();
      return pullSuccess;
    } catch (e) {
      _lastError = _formatErrorMessage(e);
      _currentState = SyncState.pending;
      notifyListeners();
      return false;
    }
  }

  String _formatErrorMessage(Object error) {
    final msg = error.toString();
    if (msg.contains('SocketException') ||
        msg.contains('Connection refused') ||
        msg.contains('ClientException') ||
        msg.contains('Failed host lookup')) {
      return 'No se pudo conectar con el servidor central. Verifica tu conexión a la red.';
    }
    if (msg.contains('TimeoutException')) {
      return 'El servidor tardó demasiado en responder. Intenta nuevamente.';
    }
    if (msg.contains('DatabaseException') || msg.contains('SQLITE')) {
      return 'Aviso de base de datos local al sincronizar. Se ha restablecido la verificación.';
    }
    return msg.replaceAll('Exception:', '').trim();
  }

  /// Descarga los datos propios del usuario desde el servidor.
  Future<bool> pullUserData(String token) async {
    if (!_isConnected) return false;

    try {
      final response = await _retryWithBackoff(() => http
          .get(
            Uri.parse('$_baseUrl/api/sync/pull-user-data'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 30)));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;

        // Insertar fincas del servidor en SQLite local
        final fincas = (data['fincas'] as List<dynamic>?) ?? [];
        for (final f in fincas) {
          await LocalDatabase.instance.insertFinca({
            'id': f['id'],
            'nombre': f['nombre'],
            'municipio_id': f['municipioId'],
            'comarca': f['comarca'] ?? '',
            'latitud': (f['latitud'] as num?)?.toDouble() ?? 0.0,
            'longitud': (f['longitud'] as num?)?.toDouble() ?? 0.0,
            'created_at': f['createdAt'] ?? DateTime.now().toIso8601String(),
            'is_deleted': (f['isDeleted'] == true) ? 1 : 0,
            'is_synced': 1, // Ya está en el servidor
          });
        }

        // Insertar animales del servidor en SQLite local
        final animales = (data['animales'] as List<dynamic>?) ?? [];
        for (final a in animales) {
          await LocalDatabase.instance.insertAnimal({
            'id': a['id'],
            'finca_id': a['fincaId'],
            'raza_id': a['razaId'],
            'identificacion': a['identificacion'],
            'sexo': a['sexo'],
            'fecha_nacimiento': a['fechaNacimiento'],
            'estado': a['estado'] ?? 1,
            'created_at': a['createdAt'] ?? DateTime.now().toIso8601String(),
            'is_deleted': (a['isDeleted'] == true) ? 1 : 0,
            'is_synced': 1, // Ya está en el servidor
          });
        }

        // Insertar producción reciente del servidor (últimos 60 días)
        final produccion = (data['produccion'] as List<dynamic>?) ?? [];
        for (final p in produccion) {
          await LocalDatabase.instance.insertProduccionLeche({
            'id': p['id'],
            'animal_id': p['animalId'],
            'fecha': p['fecha'],
            'jornada': p['jornada'],
            'volumen_litros': (p['volumenLitros'] as num?)?.toDouble() ?? 0.0,
            'created_at': DateTime.now().toIso8601String(),
            'is_deleted': (p['isDeleted'] == true) ? 1 : 0,
            'is_synced': 1, // Ya está en el servidor
          });
        }

        // Insertar reproducción del servidor
        final reproduccion = (data['reproduccion'] as List<dynamic>?) ?? [];
        for (final r in reproduccion) {
          // La tabla local de reproducción no tiene is_deleted: un borrado del servidor se aplica eliminando la fila.
          if (r['isDeleted'] == true) {
            final db = await LocalDatabase.instance.database;
            await db.delete('registros_reproductivos',
                where: 'id = ?', whereArgs: [r['id']]);
            continue;
          }
          await LocalDatabase.instance.insertRegistroReproductivo({
            'id': r['id'],
            'animal_id': r['animalId'],
            'tipo_evento': r['tipoEvento'],
            'fecha_evento': r['fechaEvento'],
            'toro_id': r['toroId'],
            'observaciones': r['observaciones'],
            'is_synced': 1, // Ya está en el servidor
          });
        }

        // Insertar pesajes del servidor
        final pesajes = (data['pesajes'] as List<dynamic>?) ?? [];
        for (final ps in pesajes) {
          await LocalDatabase.instance.insertPesaje({
            'id': ps['id'],
            'animal_id': ps['animalId'],
            'fecha_pesaje': ps['fechaPesaje'],
            'peso_kg': (ps['pesoKg'] as num?)?.toDouble() ?? 0.0,
            'metodo_pesaje': ps['metodoPesaje'] ?? 'Báscula Digital',
            'observaciones': ps['observaciones'],
            'created_at': ps['createdAt'] ?? DateTime.now().toIso8601String(),
            'is_deleted': (ps['isDeleted'] == true) ? 1 : 0,
            'is_synced': 1, // Ya está en el servidor
          });
        }

        // Insertar registros de salud del servidor
        final salud = (data['salud'] as List<dynamic>?) ?? [];
        for (final s in salud) {
          final sintomasIds = (s['sintomasIds'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              <String>[];
          final tratamientos = (s['tratamientos'] as List<dynamic>?)
                  ?.map((t) => {
                        'id': t['id'],
                        'registro_salud_id': s['id'],
                        'medicamento_id': t['medicamentoId'],
                        'dosis_aplicada':
                            (t['dosisAplicada'] as num?)?.toDouble() ?? 0.0,
                        'created_at': DateTime.now().toIso8601String(),
                        'is_synced': 1,
                      })
                  .toList() ??
              <Map<String, dynamic>>[];

          await LocalDatabase.instance.insertRegistroSalud(
            {
              'id': s['id'],
              'animal_id': s['animalId'],
              'enfermedad_id': s['enfermedadId'],
              'fecha_deteccion': s['fechaDeteccion'],
              'observaciones': s['observaciones'],
              'created_at': DateTime.now().toIso8601String(),
              'is_deleted': (s['isDeleted'] == true) ? 1 : 0,
              'is_synced': 1,
            },
            sintomasIds,
            tratamientos,
          );
        }

        await refreshPendingCount();
        return true;
      }
      return false;
    } catch (e) {
      _lastError = 'Error al descargar datos: ${e.toString()}';
      return false;
    }
  }

  // =========================================================================
  // Mappers: SQLite row → API DTO
  // =========================================================================
  Map<String, dynamic> _mapFinca(Map<String, dynamic> f) => {
        'id': f['id'],
        'municipioId': f['municipio_id'],
        'nombre': f['nombre'],
        'comarca': f['comarca'] ?? '',
        'lat': f['latitud'] ?? 0.0,
        'lng': f['longitud'] ?? 0.0,
        'isDeleted': (f['is_deleted'] ?? 0) == 1,
      };

  Map<String, dynamic> _mapAnimal(Map<String, dynamic> a) => {
        'id': a['id'],
        'fincaId': a['finca_id'],
        'razaId': a['raza_id'],
        'identificacion': a['identificacion'],
        'sexo': a['sexo'],
        'fechaNacimiento': a['fecha_nacimiento'],
        'estado': a['estado'],
        'isDeleted': (a['is_deleted'] ?? 0) == 1,
      };

  Map<String, dynamic> _mapProduccion(Map<String, dynamic> p) => {
        'id': p['id'],
        'animalId': p['animal_id'],
        'fecha': p['fecha'],
        'jornada': p['jornada'],
        'volumenLitros': p['volumen_litros'],
        'isDeleted': (p['is_deleted'] ?? 0) == 1,
      };

  Map<String, dynamic> _mapRegistroSalud(Map<String, dynamic> rs) => {
        'id': rs['id'],
        'animalId': rs['animal_id'],
        'enfermedadId': rs['enfermedad_id'],
        'fechaDeteccion': rs['fecha_deteccion'],
        'observaciones': rs['observaciones'],
        'isDeleted': (rs['is_deleted'] ?? 0) == 1,
        'sintomasIdsMarcados': rs['sintomasIdsMarcados'] ?? [],
        'tratamientosNuevos': (rs['tratamientosNuevos'] as List<dynamic>?)
                ?.map((t) => {
                      'id': t['id'],
                      'medicamentoId': t['medicamento_id'],
                      'dosis': t['dosis_aplicada'],
                    })
                .toList() ??
            [],
      };

  Map<String, dynamic> _mapRegistroReproductivo(Map<String, dynamic> rr) => {
        'id': rr['id'],
        'animalId': rr['animal_id'],
        'tipoEvento': rr['tipo_evento'],
        'fechaEvento': rr['fecha_evento'],
        'toroId': rr['toro_id'],
        'observaciones': rr['observaciones'],
      };

  Map<String, dynamic> _mapPesaje(Map<String, dynamic> p) => {
        'id': p['id'],
        'animalId': p['animal_id'],
        'fechaPesaje': p['fecha_pesaje'],
        'pesoKg': p['peso_kg'],
        'metodoPesaje': p['metodo_pesaje'] ?? 'Báscula Digital',
        'observaciones': p['observaciones'],
        'isDeleted': (p['is_deleted'] ?? 0) == 1,
      };

  @override
  void dispose() {
    _connectivitySubscription.cancel();
    super.dispose();
  }
}
