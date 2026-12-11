import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../data/local_database.dart';
import '../theme/ios_theme.dart';
import 'animal_qr_sheet.dart';
import 'notification_service.dart';

/// Hoja de ficha individual completa del animal (QR, Editar, Baja y 4 pestañas).
class AnimalFichaSheet {
  static Future<void> show(
    BuildContext context, {
    required Map<String, dynamic> animal,
    VoidCallback? onChanged,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AnimalFichaSheetWidget(
        initialAnimal: animal,
        onChanged: onChanged,
      ),
    );
  }
}

class _AnimalFichaSheetWidget extends StatefulWidget {
  final Map<String, dynamic> initialAnimal;
  final VoidCallback? onChanged;

  const _AnimalFichaSheetWidget({
    required this.initialAnimal,
    this.onChanged,
  });

  @override
  State<_AnimalFichaSheetWidget> createState() =>
      _AnimalFichaSheetWidgetState();
}

class _AnimalFichaSheetWidgetState extends State<_AnimalFichaSheetWidget> {
  late Map<String, dynamic> _animal;
  String? _fincaNombre;
  bool _isLoading = true;

  List<Map<String, dynamic>> _producciones = [];
  List<Map<String, dynamic>> _pesajes = [];
  List<Map<String, dynamic>> _saludAgrupada = [];
  List<Map<String, dynamic>> _repro = [];

  Map<String, dynamic>? _madre;
  Map<String, dynamic>? _padre;
  List<Map<String, dynamic>> _hijos = [];

