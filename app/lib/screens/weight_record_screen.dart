import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:uuid/uuid.dart';
import '../data/local_database.dart';
import '../theme/ios_theme.dart';

class WeightRecordScreen extends StatefulWidget {
  final String? initialAnimalId;
  const WeightRecordScreen({super.key, this.initialAnimalId});

  @override
  State<WeightRecordScreen> createState() => _WeightRecordScreenState();
}

class _WeightRecordScreenState extends State<WeightRecordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pesoController = TextEditingController();
  final _perimetroController = TextEditingController(text: '175');
  final _observacionesController = TextEditingController();
  final _uuid = const Uuid();

  List<Map<String, dynamic>> _animales = [];
  Map<String, dynamic>? _selectedAnimal;
  Map<String, dynamic>? _ultimoPesaje;

  int _modoPesaje = 0; // 0 = Báscula Digital / Manual, 1 = Cinta Torácica (Crevat)
  String _metodoPesaje = 'Báscula Digital';
  final DateTime _fechaPesaje = DateTime.now();
  bool _isLoading = true;
  bool _isSaving = false;

  double? _gdpCalculado; // Ganancia Media Diaria (Kg/día)
  int? _diasTranscurridos;
  int? _edadDias;
  double? _pesoAjustado205; // Peso proyectado al destete a 205 días
  double _perimetroCm = 175.0;

  @override
  void initState() {
    super.initState();
    _loadCatalogs();
  }

  @override
  void dispose() {
    _pesoController.dispose();
    _perimetroController.dispose();
    _observacionesController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogs() async {
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      final fincaId = finca['id'] as String;
      final animalesList = await LocalDatabase.instance.getAnimalesConRaza(fincaId);
      setState(() {
        _animales = animalesList;
        if (widget.initialAnimalId != null) {
          try {
            _selectedAnimal = _animales.firstWhere((a) => a['id'] == widget.initialAnimalId);
            _fetchUltimoPesaje(_selectedAnimal!['id']);
          } catch (_) {}
        }
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchUltimoPesaje(String animalId) async {
    final ultimo = await LocalDatabase.instance.getUltimoPesaje(animalId);
    setState(() {
      _ultimoPesaje = ultimo;
      _calcularGdp();
    });
  }

  void _calcularGdp() {
    final nuevoPeso = double.tryParse(_pesoController.text.replaceAll(',', '.'));
    
    // 1. Cálculo de GDP respecto al último pesaje
    if (_ultimoPesaje != null && nuevoPeso != null && nuevoPeso > 0) {
      final pesoAnterior = (_ultimoPesaje!['peso_kg'] as num).toDouble();
      final fechaAnterior = DateTime.tryParse(_ultimoPesaje!['fecha_pesaje'] ?? '') ?? _fechaPesaje;
      final dias = _fechaPesaje.difference(fechaAnterior).inDays;

      if (dias > 0) {
        final gdp = (nuevoPeso - pesoAnterior) / dias;
        _diasTranscurridos = dias;
        _gdpCalculado = double.parse(gdp.toStringAsFixed(2));
      } else {
        _diasTranscurridos = 0;
        _gdpCalculado = null;
      }
    } else {
      _diasTranscurridos = null;
      _gdpCalculado = null;
    }

    // 2. Cálculo de Peso Ajustado al Destete a 205 Días
    _pesoAjustado205 = null;
    _edadDias = null;
    if (_selectedAnimal != null && nuevoPeso != null && nuevoPeso > 0) {
      final fNacStr = _selectedAnimal!['fecha_nacimiento']?.toString();
      if (fNacStr != null && fNacStr.isNotEmpty) {
        final fNac = DateTime.tryParse(fNacStr);
        if (fNac != null) {
          final edad = _fechaPesaje.difference(fNac).inDays;
          if (edad >= 60 && edad <= 365) {
            const pesoNacimiento = 32.0; // Promedio estándar zootécnico al nacer
            if (nuevoPeso > pesoNacimiento) {
              final p205 = ((nuevoPeso - pesoNacimiento) / edad) * 205 + pesoNacimiento;
              _pesoAjustado205 = double.parse(p205.toStringAsFixed(1));
              _edadDias = edad;
            }
          }
        }
      }
    }

    setState(() {});
  }

  void _actualizarPesoDesdeCinta(double pt) {
    if (pt >= 50) {
      // Fórmula zootécnica Crevat para ganado tropical: Peso = (PT^3) / 10800
      final peso = (pt * pt * pt) / 10800;
      _pesoController.text = peso.toStringAsFixed(1);
      _metodoPesaje = 'Cinta Pesadora Torácica (${pt.toInt()} cm)';
      _calcularGdp();
    }
  }

  Future<void> _guardarPesaje() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAnimal == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor selecciona un animal.'), backgroundColor: Colors.orange),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final pesoKg = double.parse(_pesoController.text.replaceAll(',', '.'));
      final ahora = DateTime.now();

      final pesajeData = {
        'id': _uuid.v4(),
        'animal_id': _selectedAnimal!['id'],
        'fecha_pesaje': _fechaPesaje.toIso8601String().substring(0, 10),
        'peso_kg': pesoKg,
        'metodo_pesaje': _metodoPesaje,
        'observaciones': _observacionesController.text.trim(),
        'created_at': ahora.toIso8601String(),
        'is_deleted': 0,
        'is_synced': 0,
      };

      await LocalDatabase.instance.insertPesaje(pesajeData);

      if (mounted) {
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Pesaje de $pesoKg Kg guardado con éxito.'),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar pesaje: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: IosTheme.systemGroupedBackground,
      appBar: AppBar(
        title: const Text('Control de Pesaje & GMD', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF16A34A),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF16A34A)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Selector de Modo (Báscula vs Cinta Biométrica)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.all(3),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _modoPesaje = 0;
                                  _metodoPesaje = 'Báscula Digital';
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: _modoPesaje == 0 ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: _modoPesaje == 0
                                      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 6, offset: const Offset(0, 2))]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(CupertinoIcons.speedometer, size: 16, color: _modoPesaje == 0 ? const Color(0xFF16A34A) : Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Báscula Directa',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: _modoPesaje == 0 ? const Color(0xFF16A34A) : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _modoPesaje = 1;
                                  _actualizarPesoDesdeCinta(_perimetroCm);
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: _modoPesaje == 1 ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: _modoPesaje == 1
                                      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 6, offset: const Offset(0, 2))]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.straighten, size: 16, color: _modoPesaje == 1 ? const Color(0xFF16A34A) : Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Cinta Torácica',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: _modoPesaje == 1 ? const Color(0xFF16A34A) : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Selector de Bovino
                    const Text('Bovino a Pesar (Arete)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    DropdownSearch<Map<String, dynamic>>(
                      items: _animales,
                      itemAsString: (a) => '${a['identificacion']} · ${a['raza_nombre'] ?? 'Bovino'}',
                      selectedItem: _selectedAnimal,
                      onChanged: (val) {
                        setState(() => _selectedAnimal = val);
                        if (val != null) _fetchUltimoPesaje(val['id']);
                      },
                      dropdownDecoratorProps: DropDownDecoratorProps(
                        dropdownSearchDecoration: InputDecoration(
                          hintText: 'Seleccionar arete...',
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                          prefixIcon: const Icon(CupertinoIcons.paw_solid, color: Color(0xFF16A34A), size: 18),
                        ),
                      ),
                      popupProps: const PopupProps.menu(showSearchBox: true),
                    ),
                    const SizedBox(height: 14),

                    // Historial del Último Pesaje si existe
                    if (_ultimoPesaje != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(CupertinoIcons.clock_fill, color: Colors.blue, size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Último Pesaje: ${_ultimoPesaje!['peso_kg']} kg (${_ultimoPesaje!['fecha_pesaje']})',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blue),
                                  ),
                                  Text('Método: ${_ultimoPesaje!['metodo_pesaje']}', style: const TextStyle(fontSize: 11, color: Colors.blueGrey)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // ── MODO CINTA TORÁCICA (Calculadora Crevat Integrada) ──
                    if (_modoPesaje == 1) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFF0FDF4), Color(0xFFDCFCE7)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.straighten, color: Color(0xFF166534), size: 18),
                                    SizedBox(width: 6),
                                    Text('Perímetro Torácico (PT)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF166534))),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFF86EFAC)),
                                  ),
                                  child: Text(
                                    '${_perimetroCm.toInt()} cm',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF166534)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Slider(
                              value: _perimetroCm,
                              min: 80,
                              max: 240,
                              divisions: 160,
                              activeColor: const Color(0xFF16A34A),
                              label: '${_perimetroCm.toInt()} cm',
                              onChanged: (val) {
                                setState(() {
                                  _perimetroCm = val;
                                  _actualizarPesoDesdeCinta(val);
                                });
                              },
                            ),
                            const Text(
                              'Mide el contorno del pecho justo detrás de las paletas / patas delanteras.',
                              style: TextStyle(fontSize: 11, color: Color(0xFF15803D)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Input de Peso Actual
                    const Text('Peso Actual Resultante (Kg)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _pesoController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => _calcularGdp(),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Ingresa el peso en Kg.';
                        final n = double.tryParse(val.replaceAll(',', '.'));
                        if (n == null || n <= 0) return 'Ingresa un peso mayor a 0.';
                        return null;
                      },
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF166534)),
                      decoration: InputDecoration(
                        hintText: '0.0',
                        suffixText: 'kg',
                        suffixStyle: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                        prefixIcon: const Icon(Icons.scale, color: Color(0xFF16A34A)),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // ── Botones Rápidos de Ajuste de Peso ────────
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (_ultimoPesaje != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 6.0),
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  final p = (_ultimoPesaje!['peso_kg'] as num).toDouble();
                                  _pesoController.text = p.toStringAsFixed(1);
                                  _calcularGdp();
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE0F2FE),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.3)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.bolt, size: 14, color: Color(0xFF0284C7)),
                                      const SizedBox(width: 3),
                                      Text('Repetir (${_ultimoPesaje!['peso_kg']} kg)',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ...[
                            {'lbl': '+5 kg', 'val': 5.0},
                            {'lbl': '+10 kg', 'val': 10.0},
                            {'lbl': '+25 kg', 'val': 25.0},
                            {'lbl': '-5 kg', 'val': -5.0},
                          ].map((btn) => Padding(
                            padding: const EdgeInsets.only(right: 6.0),
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                final cur = double.tryParse(_pesoController.text.replaceAll(',', '.')) ?? 0.0;
                                final next = (cur + (btn['val'] as double)).clamp(0.0, 1500.0);
                                _pesoController.text = next.toStringAsFixed(1);
                                _calcularGdp();
                              },
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: Text(
                                  btn['lbl'] as String,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF166534)),
                                ),
                              ),
                            ),
                          )),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Cálculo GDP (Ganancia Media Diaria)
                    if (_gdpCalculado != null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _gdpCalculado! >= 0.7
                              ? const Color(0xFFECFDF5)
                              : (_gdpCalculado! >= 0.3 ? const Color(0xFFFEF3C7) : const Color(0xFFFEE2E2)),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _gdpCalculado! >= 0.7
                                ? const Color(0xFFA7F3D0)
                                : (_gdpCalculado! >= 0.3 ? const Color(0xFFFDE68A) : const Color(0xFFFCA5A5)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _gdpCalculado! >= 0.7
                                  ? CupertinoIcons.arrow_up_right_circle_fill
                                  : (_gdpCalculado! >= 0.3 ? CupertinoIcons.equal_circle_fill : CupertinoIcons.arrow_down_right_circle_fill),
                              color: _gdpCalculado! >= 0.7
                                  ? const Color(0xFF16A34A)
                                  : (_gdpCalculado! >= 0.3 ? Colors.orange : Colors.red),
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Ganancia Diaria: ${_gdpCalculado! > 0 ? "+$_gdpCalculado" : "$_gdpCalculado"} kg/día',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13,
                                          color: _gdpCalculado! >= 0.7 ? const Color(0xFF166534) : Colors.brown,
                                        ),
                                      ),
                                      if (_diasTranscurridos != null && _diasTranscurridos! > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(alpha: 0.8),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            'en $_diasTranscurridos días',
                                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                                          ),
                                        ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      if (_gdpCalculado! < 0.3) ...[
                                        Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 12, color: Colors.red.shade800),
                                        const SizedBox(width: 4),
                                      ],
                                      Expanded(
                                        child: Text(
                                          _gdpCalculado! >= 0.7
                                              ? 'Excelente desarrollo corporal en pastoreo'
                                              : (_gdpCalculado! >= 0.3
                                                  ? 'Desarrollo moderado, revisar suplementación'
                                                  : 'Alerta: Pérdida o estancamiento de peso'),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: _gdpCalculado! < 0.3 ? FontWeight.bold : FontWeight.normal,
                                            color: _gdpCalculado! < 0.3 ? Colors.red.shade900 : Colors.grey.shade700,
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
                      const SizedBox(height: 14),
                    ],

                    // ── Proyección de Peso Ajustado al Destete (205 días) ──
                    if (_pesoAjustado205 != null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.workspace_premium, color: Color(0xFF16A34A), size: 26),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'PESO AJUSTADO AL DESTETE (205 DÍAS)',
                                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 10, color: Color(0xFF166534)),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                                        child: Text('Edad: $_edadDias d', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$_pesoAjustado205 Kg',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF166534)),
                                  ),
                                  const Text(
                                    'Proyección de eficiencia biológica materna al destete según fórmula zootécnica.',
                                    style: TextStyle(fontSize: 11, color: Colors.black54),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Observaciones
                    const Text('Observaciones / Lote', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _observacionesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Ej. Pesaje al destete, lote potrero #3...',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Botón Guardar
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _guardarPesaje,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          elevation: 2,
                        ),
                        icon: _isSaving
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.save),
                        label: Text(
                          _isSaving ? 'Guardando...' : 'Guardar Pesaje Oficial',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
