import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../data/local_database.dart';
import '../data/catalog_seeder.dart';
import '../providers/auth_provider.dart';
import '../providers/sync_provider.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeIn;
  late Animation<double> _scale;
  String _statusText = 'Iniciando...';
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );

    _fadeIn = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _scale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    _controller.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) => _runStartupSequence());
  }

  Future<void> _runStartupSequence() async {
    // Leer todos los Providers ANTES de los awaits para evitar
    // el warning de BuildContext a través de gaps asíncronos.
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final syncProvider = Provider.of<SyncProvider>(context, listen: false);

    // Paso 1 – Catálogos base (locales, rápidos)
    _setStatus('Cargando catálogos...', 0.3);
    await CatalogSyncService.ensureBaseCatalogs();

    // Si no está autenticado, redirigir directo al login
    if (!authProvider.isAuthenticated) {
      if (mounted) context.go('/login');
      return;
    }

    final token = authProvider.token;
    final String? realToken =
        (token != null && !token.startsWith('local_token')) ? token : null;

    // Paso 2 – Verificar finca local
    _setStatus('Verificando configuración...', 0.6);
    var finca = await LocalDatabase.instance.getFinca();

    if (finca != null) {
      // Offline-first: ya hay datos locales, entramos sin esperar la red.
      // Los catálogos se actualizan en segundo plano.
      if (realToken != null) {
        unawaited(_refreshCatalogsInBackground(realToken));
      }
      if (mounted) context.go('/dashboard');
      return;
    }

    // Primer uso en este dispositivo: sí necesitamos el servidor.
    if (realToken != null) {
      _setStatus('Descargando tus datos...', 0.8);
      try {
        await syncProvider
            .pullUserData(realToken)
            .timeout(const Duration(seconds: 20));
      } catch (_) {
        // Sin conexión o servidor dormido: se continúa con el registro local.
      }
      finca = await LocalDatabase.instance.getFinca();
      unawaited(_refreshCatalogsInBackground(realToken));
    }

    _setStatus('Listo', 1.0);
    if (!mounted) return;

    if (finca != null) {
      context.go('/dashboard');
    } else {
      context.go('/setup');
    }
  }

  Future<void> _refreshCatalogsInBackground(String token) async {
    try {
      await CatalogSyncService.downloadAndCache(token)
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      // Silencioso: los catálogos locales siguen siendo válidos.
    }
  }

  void _setStatus(String text, double progress) {
    if (mounted) {
      setState(() {
        _statusText = text;
        _progress = progress;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Container(
        width: size.width,
        height: size.height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF012D1D), Color(0xFF0B4D34), Color(0xFF125C40)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            // ── Orbes decorativos de fondo ─────────────────────
            Positioned(
              top: -60,
              right: -60,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.04),
                ),
              ),
            ),
            Positioned(
              bottom: 80,
              left: -40,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF52B788).withValues(alpha: 0.08),
                ),
              ),
            ),

            // ── Contenido central ─────────────────────────────
            SafeArea(
              child: FadeTransition(
                opacity: _fadeIn,
                child: ScaleTransition(
                  scale: _scale,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Logo Oficial Ganadería NIC
                      Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(32),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 32,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(32),
                          child: Image.asset(
                            'assets/images/logo.png',
                            width: 130,
                            height: 130,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Icon(
                                Icons.agriculture,
                                size: 64,
                                color: Color(0xFF2C694E),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Nombre de la app
                      const Text(
                        'Ganadería NIC',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Gestión Ganadera Profesional',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 64),

                      // Barra de progreso
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 48),
                        child: Column(
                          children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              child: Text(
                                _statusText,
                                key: ValueKey<String>(_statusText),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 400),
                                curve: Curves.easeOut,
                                child: LinearProgressIndicator(
                                  value: _progress,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.15),
                                  valueColor: const AlwaysStoppedAnimation<Color>(
                                    Color(0xFF52B788),
                                  ),
                                  minHeight: 4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Pie de página ─────────────────────────────────
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Text(
                'Ganadería NIC · v2.0 · Sistema Ganadero',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 12,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
