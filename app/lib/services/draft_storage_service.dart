import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servicio centralizado para autoguardado y recuperación de borradores
/// de formularios en la aplicación móvil Ganadería NIC.
class DraftStorageService {
  static final DraftStorageService instance = DraftStorageService._internal();

  DraftStorageService._internal();

  static const String _prefix = 'agrostats_draft_';
  final Map<String, Timer> _timers = {};

  /// Programa un guardado automático debounced tras el último cambio del formulario.
  void scheduleSave(
    String formKey,
    Map<String, dynamic>? Function() dataBuilder, {
    Duration delay = const Duration(seconds: 2),
  }) {
    _timers[formKey]?.cancel();
    _timers[formKey] = Timer(delay, () async {
      _timers.remove(formKey);
      final data = dataBuilder();
      if (data == null) return;
      await saveDraft(formKey, data);
    });
  }

  /// Cancela cualquier guardado programado pendiente para [formKey].
  void cancelScheduled(String formKey) {
    _timers.remove(formKey)?.cancel();
  }

  /// Guarda un mapa de datos de borrador bajo una clave específica.
  Future<bool> saveDraft(String formKey, Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = jsonEncode(data);
      return await prefs.setString('$_prefix$formKey', jsonString);
    } catch (e) {
      debugPrint('Error al guardar borrador [$formKey]: $e');
      return false;
    }
  }

  /// Obtiene los datos del borrador si existe.
  Future<Map<String, dynamic>?> getDraft(String formKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString('$_prefix$formKey');
      if (jsonString != null && jsonString.isNotEmpty) {
        final decoded = jsonDecode(jsonString);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (e) {
      debugPrint('Error al leer borrador [$formKey]: $e');
    }
    return null;
  }

  /// Verifica si existe un borrador guardado.
  Future<bool> hasDraft(String formKey) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey('$_prefix$formKey');
  }

  /// Elimina el borrador tras un guardado exitoso.
  Future<bool> clearDraft(String formKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.remove('$_prefix$formKey');
    } catch (e) {
      debugPrint('Error al limpiar borrador [$formKey]: $e');
      return false;
    }
  }

  /// Elimina todos los borradores del sistema (al hacer logout)
  Future<void> clearAllDrafts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (e) {
      debugPrint('Error al limpiar todos los borradores: $e');
    }
  }
}