  @override
  void initState() {
    super.initState();
    _animal = Map<String, dynamic>.from(widget.initialAnimal);
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final animalId = _animal['id'] as String;
    final finca = await LocalDatabase.instance.getFinca();
    final gen = await LocalDatabase.instance.getGenealogiaAnimal(animalId);
    final prod = await LocalDatabase.instance.getProduccionByAnimal(animalId);
    final pes = await LocalDatabase.instance.getPesajesByAnimal(animalId);
    final saludRaw =
        await LocalDatabase.instance.getHistorialSaludAnimal(animalId);
    final repro =
        await LocalDatabase.instance.getRegistrosReproductivosByAnimal(animalId);

    // Agrupar filas del JOIN de salud por id de registro_salud
    final Map<String, Map<String, dynamic>> groupedSalud = {};
    for (final row in saludRaw) {
      final id = row['id'] as String? ?? '';
      if (id.isEmpty) continue;
      final existing = groupedSalud.putIfAbsent(id, () {
        return {
          'id': id,
          'fecha_deteccion': row['fecha_deteccion'],
          'enfermedad_nombre': row['enfermedad_nombre'],
          'notificacion_obligatoria': row['notificacion_obligatoria'],
          'observaciones': row['observaciones'],
          'tratamientos': <Map<String, dynamic>>[],
        };
      });
      final medName = row['nombre_comercial'] as String?;
      if (medName != null && medName.isNotEmpty) {
        (existing['tratamientos'] as List<Map<String, dynamic>>).add({
          'nombre_comercial': medName,
          'dias_retiro_leche': row['dias_retiro_leche'] ?? 0,
          'dosis_aplicada': row['dosis_aplicada'],
        });
      }
    }

    if (!mounted) return;
    setState(() {
      _fincaNombre = finca?['nombre'] as String?;
      final freshAnimal = gen['animal'] as Map<String, dynamic>?;
      if (freshAnimal != null) {
        _animal = Map<String, dynamic>.from(freshAnimal);
      }
      _madre = gen['madre'] as Map<String, dynamic>?;
      _padre = gen['padre'] as Map<String, dynamic>?;
      _hijos = (gen['hijos'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      _producciones = prod;
      _pesajes = pes;
      _saludAgrupada = groupedSalud.values.toList();
      _repro = repro;
      _isLoading = false;
    });
  }

  String _formatDate(String? raw) {
    final dt = DateTime.tryParse(raw ?? '');
    if (dt == null) return 'Sin fecha';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  String _edadLabel(String? fechaNacStr) {
    final fn = DateTime.tryParse(fechaNacStr ?? '');
    if (fn == null) return 'Edad N/A';
    final now = DateTime.now();
    final meses = (now.year - fn.year) * 12 + (now.month - fn.month);
    if (meses < 0) return '0 meses';
    if (meses < 12) return '$meses meses';
    final anios = meses ~/ 12;
    final resto = meses % 12;
    return resto == 0 ? '$anios a.' : '$anios a. $resto m.';
  }

  Future<bool> _confirmAnular(String titulo, String detalle) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                titulo,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(detalle, style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            child: const Text('Sí, anular'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _confirmarBaja() async {
    const motivos = [
      'Venta',
      'Muerte',
      'Descarte productivo',
      'Consumo propio',
      'Error de captura',
      'Otro',
    ];
    String motivoSeleccionado = motivos.first;
    DateTime fechaBaja = DateTime.now();

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlgState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red, size: 24),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dar de baja bovino',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Arete #${_animal['identificacion']} se retirará del hato activo y la baja se sincronizará con la nube.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              const Text(
                'Motivo de baja',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: motivoSeleccionado,
                isExpanded: true,
                decoration: InputDecoration(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                items: motivos
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlgState(() => motivoSeleccionado = v);
                },
              ),
              const SizedBox(height: 12),
              const Text(
                'Fecha de baja',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: dlgCtx,
                    initialDate: fechaBaja,
                    firstDate: DateTime(2015),
                    lastDate: DateTime.now(),
                    locale: const Locale('es', 'ES'),
                  );
                  if (picked != null) {
                    setDlgState(() => fechaBaja = picked);
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade400),
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.calendar, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        '${fechaBaja.day.toString().padLeft(2, '0')}/${fechaBaja.month.toString().padLeft(2, '0')}/${fechaBaja.year}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dlgCtx).pop(false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dlgCtx).pop(true),
              child: const Text('Confirmar Baja'),
            ),
          ],
        ),
      ),
    );

    if (confirmar == true) {
      await LocalDatabase.instance.darBajaAnimal(
        _animal['id'] as String,
        motivoSeleccionado,
        fechaBaja.toIso8601String(),
      );
      widget.onChanged?.call();
      if (mounted) {
        Navigator.of(context).pop();
        AppNotificationService.info(
          context,
          'Animal dado de baja ($motivoSeleccionado)',
          subtitle:
              'Arete #${_animal['identificacion']} fue retirado del inventario activo.',
        );
      }
    }
  }

  Future<void> _darAltaMedica() async {
    await LocalDatabase.instance
        .actualizarEstadoSaludAnimal(_animal['id'] as String, 1);
    await _loadAllData();
    widget.onChanged?.call();
    if (mounted) {
      AppNotificationService.success(
        context,
        'Alta médica registrada',
        subtitle:
            'Arete #${_animal['identificacion']} volvió a estado Sano.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final esMacho = (_animal['sexo'] as int? ?? 1) == 2;
    final raza = (_animal['raza_nombre'] as String? ?? 'Mestizo').trim();
    final arete = (_animal['identificacion'] as String? ?? 'N/A').trim();
    final estado = _animal['estado'] as int? ?? 1;

    Color estadoColor;
    String estadoLabel;
    if (estado == 2) {
      estadoColor = IosTheme.systemRed;
      estadoLabel = 'Enfermo';
    } else if (estado == 3) {
      estadoColor = IosTheme.systemOrange;
      estadoLabel = 'En Tratamiento';
    } else {
      estadoColor = IosTheme.systemGreen;
      estadoLabel = 'Sano';
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.45,
      maxChildSize: 0.96,
      builder: (_, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: DefaultTabController(
          length: 4,
          child: NestedScrollView(
            controller: scrollController,
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    // Barra de arrastre
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),

                    // Encabezado
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: (esMacho ? Colors.blue : Colors.pink)
                                      .withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  esMacho ? Icons.male : Icons.female,
                                  color: esMacho
                                      ? Colors.blue.shade700
                                      : Colors.pink.shade600,
                                  size: 26,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Arete #$arete',
                                            style: IosTheme.title2.copyWith(
                                                fontWeight: FontWeight.w900),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: estadoColor
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            estadoLabel,
                                            style: TextStyle(
                                              color: estadoColor,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${esMacho ? 'Macho' : 'Hembra'} • $raza • ${_edadLabel(_animal['fecha_nacimiento'] as String?)}',
                                      style: IosTheme.footnote,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Acciones del encabezado: QR / Editar / Dar de Baja
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    AnimalQrSheet.show(
                                      context,
                                      animal: _animal,
                                      fincaNombre: _fincaNombre,
                                    );
                                  },
                                  icon: const Icon(CupertinoIcons.qrcode,
                                      size: 16),
                                  label: const Text('QR',
                                      style: TextStyle(fontSize: 12)),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    HapticFeedback.selectionClick();
                                    await context.push('/register_animal',
                                        extra: {'animal': _animal});
                                    await _loadAllData();
                                    widget.onChanged?.call();
                                  },
                                  icon: const Icon(CupertinoIcons.pencil,
                                      size: 16),
                                  label: const Text('Editar',
                                      style: TextStyle(fontSize: 12)),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _confirmarBaja,
                                  icon: const Icon(CupertinoIcons.trash,
                                      size: 16, color: Colors.red),
                                  label: const Text(
                                    'Baja',
                                    style: TextStyle(
                                        fontSize: 12, color: Colors.red),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    side: BorderSide(color: Colors.red.shade300),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                  ),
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
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverTabBarDelegate(
                  const TabBar(
                    isScrollable: false,
                    labelColor: IosTheme.primaryEmerald,
                    unselectedLabelColor: IosTheme.labelSecondary,
                    indicatorColor: IosTheme.primaryEmerald,
                    labelStyle:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    tabs: [
                      Tab(text: 'Leche'),
                      Tab(text: 'Pesajes'),
                      Tab(text: 'Salud'),
                      Tab(text: 'Reprod.'),
                    ],
                  ),
                ),
              ),
            ],
            body: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                        color: IosTheme.primaryEmerald),
                  )
                : TabBarView(
                    children: [
                      _buildLecheTab(),
                      _buildPesajesTab(),
                      _buildSaludTab(estado),
                      _buildReproGenTab(),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildLineChartCard(List<double> valuesDesc, Color lineColor, String unit) {
    final values = valuesDesc.reversed.toList();
    double minVal = values.first;
    double maxVal = values.first;
    for (final v in values) {
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }
    final pad = (maxVal - minVal) < 1 ? 2.0 : (maxVal - minVal) * 0.18;
    final spots = List<FlSpot>.generate(
      values.length,
      (i) => FlSpot(i.toDouble(), values[i]),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Tendencia reciente (${values.length} registros)',
                  style: IosTheme.footnote.copyWith(fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Último: ${values.last.toStringAsFixed(1)} $unit',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: lineColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 140,
            child: LineChart(
              LineChartData(
                minY: (minVal - pad).clamp(0.0, double.infinity),
                maxY: maxVal + pad,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: Colors.black.withValues(alpha: 0.06),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: const FlTitlesData(
                  rightTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: lineColor,
                    barWidth: 3,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: lineColor.withValues(alpha: 0.14),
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

  Widget _buildEmptyTab(IconData icon, String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 46, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLecheTab() {
    if (_producciones.isEmpty) {
      return _buildEmptyTab(
        CupertinoIcons.drop,
        'Sin registros de ordeño',
        'Los ordeños capturados para este animal aparecerán aquí.',
      );
    }

    final chartVals = _producciones
        .take(20)
        .map((p) => (p['volumen_litros'] as num?)?.toDouble() ?? 0.0)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (chartVals.length >= 2)
          _buildLineChartCard(chartVals, IosTheme.systemTeal, 'L'),
        ..._producciones.map((p) {
          final vol = (p['volumen_litros'] as num?)?.toDouble() ?? 0.0;
          final jornada = (p['jornada'] as int? ?? 1) == 1 ? 'AM' : 'PM';
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(CupertinoIcons.drop_fill,
                    color: IosTheme.systemTeal, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${vol.toStringAsFixed(1)} L • Jornada $jornada',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Text(
                        _formatDate(p['fecha'] as String?),
                        style: IosTheme.footnote,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Anular ordeño',
                  icon: const Icon(CupertinoIcons.trash,
                      color: Colors.red, size: 18),
                  onPressed: () async {
                    final ok = await _confirmAnular(
                      '¿Anular registro de ordeño?',
                      'Se anularán ${vol.toStringAsFixed(1)} L del ${_formatDate(p['fecha'] as String?)} ($jornada).',
                    );
                    if (ok) {
                      await LocalDatabase.instance
                          .anularProduccionLeche(p['id'] as String);
                      await _loadAllData();
                      widget.onChanged?.call();
                    }
                  },
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPesajesTab() {
    if (_pesajes.isEmpty) {
      return _buildEmptyTab(
        Icons.scale,
        'Sin pesajes registrados',
        'Registra el peso en la pantalla Pesaje para seguir la GMD.',
      );
    }

    String? gmdText;
    if (_pesajes.length >= 2) {
      final fNew = DateTime.tryParse(_pesajes.first['fecha_pesaje'] as String? ?? '');
      final fOld = DateTime.tryParse(_pesajes.last['fecha_pesaje'] as String? ?? '');
      final pNew = (_pesajes.first['peso_kg'] as num?)?.toDouble() ?? 0.0;
      final pOld = (_pesajes.last['peso_kg'] as num?)?.toDouble() ?? 0.0;
      if (fNew != null && fOld != null) {
        final days = fNew.difference(fOld).inDays;
        if (days > 0) {
          final gmd = (pNew - pOld) / days;
          final prefix = gmd >= 0 ? '+' : '';
          gmdText = '$prefix${gmd.toStringAsFixed(2)} kg/día (en $days d)';
        }
      }
    }

    final chartVals = _pesajes
        .take(20)
        .map((p) => (p['peso_kg'] as num?)?.toDouble() ?? 0.0)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (gmdText != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFCD34D)),
            ),
            child: Row(
              children: [
                const Icon(CupertinoIcons.graph_circle_fill,
                    color: Color(0xFFD97706), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Ganancia Media Diaria (GMD): $gmdText',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (chartVals.length >= 2)
          _buildLineChartCard(chartVals, IosTheme.systemOrange, 'kg'),
        ..._pesajes.map((p) {
          final peso = (p['peso_kg'] as num?)?.toDouble() ?? 0.0;
          final metodo = p['metodo_pesaje'] as String? ?? 'Báscula Digital';
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.scale, color: IosTheme.systemOrange, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${peso.toStringAsFixed(1)} kg • $metodo',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Text(
                        _formatDate(p['fecha_pesaje'] as String?),
                        style: IosTheme.footnote,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Anular pesaje',
                  icon: const Icon(CupertinoIcons.trash,
                      color: Colors.red, size: 18),
                  onPressed: () async {
                    final ok = await _confirmAnular(
                      '¿Anular pesaje?',
                      'Se anulará el pesaje de ${peso.toStringAsFixed(1)} kg del ${_formatDate(p['fecha_pesaje'] as String?)}.',
                    );
                    if (ok) {
                      await LocalDatabase.instance
                          .anularPesaje(p['id'] as String);
                      await _loadAllData();
                      widget.onChanged?.call();
                    }
                  },
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildSaludTab(int estadoAnimal) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (estadoAnimal == 2 || estadoAnimal == 3)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6F2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF6EE7B7)),
            ),
            child: Row(
              children: [
                const Icon(CupertinoIcons.checkmark_shield_fill,
                    color: IosTheme.primaryEmerald, size: 22),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Este animal figura actualmente bajo cuidado clínico.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _darAltaMedica,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: IosTheme.primaryEmerald,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                  ),
                  child: const Text('Dar Alta Médica',
                      style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
        if (_saludAgrupada.isEmpty)
          _buildEmptyTab(
            CupertinoIcons.bandage,
            'Sin historial clínico',
            'Los diagnósticos y tratamientos aparecerán aquí.',
          )
        else
          ..._saludAgrupada.map((s) {
            final tratamientos =
                (s['tratamientos'] as List<Map<String, dynamic>>? ?? const []);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(CupertinoIcons.bandage_fill,
                          color: IosTheme.systemRed, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s['enfermedad_nombre'] as String? ?? 'Diagnóstico',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                      Text(
                        _formatDate(s['fecha_deteccion'] as String?),
                        style: IosTheme.footnote,
                      ),
                      IconButton(
                        tooltip: 'Anular chequeo médico',
                        icon: const Icon(CupertinoIcons.trash,
                            color: Colors.red, size: 18),
                        onPressed: () async {
                          final ok = await _confirmAnular(
                            '¿Anular registro de salud?',
                            'Se anulará el diagnóstico "${s['enfermedad_nombre']}" del ${_formatDate(s['fecha_deteccion'] as String?)}.',
                          );
                          if (ok) {
                            await LocalDatabase.instance
                                .anularRegistroSalud(s['id'] as String);
                            await _loadAllData();
                            widget.onChanged?.call();
                          }
                        },
                      ),
                    ],
                  ),
                  if (tratamientos.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ...tratamientos.map((t) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            'Tratamiento: ${t['nombre_comercial']} (${t['dosis_aplicada']} ml • ${t['dias_retiro_leche']}d retiro)',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade800),
                          ),
                        )),
                  ],
                  if (s['observaciones'] != null &&
                      (s['observaciones'] as String).isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      s['observaciones'] as String,
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildReproGenTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // Sección de Genealogía
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(CupertinoIcons.tree,
                      color: IosTheme.primaryEmerald, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Genealogía Registrada',
                    style: IosTheme.callout.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Madre: ${_madre != null ? 'Arete #${_madre!['identificacion']}' : 'No registrada'}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                'Padre / Semental: ${_padre != null ? 'Arete #${_padre!['identificacion']}' : 'No registrado'}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                'Crías registradas (${_hijos.length}): ${_hijos.isEmpty ? 'Ninguna' : _hijos.map((h) => '#${h['identificacion']}').join(', ')}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),

        if (_repro.isEmpty)
          _buildEmptyTab(
            CupertinoIcons.heart,
            'Sin eventos reproductivos',
            'Los celos, inseminaciones, montas, preñeces y partos aparecerán aquí.',
          )
        else
          ..._repro.map((r) {
            final tipo = r['tipo_evento'] as String? ?? 'Evento';
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.heart_fill,
                      color: IosTheme.systemIndigo, size: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$tipo • ${_formatDate(r['fecha_evento'] as String?)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        if (r['observaciones'] != null &&
                            (r['observaciones'] as String).isNotEmpty)
                          Text(
                            r['observaciones'] as String,
                            style: IosTheme.footnote,
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Anular evento reproductivo',
                    icon: const Icon(CupertinoIcons.trash,
                        color: Colors.red, size: 18),
                    onPressed: () async {
                      final ok = await _confirmAnular(
                        '¿Anular evento reproductivo?',
                        'Se anulará el evento "$tipo" del ${_formatDate(r['fecha_evento'] as String?)}.',
                      );
                      if (ok) {
                        await LocalDatabase.instance
                            .anularRegistroReproductivo(r['id'] as String);
                        await _loadAllData();
                        widget.onChanged?.call();
                      }
                    },
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;
  const _SliverTabBarDelegate(this._tabBar);

  @override
  double get minExtent => _tabBar.preferredSize.height + 1;

  @override
  double get maxExtent => _tabBar.preferredSize.height + 1;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Colors.white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tabBar,
          const Divider(height: 1),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _SliverTabBarDelegate oldDelegate) {
    return oldDelegate._tabBar != _tabBar;
  }
}
