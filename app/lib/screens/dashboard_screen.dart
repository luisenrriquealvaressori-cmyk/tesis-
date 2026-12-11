import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../widgets/custom_app_bar.dart';
import '../widgets/bottom_nav_bar.dart';
import '../data/local_database.dart';
import '../providers/auth_provider.dart';
import '../providers/sync_provider.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/notification_service.dart';
import 'package:shimmer/shimmer.dart';
import 'package:fl_chart/fl_chart.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final int _currentIndex = 0;
  bool _isLoading = true;
  String _fincaNombre = 'Cargando...';
  String _nombreGanadero = 'Ganadero';
  int _totalAnimales = 0;
  
  // Métricas KPI Ganaderas
  double _litrosHoy = 0.0;
  double _litrosComercializablesHoy = 0.0;
  double _litrosRetiroHoy = 0.0;
  double _kgLecheHoy = 0.0;
  int _vacasOrdenadasHoy = 0;
  double _promedioVacaDia = 0.0;
  double _totalUGM = 0.0;
  int _vacasEnRetiroCount = 0;

  // Desglose Informativo Zootécnico
  int _vacasGestantesCount = 0;
  int _animalesEnfermosCount = 0;
  int _ternerosCriasCount = 0;
  int _hembrasCount = 0;
  int _machosCount = 0;

  List<Map<String, dynamic>> _produccion7Dias = [];
  int _ordenoAmCount = 0;
  double _ordenoAmLitros = 0.0;
  int _ordenoPmCount = 0;
  double _ordenoPmLitros = 0.0;
  StreamSubscription<void>? _dbChangesSub;

  @override
  void initState() {
    super.initState();
    _dbChangesSub = LocalDatabase.instance.onDataChanged.listen((_) {
      if (mounted) _loadDashboardData();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (auth.nombre != null && auth.nombre!.isNotEmpty) {
        final primerNombre = auth.nombre!.trim().split(' ').first;
        setState(() => _nombreGanadero = primerNombre);
      }
    });
    _loadDashboardData();
  }

  @override
  void dispose() {
    _dbChangesSub?.cancel();
    super.dispose();
  }

  Future<void> _loadDashboardData() async {
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      final fincaId = finca['id'] as String;
      final now = DateTime.now();
      final todayYmd =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final totalAnimales = await LocalDatabase.instance.getTotalAnimales(fincaId);
      final kpis = await LocalDatabase.instance.getKPIsProduccion(fincaId);
      final produccion7Dias = await LocalDatabase.instance.getProduccionUltimos7Dias(fincaId);
      final amInfo = await LocalDatabase.instance.getProduccionJornadaFecha(fincaId, todayYmd, 1);
      final pmInfo = await LocalDatabase.instance.getProduccionJornadaFecha(fincaId, todayYmd, 2);
      final desglose = await LocalDatabase.instance.getResumenDesgloseInformativo(
        fincaId,
        vacasOrdenadasHoyPrecalculadas: kpis['vacasOrdenadasHoy'] as int?,
      );
      
      if (mounted) {
        setState(() {
          _fincaNombre = finca['nombre'] as String;
          _totalAnimales = totalAnimales;
          _ordenoAmCount = (amInfo['count'] as int?) ?? 0;
          _ordenoAmLitros = (amInfo['totalLitros'] as num?)?.toDouble() ?? 0.0;
          _ordenoPmCount = (pmInfo['count'] as int?) ?? 0;
          _ordenoPmLitros = (pmInfo['totalLitros'] as num?)?.toDouble() ?? 0.0;
          _litrosHoy = (kpis['litrosHoy'] as num).toDouble();
          _litrosComercializablesHoy = (kpis['litrosComercializablesHoy'] as num? ?? _litrosHoy).toDouble();
          _litrosRetiroHoy = (kpis['litrosRetiroHoy'] as num? ?? 0.0).toDouble();
          _kgLecheHoy = (kpis['kgLecheHoy'] as num).toDouble();
          _vacasOrdenadasHoy = kpis['vacasOrdenadasHoy'] as int;
          _promedioVacaDia = (kpis['promedioVacaDia'] as num).toDouble();
          _totalUGM = (kpis['totalUGM'] as num).toDouble();
          _vacasEnRetiroCount = kpis['vacasEnRetiroCount'] as int;
          _produccion7Dias = produccion7Dias;

          _vacasGestantesCount = desglose['vacasGestantes'] as int;
          _animalesEnfermosCount = desglose['animalesEnfermos'] as int;
          _ternerosCriasCount = desglose['ternerosCrias'] as int;
          _hembrasCount = desglose['hembrasTotales'] as int;
          _machosCount = desglose['machosTotales'] as int;

          _isLoading = false;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _fincaNombre = 'Finca no configurada';
          _isLoading = false;
        });
      }
    }
  }

  /// Abre una ruta y refresca los indicadores al volver.
  Future<void> _abrir(String route) async {
    await context.push(route);
    if (!mounted) return;
    _loadDashboardData();
  }

  String _generarTextoReporteWhatsApp() {
    final now = DateTime.now();
    final fechaStr = '${now.day}/${now.month}/${now.year}';
    final vacasSecas = (_hembrasCount - _vacasOrdenadasHoy).clamp(0, 9999);
    final materiaSeca = (_totalUGM * 450 * 0.03).toStringAsFixed(1);

    return '''
*REPORTE DIARIO GANADERO - GANADERÍA NIC*
*Finca:* $_fincaNombre
*Responsable:* $_nombreGanadero
*Fecha:* $fechaStr

*PRODUCCIÓN LÁCTEA DEL DÍA:*
• Apto para tanque: ${_litrosComercializablesHoy.toStringAsFixed(1)} L (${_kgLecheHoy.toStringAsFixed(1)} kg tot. balde)${_litrosRetiroHoy > 0 ? '\n• Leche en retiro (descarte): ${_litrosRetiroHoy.toStringAsFixed(1)} L' : ''}
• Vacas ordeñadas: $_vacasOrdenadasHoy cabezas
• Promedio: ${_promedioVacaDia.toStringAsFixed(1)} L / vaca ordeñada
• Hembras sin ordeño hoy: $vacasSecas cabezas

*BIOSEGURIDAD & SANIDAD:*
• Vacas bajo retiro de leche: $_vacasEnRetiroCount ${_vacasEnRetiroCount > 0 ? "(Leche de descarte)" : "(Sin retiros)"}
• Casos clínicos activos: $_animalesEnfermosCount

*COMPOSICIÓN DEL HATO:*
• Censo Total: $_totalAnimales cabezas
• Carga Zootécnica: $_totalUGM UGM
• Vacas Preñadas: $_vacasGestantesCount
• Terneros / Crías: $_ternerosCriasCount
• Consumo diario de forraje estimado: $materiaSeca kg MS/día

_Generado automáticamente desde Ganadería NIC (Offline-First)_''';
  }

  void _mostrarDialogoWhatsApp() {
    HapticFeedback.mediumImpact();
    final reporte = _generarTextoReporteWhatsApp();

    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(
          'Reporte Diario para WhatsApp',
          style: IosTheme.title3.copyWith(fontWeight: FontWeight.w800),
        ),
        message: Column(
          children: [
            const Text('Se ha preparado el resumen zootécnico del día listo para enviar por WhatsApp:'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Text(
                reporte,
                style: const TextStyle(fontSize: 13, fontFamily: 'monospace', color: Colors.black87),
                maxLines: 10,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: reporte));
              Navigator.pop(ctx);
              AppNotificationService.success(
                context,
                'Reporte copiado al portapapeles',
                subtitle: 'Pégalo en tu chat de WhatsApp.',
              );
            },
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.doc_on_clipboard_fill, color: Color(0xFF25D366)),
                SizedBox(width: 8),
                Text('Copiar Reporte a WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF25D366))),
              ],
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cerrar'),
        ),
      ),
    );
  }

  Widget _buildShimmerDashboard() {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Shimmer.fromColors(
              baseColor: Colors.black.withValues(alpha: 0.06),
              highlightColor: Colors.white,
              child: Container(
                width: double.infinity,
                height: 150,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: IosTheme.cardRadius,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Shimmer.fromColors(
                    baseColor: Colors.black.withValues(alpha: 0.06),
                    highlightColor: Colors.white,
                    child: Container(
                        height: 110,
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: IosTheme.cardRadius)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Shimmer.fromColors(
                    baseColor: Colors.black.withValues(alpha: 0.06),
                    highlightColor: Colors.white,
                    child: Container(
                        height: 110,
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: IosTheme.cardRadius)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: IosTheme.systemGroupedBackground,
      appBar: const CustomAppBar(),
      body: _isLoading 
        ? _buildShimmerDashboard()
        : SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _loadDashboardData(),
          color: IosTheme.primaryEmerald,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header Card Ejecutivo de la Finca ───────────────────────
                _buildIosHeaderCard(),

                const SizedBox(height: 16),

                // ── Accesos directos a las tareas diarias ───────────────────────
                _buildQuickActions(),

                const SizedBox(height: 16),

                // ── Agenda operativa de hoy ─────────────────────────────────
                _buildAgendaHoy(),

                const SizedBox(height: 16),

                // ── Estado vacío: aún no hay animales ───────────────────────────
                if (_totalAnimales == 0 &&
                    _fincaNombre != 'Finca no configurada') ...[
                  _buildEmptyHerdCta(),
                  const SizedBox(height: 16),
                ],

                // ── Alerta Sanitaria de Retiro de Leche (Prioridad 1) ───────
                if (_vacasEnRetiroCount > 0) ...[
                  _buildIosRetiroAlert(),
                  const SizedBox(height: 16),
                ],

                // ── Grid 2x2 de KPIs Ganaderos Principales ──────────────────
                _buildKpiGrid(),

                const SizedBox(height: 16),

                // ── Gráfica de Producción Láctea Semanal ────────────────────
                _buildAppleHealthChart(),

                const SizedBox(height: 16),

                // ── Resumen Informativo Zootécnico del Hato ─────────────────
                _buildResumenInformativoHato(),

                const SizedBox(height: 20),

                // ── Botón WhatsApp Reporte Diario ───────────────────────────
                Semantics(
                  button: true,
                  label: 'Generar reporte diario para WhatsApp',
                  excludeSemantics: true,
                  child: GestureDetector(
                  onTap: _mostrarDialogoWhatsApp,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF25D366), Color(0xFF128C7E)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF25D366).withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(CupertinoIcons.share_solid, color: Colors.white, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Generar Reporte Diario para WhatsApp',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) => BottomNavBar.handleTabTap(context, index, _currentIndex),
      ),
    );
  }



  // ── Header Card traslúcido de Bienvenida ──────────────────────────────────
  Widget _buildIosHeaderCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [IosTheme.darkEmerald, Color(0xFF0F5132), IosTheme.primaryEmerald],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: IosTheme.cardRadius,
        boxShadow: [
          BoxShadow(
            color: IosTheme.darkEmerald.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: IosTheme.cardRadius,
        child: Stack(
          children: [
            Positioned(
              right: -20,
              top: -20,
              child: Icon(
                CupertinoIcons.leaf_arrow_circlepath,
                size: 140,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(CupertinoIcons.location_solid,
                                color: Color(0xFFC3DFD0), size: 16),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _fincaNombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: IosTheme.callout.copyWith(
                                  color: const Color(0xFFD1FAE5),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Consumer<SyncProvider>(
                        builder: (context, sync, _) {
                          final String label;
                          final Color color;
                          final IconData icon;
                          if (!sync.isConnected) {
                            label = 'Sin conexión';
                            color = const Color(0xFFFCD34D);
                            icon = CupertinoIcons.wifi_slash;
                          } else if (sync.pendingCount > 0) {
                            label = '${sync.pendingCount} por enviar';
                            color = const Color(0xFFFCD34D);
                            icon = CupertinoIcons.arrow_up_circle;
                          } else {
                            label = 'Sincronizado';
                            color = const Color(0xFFC3DFD0);
                            icon = CupertinoIcons.checkmark_circle_fill;
                          }
                          return IosBadge(label: label, color: color, icon: icon);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Panel de Control del Hato',
                    style: IosTheme.largeTitle.copyWith(color: Colors.white, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Gestión zootécnica y operativa diaria',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Alerta de Retiro Sanitario ────────────────────────────────────────────
  Widget _buildQuickActions() {
    Widget action(String label, IconData icon, Color color, String route) {
      return Expanded(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: color,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                HapticFeedback.selectionClick();
                _abrir(route);
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: Colors.white, size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        action('Registrar ordeño', CupertinoIcons.drop_fill,
            IosTheme.primaryEmerald, '/milking'),
        const SizedBox(width: 12),
        action('Registrar animal', Icons.agriculture_rounded,
            const Color(0xFF0F766E), '/register_animal'),
      ],
    );
  }

  Widget _buildAgendaHoy() {
    final pendingSync = context.watch<SyncProvider>().pendingCount;

    Widget itemRow({
      required IconData icon,
      required Color iconColor,
      required String title,
      String? actionLabel,
      Color? actionColor,
      required VoidCallback onTap,
    }) {
      return InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: IosTheme.labelPrimary,
                  ),
                ),
              ),
              if (actionLabel != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (actionColor ?? IosTheme.primaryEmerald)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    actionLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: actionColor ?? IosTheme.primaryEmerald,
                    ),
                  ),
                )
              else
                const Icon(
                  CupertinoIcons.chevron_right,
                  size: 14,
                  color: IosTheme.labelTertiary,
                ),
            ],
          ),
        ),
      );
    }

    return IosGlassContainer(
      blur: false,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AGENDA DE HOY', style: IosTheme.captionUpper),
          const SizedBox(height: 6),
          itemRow(
            icon: _ordenoAmCount > 0
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.sun_max_fill,
            iconColor: _ordenoAmCount > 0
                ? IosTheme.systemGreen
                : IosTheme.labelSecondary,
            title: _ordenoAmCount > 0
                ? 'Ordeño AM: ${_ordenoAmLitros.toStringAsFixed(1)} L ($_ordenoAmCount vacas)'
                : 'Ordeño AM pendiente',
            actionLabel: _ordenoAmCount > 0 ? null : 'Registrar',
            onTap: () => _abrir('/milking'),
          ),
          const Divider(height: 4),
          itemRow(
            icon: _ordenoPmCount > 0
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.moon_fill,
            iconColor: _ordenoPmCount > 0
                ? IosTheme.systemGreen
                : IosTheme.labelSecondary,
            title: _ordenoPmCount > 0
                ? 'Ordeño PM: ${_ordenoPmLitros.toStringAsFixed(1)} L ($_ordenoPmCount vacas)'
                : 'Ordeño PM pendiente',
            actionLabel: _ordenoPmCount > 0 ? null : 'Registrar',
            onTap: () => _abrir('/milking'),
          ),
          const Divider(height: 4),
          itemRow(
            icon: pendingSync > 0
                ? CupertinoIcons.cloud_upload_fill
                : CupertinoIcons.checkmark_seal_fill,
            iconColor:
                pendingSync > 0 ? IosTheme.systemOrange : IosTheme.systemGreen,
            title: pendingSync > 0
                ? '$pendingSync registro(s) pendientes por sincronizar'
                : 'Respaldo en la nube al día',
            actionLabel: pendingSync > 0 ? 'Sincronizar' : null,
            actionColor: IosTheme.systemOrange,
            onTap: () => _abrir('/sync'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyHerdCta() {
    return IosGlassContainer(
      blur: false,
      onTap: () => _abrir('/register_animal'),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: IosTheme.primaryEmerald.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.agriculture_rounded,
                color: IosTheme.primaryEmerald, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Aún no tienes animales registrados',
                    style: IosTheme.headline),
                const SizedBox(height: 2),
                Text(
                  'Toca aquí para registrar tu primer animal y ver tus indicadores.',
                  style: IosTheme.subheadline,
                ),
              ],
            ),
          ),
          const Icon(CupertinoIcons.chevron_right,
              size: 18, color: IosTheme.labelSecondary),
        ],
      ),
    );
  }

  Widget _buildIosRetiroAlert() {
    return IosGlassContainer(
      blur: false,
      backgroundColor: IosTheme.systemRed.withValues(alpha: 0.12),
      borderColor: IosTheme.systemRed.withValues(alpha: 0.4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: IosTheme.systemRed,
              shape: BoxShape.circle,
            ),
            child: const Icon(CupertinoIcons.exclamationmark_shield_fill,
                color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ATENCIÓN: VACA EN TRATAMIENTO',
                  style: IosTheme.footnote.copyWith(
                    color: IosTheme.systemRed,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$_vacasEnRetiroCount vaca(s) con medicamento. No mezclar su leche en el tanque comercial.',
                  style: IosTheme.footnote.copyWith(
                    color: IosTheme.labelPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Grid 2x2 de KPIs Ganaderos ────────────────────────────────────────────
  Widget _buildKpiGrid() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildIosKpiTile(
                title: 'Total ganado',
                value: '$_totalAnimales',
                unit: 'cabezas',
                subtext: '${_totalUGM.toStringAsFixed(1)} UGM de carga',
                onTap: () => _abrir('/ganado'),
                icon: Icons.agriculture_rounded,
                accentColor: IosTheme.systemGreen,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildIosKpiTile(
                title: 'Leche apta hoy',
                value: _litrosComercializablesHoy.toStringAsFixed(1),
                unit: 'Litros',
                subtext: _litrosRetiroHoy > 0
                    ? '${_litrosRetiroHoy.toStringAsFixed(1)} L en descarte'
                    : '${_kgLecheHoy.toStringAsFixed(1)} kg pesados',
                onTap: () => _abrir('/milking'),
                icon: CupertinoIcons.drop_fill,
                accentColor: IosTheme.systemTeal,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildIosKpiTile(
                title: 'Promedio por vaca',
                value: _promedioVacaDia.toStringAsFixed(1),
                unit: 'L/vaca',
                subtext: '$_vacasOrdenadasHoy vacas en ordeño',
                icon: CupertinoIcons.speedometer,
                onTap: () => _abrir('/milking'),
                accentColor: IosTheme.systemOrange,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildIosKpiTile(
                title: 'Retiro sanitario',
                value: '$_vacasEnRetiroCount',
                unit: 'vacas',
                subtext: _vacasEnRetiroCount > 0 ? 'En tratamiento' : 'Ninguna en retiro',
                onTap: () => _abrir('/health_record'),
                subIcon: _vacasEnRetiroCount > 0 ? CupertinoIcons.exclamationmark_triangle_fill : CupertinoIcons.checkmark_seal_fill,
                icon: CupertinoIcons.shield_fill,
                accentColor: _vacasEnRetiroCount > 0
                    ? IosTheme.systemRed
                    : IosTheme.systemGreen,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIosKpiTile({
    required String title,
    required String value,
    required String unit,
    required String subtext,
    required IconData icon,
    required Color accentColor,
    IconData? subIcon,
    VoidCallback? onTap,
  }) {
    return IosGlassContainer(
      blur: false,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: IosTheme.captionUpper.copyWith(fontSize: 12, letterSpacing: 0.2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accentColor, size: 14),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: IosTheme.title1.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: IosTheme.footnote.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              if (subIcon != null) ...[
                Icon(subIcon, size: 11, color: accentColor),
                const SizedBox(width: 3),
              ],
              Expanded(
                child: Text(
                  subtext,
                  style: IosTheme.footnote.copyWith(fontSize: 12),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Gráfica de Tendencia de Producción estilo Apple Health ─────────────────
  Widget _buildAppleHealthChart() {
    if (_produccion7Dias.isEmpty) {
      return IosGlassContainer(
        blur: false,
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: IosTheme.systemGreen.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(CupertinoIcons.chart_bar_alt_fill,
                    size: 26, color: IosTheme.systemGreen),
              ),
              const SizedBox(height: 10),
              Text(
                'Sin registros de producción recientes',
                style: IosTheme.callout.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Registra los ordeños diarios para visualizar la curva y tendencia láctea.',
                style: IosTheme.footnote,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final spots = _produccion7Dias.asMap().entries.map((e) {
      final idx = e.key.toDouble();
      final litros = (e.value['total_litros'] as num).toDouble();
      return FlSpot(idx, litros);
    }).toList();

    return IosGlassContainer(
      blur: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: IosTheme.systemGreen.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(CupertinoIcons.chart_bar_square_fill,
                          color: IosTheme.systemGreen, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Tendencia Láctea (7 Días)',
                        overflow: TextOverflow.ellipsis,
                        style: IosTheme.title3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('Litros', style: IosTheme.captionUpper),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 180,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (val) => FlLine(
                    color: Colors.black.withValues(alpha: 0.04),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx >= 0 && idx < _produccion7Dias.length) {
                          final fecha =
                              _produccion7Dias[idx]['fecha_corta'] as String;
                          final day = fecha.length >= 10
                              ? fecha.substring(8, 10)
                              : '$idx';
                          return Padding(
                            padding: const EdgeInsets.only(top: 6.0),
                            child: Text(day, style: IosTheme.footnote),
                          );
                        }
                        return const Text('');
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.35,
                    color: IosTheme.systemGreen,
                    barWidth: 3.5,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) =>
                          FlDotCirclePainter(
                        radius: 4,
                        color: Colors.white,
                        strokeWidth: 2.5,
                        strokeColor: IosTheme.systemGreen,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          IosTheme.systemGreen.withValues(alpha: 0.28),
                          IosTheme.systemGreen.withValues(alpha: 0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResumenInformativoHato() {
    return IosGlassContainer(
      blur: false,
      padding: const EdgeInsets.all(16),
      onTap: () => context.push('/logistics'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: IosTheme.systemGreen.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(CupertinoIcons.chart_pie_fill, color: IosTheme.systemGreen, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ESTADO Y COMPOSICIÓN DEL HATO', style: IosTheme.captionUpper),
                    Text(
                      '$_totalAnimales Bovinos Registrados • $_totalUGM UGM',
                      style: IosTheme.headline,
                    ),
                  ],
                ),
              ),
              const Icon(CupertinoIcons.chevron_right,
                  size: 16, color: IosTheme.labelSecondary),
            ],
          ),
          const SizedBox(height: 16),
          // Grid de estados informativos (2x2)
          Row(
            children: [
              Expanded(
                child: _buildStateChip(
                  label: 'En Ordeño',
                  val: '$_vacasOrdenadasHoy vacas',
                  color: IosTheme.systemTeal,
                  icon: CupertinoIcons.drop_fill,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStateChip(
                  label: 'Preñadas',
                  val: '$_vacasGestantesCount vacas',
                  color: IosTheme.systemOrange,
                  icon: CupertinoIcons.heart_fill,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildStateChip(
                  label: 'Enfermas/Trat.',
                  val: '$_animalesEnfermosCount cabezas',
                  color: IosTheme.systemRed,
                  icon: CupertinoIcons.bandage_fill,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStateChip(
                  label: 'Terneros/Crías',
                  val: '$_ternerosCriasCount cabezas',
                  color: IosTheme.systemIndigo,
                  icon: Icons.trending_up_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Censo de sexo sin desbordamiento
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Text(
                  'Por Sexo:',
                  style: IosTheme.footnote.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.pink.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.female, size: 14, color: Colors.pink),
                            const SizedBox(width: 4),
                            Text(
                              '$_hembrasCount Hembras',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.pink.shade800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.male, size: 14, color: Colors.blue),
                            const SizedBox(width: 4),
                            Text(
                              '$_machosCount Machos',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue.shade800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStateChip({
    required String label,
    required String val,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: IosTheme.caption.copyWith(color: color, fontWeight: FontWeight.bold)),
                Text(val, style: IosTheme.callout.copyWith(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
