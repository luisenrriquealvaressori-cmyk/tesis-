import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Estado global de preferencias visuales (incluye Modo Sol / Alto Contraste).
class UiProvider extends ChangeNotifier {
  static const String _prefKey = 'agro_high_contrast_sun';

  bool _highContrast = false;

  bool get highContrast => _highContrast;

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _highContrast = prefs.getBool(_prefKey) ?? false;
    } catch (_) {
      _highContrast = false;
    }
    notifyListeners();
  }

  Future<void> toggleHighContrast() async {
    _highContrast = !_highContrast;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, _highContrast);
    } catch (_) {}
  }
}
