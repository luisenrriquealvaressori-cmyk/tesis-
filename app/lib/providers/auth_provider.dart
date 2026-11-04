import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../data/local_database.dart';
import '../services/draft_storage_service.dart';

class AuthProvider extends ChangeNotifier {
  String? _token;
  String? _usuarioId;
  String? _nombre;
  String? _telefono;
  bool _isLoading = false;
  String? _lastError;

  static String get _baseUrl => ApiConfig.baseUrl;

  String? get token => _token;
  String? get usuarioId => _usuarioId;
  String? get nombre => _nombre;
  String? get telefono => _telefono;
  bool get isAuthenticated => _token != null;
  bool get isLocalOnlySession =>
      _token != null && _token!.startsWith('local_token');
  bool get isLoading => _isLoading;
  String? get lastError => _lastError;

  Future<void> initAuth() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('agro_token');
    _usuarioId = prefs.getString('agro_userid');
    _nombre = prefs.getString('agro_nombre');
    _telefono = prefs.getString('agro_telefono');
    notifyListeners();
  }

  Future<bool> login(String telefono, String clave,
      {bool preserveLocalData = false}) async {
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'telefono': telefono, 'clave': clave}),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final nuevoUsuarioId = data['usuarioId'] as String;

        final prefs = await SharedPreferences.getInstance();
        final prevUsuarioId = prefs.getString('agro_userid');
        final wasLocalUser =
            prevUsuarioId != null && prevUsuarioId.startsWith('user_local_');

        // Si el usuario que inicia sesión es diferente al que tenía sesión anterior
        // (y no es la migración de su propia sesión local recién creada), limpiar SQLite.
        if (!preserveLocalData &&
            !wasLocalUser &&
            prevUsuarioId != null &&
            prevUsuarioId != nuevoUsuarioId) {
          await LocalDatabase.instance.clearUserData();
          await DraftStorageService.instance.clearAllDrafts();
        }

        _token = data['token'];
        _usuarioId = nuevoUsuarioId;
        _nombre = data['nombre'];
        _telefono = telefono;

        await prefs.setString('agro_token', _token!);
        await prefs.setString('agro_userid', _usuarioId!);
        await prefs.setString('agro_nombre', _nombre!);
        await prefs.setString('agro_telefono', telefono);
        await prefs.setString('agro_clave', clave);

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        try {
          final body = jsonDecode(response.body);
          _lastError = body['error'] ?? 'Credenciales incorrectas';
        } catch (_) {
          _lastError = 'Credenciales incorrectas (${response.statusCode})';
        }
      }
    } catch (e) {
      _lastError =
          'No se pudo conectar al servidor. Verifica tu conexión a internet.';
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<bool> register({
    required String nombre,
    required String telefono,
    required String clave,
    required String municipioId,
    required String comarca,
  }) async {
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('agro_nombre', nombre);
    await prefs.setString('agro_telefono', telefono);
    await prefs.setString('agro_clave', clave);
    await prefs.setString('agro_municipio_id', municipioId);
    await prefs.setString('agro_comarca', comarca);

    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'nombre': nombre,
              'telefono': telefono,
              'clave': clave,
              'municipioId': municipioId,
              'comarca': comarca,
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return await login(telefono, clave, preserveLocalData: true);
      } else if (response.statusCode == 409) {
        // Si el teléfono ya existe en el servidor, intentar iniciar sesión con la clave dada
        final loggedIn =
            await login(telefono, clave, preserveLocalData: true);
        if (loggedIn) return true;
        _lastError =
            'Este número de teléfono ya está registrado. Inicia sesión con tu contraseña.';
        _isLoading = false;
        notifyListeners();
        return false;
      } else {
        try {
          final body = jsonDecode(response.body);
          _lastError = body['error'] ?? 'Error al registrar usuario';
        } catch (_) {
          _lastError = 'Error al registrar usuario (${response.statusCode})';
        }
      }
    } catch (e) {
      // Si no hay red o el servidor está despertando, permitir sesión local temporal
      // guardando las credenciales para sincronizar el registro automáticamente luego.
      await setLocalSession(
        nombre: nombre,
        telefono: telefono,
        clave: clave,
        municipioId: municipioId,
        comarca: comarca,
      );
      _isLoading = false;
      notifyListeners();
      return true;
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// Si el usuario operó con una sesión local temporal (`local_token_...`),
  /// registra o autentica automáticamente su cuenta en el servidor antes de sincronizar.
  Future<bool> ensureServerAuthenticated() async {
    if (_token != null &&
        !_token!.startsWith('local_token') &&
        _usuarioId != null &&
        !_usuarioId!.startsWith('user_local_')) {
      return true;
    }

    final prefs = await SharedPreferences.getInstance();
    final nombre = _nombre ?? prefs.getString('agro_nombre') ?? 'Ganadero';
    final telefono = _telefono ?? prefs.getString('agro_telefono');
    final clave = prefs.getString('agro_clave');
    var municipioId = prefs.getString('agro_municipio_id');
    var comarca = prefs.getString('agro_comarca') ?? 'Central';

    if (telefono == null ||
        telefono.isEmpty ||
        clave == null ||
        clave.isEmpty) {
      _lastError =
          'Inicia sesión con tu teléfono y contraseña para sincronizar con el servidor.';
      return false;
    }

    if (municipioId == null || municipioId.isEmpty) {
      final finca = await LocalDatabase.instance.getFinca();
      municipioId = finca?['municipio_id'] as String?;
      if (finca?['comarca'] != null &&
          (finca!['comarca'] as String).isNotEmpty) {
        comarca = finca['comarca'] as String;
      }
    }

    if (municipioId == null || municipioId.isEmpty) {
      // Intentar iniciar sesión directamente si ya tenía cuenta
      return await login(telefono, clave, preserveLocalData: true);
    }

    return await register(
      nombre: nombre,
      telefono: telefono,
      clave: clave,
      municipioId: municipioId,
      comarca: comarca,
    );
  }

  Future<void> setLocalSession({
    required String nombre,
    required String telefono,
    String? clave,
    String? municipioId,
    String? comarca,
  }) async {
    _token = 'local_token_${DateTime.now().millisecondsSinceEpoch}';
    _usuarioId = 'user_local_${DateTime.now().millisecondsSinceEpoch}';
    _nombre = nombre;
    _telefono = telefono;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('agro_token', _token!);
    await prefs.setString('agro_userid', _usuarioId!);
    await prefs.setString('agro_nombre', _nombre!);
    await prefs.setString('agro_telefono', telefono);
    if (clave != null && clave.isNotEmpty) {
      await prefs.setString('agro_clave', clave);
    }
    if (municipioId != null && municipioId.isNotEmpty) {
      await prefs.setString('agro_municipio_id', municipioId);
    }
    if (comarca != null && comarca.isNotEmpty) {
      await prefs.setString('agro_comarca', comarca);
    }
    notifyListeners();
  }

  Future<void> logout() async {
    // Limpiar datos operativos del SQLite local y borradores antes de cerrar sesión.
    // Garantiza que el siguiente usuario que ingrese no vea datos ajenos.
    await LocalDatabase.instance.clearUserData();
    await DraftStorageService.instance.clearAllDrafts();

    _token = null;
    _usuarioId = null;
    _nombre = null;
    _telefono = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('agro_token');
    await prefs.remove('agro_userid');
    await prefs.remove('agro_nombre');
    await prefs.remove('agro_telefono');
    await prefs.remove('agro_clave');
    await prefs.remove('agro_municipio_id');
    await prefs.remove('agro_comarca');
    notifyListeners();
  }
}
