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

    // Pequeño delay visual antes de iniciar la secuencia
    Future.delayed(const Duration(milliseconds: 600), _runStartupSequence);
  }

  Future<void> _runStartupSequence() async {
    // Leer todos los Providers ANTES de los awaits para evitar
    // el warning de BuildContext a través de gaps asíncronos.
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final syncProvider = Provider.of<SyncProvider>(context, listen: false);

    // Paso 1 – Catálogos base
    _setStatus('Cargando catálogos...', 0.2);
    await CatalogSyncService.ensureBaseCatalogs();

    // Si no está autenticado, redirigir directo al login
    if (!authProvider.isAuthenticated) {
      if (mounted) context.go('/login');
      return;
    }

    // Paso 2 – Catálogos del servidor
    if (authProvider.token != null &&
        !authProvider.token!.startsWith('local_token')) {
      _setStatus('Actualizando catálogos...', 0.45);
      await CatalogSyncService.downloadAndCache(authProvider.token!);
    }

    // Paso 3 – Verificar finca
    _setStatus('Verificando configuración...', 0.65);
    final finca = await LocalDatabase.instance.getFinca();

    // Paso 4 – Descargar datos si aplica
    if (finca == null &&
        authProvider.token != null &&
        !authProvider.token!.startsWith('local_token')) {
      _setStatus('Descargando tus datos...', 0.82);
      await syncProvider.pullUserData(authProvider.token!);
    }

    _setStatus('Listo', 1.0);

    // Revisar nuevamente si ya hay finca (pudo haber llegado del servidor)
    final fincaFinal = await LocalDatabase.instance.getFinca();

    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;

    if (fincaFinal != null) {
      context.go('/dashboard');
    } else {
      context.go('/setup');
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
                      // Logo Oficial AgroStats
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
                        'AgroStats',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          fontFamily: 'Outfit',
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
                'AgroStats · v1.0 · Sistema Ganadero',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.35),
                  fontSize: 11,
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
