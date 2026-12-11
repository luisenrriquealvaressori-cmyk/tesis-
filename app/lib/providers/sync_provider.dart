import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/local_database.dart';
import '../config/api_config.dart';

enum SyncState {
  synced,  // Internet OK, sin datos pendientes
  pending, // Hay datos pendientes por sincronizar
  offline, // Sin conexión a internet
  syncing, // Sincronización en progreso
  error,   // Falló la última sincronización sin cambios locales pendientes
}

class SyncProvider extends ChangeNotifier {
  static const String _lastSyncPrefKey = 'agro_last_sync_at';

  SyncState _currentState = SyncState.offline;
  int _pendingCount = 0;
  bool _isConnected = false;
  String? _lastError;
  String _syncStepMessage = '';
  DateTime? _lastSyncAt;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  StreamSubscription<void>? _dbChangesSubscription;
  Timer? _autoSyncTimer;
  Timer? _coldStartPingTimer;
  String? Function()? _getUserId;
  String? Function()? _getToken;

  static String get _baseUrl => ApiConfig.baseUrl;

  bool _isServerOnline = false;
  bool _isCheckingServer = false;

  SyncState get currentState => _currentState;
  int get pendingCount => _pendingCount;
  bool get isConnected => _isConnected;
  bool get isServerOnline => _isServerOnline;
  bool get isCheckingServer => _isCheckingServer;
  String? get lastError => _lastError;
  String get syncStepMessage => _syncStepMessage;
  DateTime? get lastSyncAt => _lastSyncAt;

  SyncProvider() {
    _initConnectivity();
  }

  Future<void> _initConnectivity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedIso = prefs.getString(_lastSyncPrefKey);
      if (savedIso != null && savedIso.isNotEmpty) {
        _lastSyncAt = DateTime.tryParse(savedIso);
      }
    } catch (_) {}

    _dbChangesSubscription = LocalDatabase.instance.onDataChanged.listen((_) {
      refreshPendingCount();
    });

    final results = await Connectivity().checkConnectivity();
    _updateConnectionStatus(results);

    _connectivitySubscription =
        Connectivity().onConnectivityChanged.listen(_updateConnectionStatus);

    await refreshPendingCount();
    final online = await checkServerOnlineStatus();
    if (_isConnected && !online) {
      // Cold-start en Render puede tardar ~25-40s en despertar; reintentar una vez
      _coldStartPingTimer?.cancel();
      _coldStartPingTimer = Timer(const Duration(seconds: 20), () async {
        if (!_isConnected || _isServerOnline) return;
        final up = await checkServerOnlineStatus();
        if (up) _scheduleAutoSyncIfPossible();
      });
    }
  }

  void attachCredentialsProvider(
    String? Function() getUserId,
    String? Function() getToken,
  ) {
    _getUserId = getUserId;
    _getToken = getToken;
    _scheduleAutoSyncIfPossible();
  }

  void _scheduleAutoSyncIfPossible() {
    _autoSyncTimer?.cancel();
    if (!_isConnected ||
        !_isServerOnline ||
        _pendingCount <= 0 ||
        _currentState == SyncState.syncing) {
      return;
    }

    final uid = _getUserId?.call();
    final token = _getToken?.call();
    if (uid == null ||
        uid.isEmpty ||
        uid.startsWith('user_local_') ||
        token == null ||
        token.isEmpty ||
        token.startsWith('local_token')) {
      return;
    }

    _autoSyncTimer = Timer(const Duration(seconds: 4), () async {
      if (!_isConnected ||
          _pendingCount <= 0 ||
          _currentState == SyncState.syncing) {
        return;
      }
      final u = _getUserId?.call();
      final t = _getToken?.call();
      if (u != null &&
          t != null &&
          !u.startsWith('user_local_') &&
          !t.startsWith('local_token')) {
        await syncFullBidirectional(u, t);
      }
    });
  }

  void _updateConnectionStatus(List<ConnectivityResult> results) {
    _isConnected = !results.contains(ConnectivityResult.none);
    _evaluateState();
    if (_isConnected) {
      checkServerOnlineStatus().then((up) {
        if (up) _scheduleAutoSyncIfPossible();
      });
    } else {
      _autoSyncTimer?.cancel();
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
    _scheduleAutoSyncIfPossible();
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
        // 4. Marcar todos los registros como sincronizados en SQLite en una sola transacción
        await LocalDatabase.instance.markBatchAsSynced(
          fincaIds: fincas.map((f) => f['id'] as String).toList(),
          animalIds: animales.map((a) => a['id'] as String).toList(),
          produccionIds: produccion.map((p) => p['id'] as String).toList(),
          saludIds: registrosSalud.map((rs) => rs['id'] as String).toList(),
          reproIds: registrosReproductivos.map((rr) => rr['id'] as String).toList(),
          pesajeIds: pesajes.map((ps) => ps['id'] as String).toList(),
        );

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
      _syncStepMessage = '';
      _currentState = SyncState.offline;
      notifyListeners();
      return false;
    }

    await refreshPendingCount();
    _currentState = SyncState.syncing;
    _lastError = null;
    _syncStepMessage = _pendingCount > 0
        ? 'Enviando $_pendingCount registro(s) al servidor...'
        : 'Conectando con la nube...';
    notifyListeners();

    try {
      // 1. PUSH: Enviar primero cambios locales si hay pendientes
      if (_pendingCount > 0) {
        final pushSuccess = await syncDataNow(usuarioId, token);
        if (!pushSuccess) {
          _syncStepMessage = '';
          _currentState = _pendingCount > 0 ? SyncState.pending : SyncState.error;
          notifyListeners();
          return false;
        }
      }

      // 2. PULL: Descargar cambios actualizados desde el servidor/web hacia SQLite
      _syncStepMessage = 'Actualizando datos del hato...';
      notifyListeners();

      final pullSuccess = await pullUserData(token);
      await refreshPendingCount();

      if (pullSuccess) {
        _lastSyncAt = DateTime.now();
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_lastSyncPrefKey, _lastSyncAt!.toIso8601String());
        } catch (_) {}
      }

      _syncStepMessage = '';
      _currentState = (pullSuccess && _pendingCount == 0)
          ? SyncState.synced
          : (_pendingCount > 0 ? SyncState.pending : SyncState.error);
      notifyListeners();
      return pullSuccess;
    } catch (e) {
      _syncStepMessage = '';
      _lastError = _formatErrorMessage(e);
      await refreshPendingCount();
      _currentState = _pendingCount > 0 ? SyncState.pending : SyncState.error;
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
        await LocalDatabase.instance.applyServerPullBatch(data);
        await refreshPendingCount();
        return true;
      }
      _lastError = 'Error al descargar datos (${response.statusCode})';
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
        'madreId': a['madre_id'],
        'padreId': a['padre_id'],
        'motivoBaja': a['motivo_baja'],
        'fechaBaja': a['fecha_baja'],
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
        'isDeleted': (rr['is_deleted'] ?? 0) == 1,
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
    _autoSyncTimer?.cancel();
    _coldStartPingTimer?.cancel();
    _connectivitySubscription?.cancel();
    _dbChangesSubscription?.cancel();
    super.dispose();
  }
}
