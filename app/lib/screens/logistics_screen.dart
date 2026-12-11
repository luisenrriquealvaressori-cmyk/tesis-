import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../data/local_database.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/animal_ficha_sheet.dart';

class LogisticsScreen extends StatefulWidget {
  const LogisticsScreen({super.key});

  @override
  State<LogisticsScreen> createState() => _LogisticsScreenState();
}

class _LogisticsScreenState extends State<LogisticsScreen> {
  bool _isLoading = true;
  String _fincaNombre = 'Cargando...';
  String _searchQuery = '';

  int _totalAnimales = 0;
  double _totalUGM = 0.0;
  double _litrosHoy = 0.0;
  double _kgLecheHoy = 0.0;

  int _vacasOrdeno = 0;
  int _vacasSecas = 0;
  int _vacasGestantes = 0;
  int _vaquillasNovillos = 0;
  int _terneros = 0;
  int _toros = 0;

  List<Map<String, dynamic>> _animalesConRaza = [];

  @override
  void initState() {
    super.initState();
    _loadLogisticsData();
  }

  Future<void> _loadLogisticsData() async {
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      final fincaId = finca['id'] as String;
      final animales = await LocalDatabase.instance.getAnimalesConRaza(fincaId);
      final kpis = await LocalDatabase.instance.getKPIsProduccion(fincaId);
      final desglose = await LocalDatabase.instance.getResumenDesgloseInformativo(
        fincaId,
        vacasOrdenadasHoyPrecalculadas: kpis['vacasOrdenadasHoy'] as int?,
      );

      int vacasOrdenoCount = kpis['vacasOrdenadasHoy'] as int? ?? 0;
      int vacasGestantesCount = desglose['vacasGestantes'] as int? ?? 0;

      int hembrasAdultasCount = 0;
      int vaquillasCount = 0;
      int ternerosCount = 0;
      int torosCount = 0;

      final ahora = DateTime.now();

      for (final a in animales) {
        final fechaNac = DateTime.tryParse(a['fecha_nacimiento'] as String? ?? '') ?? ahora;
        final edadMeses = (ahora.difference(fechaNac).inDays / 30.44).floor();
        final sexo = a['sexo'] as int? ?? 1;

        if (edadMeses < 12) {
          ternerosCount++;
        } else if (edadMeses >= 12 && edadMeses < 24) {
          vaquillasCount++;
        } else if (edadMeses >= 24) {
          if (sexo == 2) {
            torosCount++;
          } else {
            hembrasAdultasCount++;
          }
        }
      }
      final int secasCount = (hembrasAdultasCount - vacasOrdenoCount).clamp(0, 9999);

      if (mounted) {
        setState(() {
          _fincaNombre = finca['nombre'] as String;
          _totalAnimales = animales.length;
          _animalesConRaza = animales;
          _totalUGM = (kpis['totalUGM'] as num).toDouble();
          _litrosHoy = (kpis['litrosHoy'] as num).toDouble();
          _kgLecheHoy = (kpis['kgLecheHoy'] as num).toDouble();

          _vacasOrdeno = vacasOrdenoCount;
          _vacasGestantes = vacasGestantesCount;
          _vacasSecas = secasCount;
          _vaquillasNovillos = vaquillasCount;
          _terneros = ternerosCount;
          _toros = torosCount;

          _isLoading = false;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _fincaNombre = 'Sin finca configurada';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: IosTheme.systemGroupedBackground,
      appBar: AppBar(
        title: const Text('Logística del Hato', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: IosTheme.primaryEmerald,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/dashboard');
            }
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: IosTheme.primaryEmerald))
          : RefreshIndicator(
              onRefresh: _loadLogisticsData,
              color: IosTheme.primaryEmerald,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Header Card ───────────────────────────────────────
                    IosGlassContainer(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFEFF6F2),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(CupertinoIcons.square_grid_2x2_fill, color: IosTheme.primaryEmerald, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('CONTROL LOGÍSTICO Y CENSO', style: IosTheme.captionUpper),
                                    Text(_fincaNombre, style: IosTheme.title2),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6F2),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFC3DFD0)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Expanded(child: _buildHeaderKpi('Total Bovinos', '$_totalAnimales cab')),
                                Container(width: 1, height: 28, color: const Color(0xFFC3DFD0)),
                                Expanded(child: _buildHeaderKpi('Carga UGM', '${_totalUGM.toStringAsFixed(1)} UGM')),
                                Container(width: 1, height: 28, color: const Color(0xFFC3DFD0)),
                                Expanded(child: _buildHeaderKpi('Leche Hoy', '${_litrosHoy.toStringAsFixed(1)} L')),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // ── Distribución por Lotes Operativos ──────────────────
                    Text('DISTRIBUCIÓN POR LOTES OPERATIVOS', style: IosTheme.captionUpper),
                    const SizedBox(height: 8),

                    GridView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        mainAxisExtent: 108,
                      ),
                      children: [
                        _buildLogisticsCard(
                          title: 'En Ordeño',
                          count: '$_vacasOrdeno vacas',
                          sub: '${_kgLecheHoy.toStringAsFixed(1)} kg leche hoy',
                          color: IosTheme.systemTeal,
                          icon: CupertinoIcons.drop_fill,
                        ),
                        _buildLogisticsCard(
                          title: 'Gestantes (Preñadas)',
                          count: '$_vacasGestantes vacas',
                          sub: 'FEP proyectada',
                          color: IosTheme.systemOrange,
                          icon: CupertinoIcons.heart_fill,
                        ),
                        _buildLogisticsCard(
                          title: 'Secas / Horras',
                          count: '$_vacasSecas vacas',
                          sub: 'Descanso pre-parto',
                          color: IosTheme.systemGreen,
                          icon: Icons.pause_circle_outline,
                        ),
                        _buildLogisticsCard(
                          title: 'Vaquillas / Novillos',
                          count: '$_vaquillasNovillos cabezas',
                          sub: '12 - 24 meses',
                          color: IosTheme.systemBlue,
                          icon: Icons.agriculture_outlined,
                        ),
                        _buildLogisticsCard(
                          title: 'Terneros / Crías',
                          count: '$_terneros cabezas',
                          sub: '< 12 meses lactantes',
                          color: IosTheme.systemIndigo,
                          icon: Icons.trending_up_rounded,
                        ),
                        _buildLogisticsCard(
                          title: 'Toros Reproductores',
                          count: '$_toros machos',
                          sub: 'Sementales (1.2 UGM)',
                          color: const Color(0xFF294E70),
                          icon: CupertinoIcons.shield_fill,
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // ── Buscador y Listado de Animales ─────────────────────
                    Text('BÚSQUEDA Y CENSO COMPLETO DEL HATO', style: IosTheme.captionUpper),
                    const SizedBox(height: 8),

                    // Buscador
                    TextField(
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: InputDecoration(
                        hintText: 'Buscar por arete o raza...',
                        prefixIcon: const Icon(CupertinoIcons.search),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Listado
                    ..._animalesConRaza.where((a) {
                      final tag = (a['identificacion'] as String? ?? '').toLowerCase();
                      final raza = (a['raza_nombre'] as String? ?? '').toLowerCase();
                      final query = _searchQuery.toLowerCase();
                      return tag.contains(query) || raza.contains(query);
                    }).map((a) {
                      final arete = a['identificacion'] as String? ?? 'S/N';
                      final raza = a['raza_nombre'] as String? ?? 'Sin raza';
                      final isMacho = (a['sexo'] == 2 || a['sexo'] == 'Macho');
                      final sexoStr = isMacho ? 'Macho' : 'Hembra';
                      final isSynced = a['is_synced'] == 1;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: IosGlassContainer(
                          blur: false,
                          onTap: () => AnimalFichaSheet.show(
                            context,
                            animal: a,
                            onChanged: _loadLogisticsData,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: (isMacho ? Colors.blue : Colors.pink).withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        isMacho ? Icons.male : Icons.female,
                                        color: isMacho ? Colors.blue.shade700 : Colors.pink.shade700,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Arete #$arete', overflow: TextOverflow.ellipsis, style: IosTheme.headline),
                                          Text('$sexoStr • $raza', overflow: TextOverflow.ellipsis, style: IosTheme.footnote),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              IosBadge(
                                label: isSynced ? 'Sync' : 'Pendiente',
                                color: isSynced ? IosTheme.systemGreen : IosTheme.systemOrange,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildHeaderKpi(String label, String value) {
    return Column(
      children: [
        Text(label, style: IosTheme.caption),
        const SizedBox(height: 2),
        Text(value, style: IosTheme.headline.copyWith(color: const Color(0xFF065F46), fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildLogisticsCard({
    required String title,
    required String count,
    required String sub,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: IosTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: IosTheme.footnote.copyWith(fontWeight: FontWeight.bold, color: const Color(0xFF1E293B)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(count, style: IosTheme.title3.copyWith(color: color, fontWeight: FontWeight.w900)),
          Text(sub, style: IosTheme.caption, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
