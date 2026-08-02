import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../widgets/custom_app_bar.dart';
import '../widgets/bottom_nav_bar.dart';
import '../data/local_database.dart';
import '../providers/auth_provider.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';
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

  List<Map<String, dynamic>> _ultimosRegistros = [];
  List<Map<String, dynamic>> _produccion7Dias = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (auth.nombre != null && auth.nombre!.isNotEmpty) {
        final primerNombre = auth.nombre!.trim().split(' ').first;
        setState(() => _nombreGanadero = primerNombre);
      }
    });
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      final fincaId = finca['id'] as String;
      final totalAnimales = await LocalDatabase.instance.getTotalAnimales(fincaId);
      final kpis = await LocalDatabase.instance.getKPIsProduccion(fincaId);
      final ultimosRegistros = await LocalDatabase.instance.getUltimosRegistrosSalud(fincaId);
      final produccion7Dias = await LocalDatabase.instance.getProduccionUltimos7Dias(fincaId);
      final desglose = await LocalDatabase.instance.getResumenDesgloseInformativo(fincaId);
      
      if (mounted) {
        setState(() {
          _fincaNombre = finca['nombre'] as String;
          _totalAnimales = totalAnimales;
          _litrosHoy = (kpis['litrosHoy'] as num).toDouble();
          _kgLecheHoy = (kpis['kgLecheHoy'] as num).toDouble();
          _vacasOrdenadasHoy = kpis['vacasOrdenadasHoy'] as int;
          _promedioVacaDia = (kpis['promedioVacaDia'] as num).toDouble();
          _totalUGM = (kpis['totalUGM'] as num).toDouble();
          _vacasEnRetiroCount = kpis['vacasEnRetiroCount'] as int;
          _ultimosRegistros = ultimosRegistros;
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
                // ── Header Card estilo iOS Glass ────────────────────────────
                _buildIosHeaderCard(),

                const SizedBox(height: 16),

                // ── Resumen Informativo Zootécnico del Hato ─────────
                _buildResumenInformativoHato(),

                const SizedBox(height: 16),

                // ── Alerta Sanitaria de Retiro de Leche ─────────────────────
                if (_vacasEnRetiroCount > 0) ...[
                  _buildIosRetiroAlert(),
                  const SizedBox(height: 16),
                ],

                // ── Grid 2x2 de KPIs Ganaderos estilo iOS Glass ──────────────
                _buildKpiGrid(),

                const SizedBox(height: 24),

                // ── Gráfica estilo Apple Health ─────────────────────────────
                _buildAppleHealthChart(),

                const SizedBox(height: 24),

                // ── Acciones Rápidas Agrupadas iOS ──────────────────────────
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    'ACCIONES RÁPIDAS',
                    style: IosTheme.captionUpper,
                  ),
                ),
                IosGroupedCard(
                  margin: EdgeInsets.zero,
                  children: [
                    IosListTile(
                      title: 'Registrar Nuevo Animal',
                      subtitle: 'Ficha individual bovina con código de arete',
                      leading: _buildIconBox(
                          CupertinoIcons.add_circled_solid, IosTheme.systemGreen),
                      showChevron: true,
                      onTap: () async {
                        await context.push('/register_animal');
                        _loadDashboardData();
                      },
                    ),
                    IosListTile(
                      title: 'Registrar Ordeño Diario',
                      subtitle: 'Control de volumen AM/PM en litros y Kg',
                      leading: _buildIconBox(
                          CupertinoIcons.drop_fill, IosTheme.systemTeal),
                      showChevron: true,
                      onTap: () async {
                        await context.push('/milking');
                        _loadDashboardData();
                      },
                    ),
                    IosListTile(
                      title: 'Reportar Evento Sanitario',
                      subtitle: 'Registro de diagnósticos y tratamientos',
                      leading: _buildIconBox(
                          CupertinoIcons.heart_fill, IosTheme.systemRed),
                      showChevron: true,
                      onTap: () async {
                        await context.push('/health_record');
                        _loadDashboardData();
                      },
                    ),
                    IosListTile(
                      title: 'Evento Reproductivo',
                      subtitle: 'Inseminación, celo y diagnóstico de gestación',
                      leading: _buildIconBox(
                          CupertinoIcons.sparkles, IosTheme.systemIndigo),
                      showChevron: true,
                      onTap: () async {
                        await context.push('/reproductive_record');
                        _loadDashboardData();
                      },
                    ),
                    IosListTile(
                      title: 'Control de Pesaje Corporal (GDP)',
                      subtitle: 'Registro de peso y Ganancia Media Diaria en kg/día',
                      leading: _buildIconBox(
                          CupertinoIcons.speedometer, IosTheme.systemBlue),
                      showChevron: true,
                      onTap: () async {
                        await context.push('/weight_record');
                        _loadDashboardData();
                      },
                    ),
                    IosListTile(
                      title: 'Panel Logístico y Distribución',
                      subtitle: 'Censo por lotes, vacas secas, ordeño y UGM',
                      leading: _buildIconBox(
                          CupertinoIcons.chart_pie_fill, IosTheme.systemGreen),
                      showChevron: true,
                      onTap: () async {
                        await context.push('/logistics');
                        _loadDashboardData();
                      },
                    ),
                    IosListTile(
                      title: 'Centro de Sincronización',
                      subtitle: 'Sincronizar cambios offline con el servidor',
                      leading: _buildIconBox(
                          CupertinoIcons.cloud_upload_fill, IosTheme.systemOrange),
                      showChevron: true,
                      onTap: () async {
                        await context.push('/sync');
                        _loadDashboardData();
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // ── Eventos de Salud del Hato ────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'EVENTOS DE SALUD RECIENTES (${_ultimosRegistros.length})',
                      style: IosTheme.captionUpper,
                    ),
                    GestureDetector(
                      onTap: () async {
                        await context.push('/health_record');
                        _loadDashboardData();
                      },
                      child: Text(
                        'Ver Todos',
                        style: IosTheme.footnote.copyWith(
                          color: IosTheme.systemGreen,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_ultimosRegistros.isEmpty)
                  IosGlassContainer(
                    child: Center(
                      child: Text(
                        'No hay eventos sanitarios registrados.',
                        style: IosTheme.subheadline,
                      ),
                    ),
                  )
                else
                  IosGroupedCard(
                    margin: EdgeInsets.zero,
                    children: _ultimosRegistros.map((reg) {
                      final esObligatorio =
                          (reg['notificacion_obligatoria'] as int?) == 1;
                      final fechaStr = reg['fecha_deteccion'] != null &&
                              reg['fecha_deteccion'].toString().length >= 10
                          ? reg['fecha_deteccion'].toString().substring(0, 10)
                          : '—';

                      return IosListTile(
                        title: 'Arete #${reg['animal_id']}',
                        subtitle:
                            '${reg['enfermedad_nombre'] ?? 'Diagnóstico'} • $fechaStr',
                        leading: CircleAvatar(
                          radius: 18,
                          backgroundColor: esObligatorio
                              ? IosTheme.systemRed.withValues(alpha: 0.12)
                              : IosTheme.systemGreen.withValues(alpha: 0.12),
                          child: Icon(
                            esObligatorio
                                ? CupertinoIcons.exclamationmark_triangle_fill
                                : CupertinoIcons.bandage_fill,
                            color: esObligatorio
                                ? IosTheme.systemRed
                                : IosTheme.systemGreen,
                            size: 18,
                          ),
                        ),
                        trailing: IosBadge(
                          label: esObligatorio ? 'Alerta' : 'Control',
                          color: esObligatorio
                              ? IosTheme.systemRed
                              : IosTheme.systemGreen,
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) async {
          if (index == 1) {
            await context.push('/ganado');
            if (!context.mounted) return;
            _loadDashboardData();
          }
          if (index == 2) {
            await context.push('/health_record');
            if (!context.mounted) return;
            _loadDashboardData();
          }
        },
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
                      Text(
                        'PANEL ZOOTÉCNICO',
                        style: IosTheme.captionUpper.copyWith(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      IosBadge(
                        label: 'Offline Ready',
                        color: IosTheme.systemGreen,
                        icon: CupertinoIcons.wifi,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Hola, $_nombreGanadero 👋',
                    style: IosTheme.largeTitle.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(CupertinoIcons.location_solid,
                          color: Color(0xFFA7F3D0), size: 16),
                      const SizedBox(width: 4),
                      Text(
                        _fincaNombre,
                        style: IosTheme.callout.copyWith(
                          color: const Color(0xFFD1FAE5),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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
  Widget _buildIosRetiroAlert() {
    return IosGlassContainer(
      backgroundColor: IosTheme.systemRed.withValues(alpha: 0.08),
      borderColor: IosTheme.systemRed.withValues(alpha: 0.3),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: IosTheme.systemRed.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(CupertinoIcons.exclamationmark_shield_fill,
                color: IosTheme.systemRed, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '⚠️ RETIRO SANITARIO EN CURSO',
                  style: IosTheme.footnote.copyWith(
                    color: IosTheme.systemRed,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$_vacasEnRetiroCount vacas bajo tratamiento. Leche no apta para venta comercial.',
                  style: IosTheme.subheadline.copyWith(
                    color: IosTheme.labelPrimary,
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
                title: 'CENSO / UGM',
                value: '$_totalAnimales',
                unit: 'cab',
                subtext: '$_totalUGM UGM',
                icon: CupertinoIcons.paw_solid,
                accentColor: IosTheme.systemGreen,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildIosKpiTile(
                title: 'LECHE HOY',
                value: _litrosHoy.toStringAsFixed(1),
                unit: 'L',
                subtext: '${_kgLecheHoy.toStringAsFixed(1)} kg',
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
                title: 'PROMEDIO / VACA',
                value: _promedioVacaDia.toStringAsFixed(1),
                unit: 'L/día',
                subtext: '$_vacasOrdenadasHoy vacas en ordeño',
                icon: CupertinoIcons.speedometer,
                accentColor: IosTheme.systemOrange,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildIosKpiTile(
                title: 'RETIRO SANITARIO',
                value: '$_vacasEnRetiroCount',
                unit: 'vacas',
                subtext: _vacasEnRetiroCount > 0 ? 'Descarte' : '100% Sano',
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
  }) {
    return IosGlassContainer(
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
                  style: IosTheme.captionUpper.copyWith(fontSize: 10),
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
                  fontSize: 11,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            subtext,
            style: IosTheme.footnote.copyWith(fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ── Gráfica de Tendencia de Producción estilo Apple Health ─────────────────
  Widget _buildAppleHealthChart() {
    if (_produccion7Dias.isEmpty) {
      return IosGlassContainer(
        child: Center(
          child: Column(
            children: [
              const Icon(CupertinoIcons.graph_square,
                  size: 36, color: IosTheme.labelSecondary),
              const SizedBox(height: 8),
              Text('Sin datos de producción recientes.',
                  style: IosTheme.subheadline),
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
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
                  Text('Tendencia Láctea (7 Días)', style: IosTheme.title3),
                ],
              ),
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

  Widget _buildIconBox(IconData icon, Color color) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, color: color, size: 18),
    );
  }

  Widget _buildResumenInformativoHato() {
    return IosGlassContainer(
      padding: const EdgeInsets.all(16),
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
                  icon: CupertinoIcons.sparkles,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Censo de sexo sin desbordamiento (Flexible & TextOverflow.ellipsis)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Text('Por Sexo:', style: IosTheme.footnote),
                const Spacer(),
                Flexible(
                  child: Text(
                    '♀ $_hembrasCount Hembras',
                    style: IosTheme.footnote.copyWith(fontWeight: FontWeight.bold, color: Colors.pink.shade700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '♂ $_machosCount Machos',
                    style: IosTheme.footnote.copyWith(fontWeight: FontWeight.bold, color: Colors.blue.shade700),
                    overflow: TextOverflow.ellipsis,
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
