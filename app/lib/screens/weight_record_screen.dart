import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:uuid/uuid.dart';
import '../data/local_database.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';

class WeightRecordScreen extends StatefulWidget {
  final String? initialAnimalId;
  const WeightRecordScreen({super.key, this.initialAnimalId});

  @override
  State<WeightRecordScreen> createState() => _WeightRecordScreenState();
}

class _WeightRecordScreenState extends State<WeightRecordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pesoController = TextEditingController();
  final _observacionesController = TextEditingController();
  final _uuid = const Uuid();

  List<Map<String, dynamic>> _animales = [];
  Map<String, dynamic>? _selectedAnimal;
  Map<String, dynamic>? _ultimoPesaje;

  String _metodoPesaje = 'Báscula Digital';
  DateTime _fechaPesaje = DateTime.now();
  bool _isLoading = true;
  bool _isSaving = false;

  double? _gdpCalculado; // Ganancia Media Diaria (Kg/día)

  final List<String> _metodos = [
    'Báscula Digital',
    'Cinta Pesadora Torácica',
    'Estimación Visual'
  ];

  @override
  void initState() {
    super.initState();
    _loadCatalogs();
  }

  @override
  void dispose() {
    _pesoController.dispose();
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
    if (_ultimoPesaje != null && nuevoPeso != null && nuevoPeso > 0) {
      final pesoAnterior = (_ultimoPesaje!['peso_kg'] as num).toDouble();
      final fechaAnterior = DateTime.tryParse(_ultimoPesaje!['fecha_pesaje'] ?? '') ?? _fechaPesaje;
      final dias = _fechaPesaje.difference(fechaAnterior).inDays;

      if (dias > 0) {
        final gdp = (nuevoPeso - pesoAnterior) / dias;
        setState(() => _gdpCalculado = double.parse(gdp.toStringAsFixed(2)));
        return;
      }
    }
    setState(() => _gdpCalculado = null);
  }

  Future<void> _guardarPesaje() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAnimal == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor selecciona un animal.')),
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Control de pesaje registrado exitosamente.'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar pesaje: $e')),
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
        title: const Text('Control de Pesaje (GDP)', style: TextStyle(fontWeight: FontWeight.bold)),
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
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Banner Guiado
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: const BoxDecoration(
                              color: Color(0xFFDCFCE7),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(CupertinoIcons.speedometer, color: Color(0xFF16A34A), size: 24),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Control de Desarrollo y GDP', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF166534))),
                                SizedBox(height: 2),
                                Text('Registra el peso en Kg para evaluar la Ganancia Media Diaria de peso.', style: TextStyle(fontSize: 12, color: Color(0xFF15803D))),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Selector de Animal
                    const Text('Seleccionar Bovino (Arete)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    DropdownSearch<Map<String, dynamic>>(
                      items: _animales,
                      itemAsString: (a) => '${a['identificacion']} - ${a['raza_nombre'] ?? 'Criollo'}',
                      selectedItem: _selectedAnimal,
                      onChanged: (val) {
                        setState(() => _selectedAnimal = val);
                        if (val != null) _fetchUltimoPesaje(val['id']);
                      },
                      dropdownDecoratorProps: DropDownDecoratorProps(
                        dropdownSearchDecoration: InputDecoration(
                          hintText: 'Buscar arete...',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          prefixIcon: const Icon(CupertinoIcons.paw_solid, color: Colors.green),
                        ),
                      ),
                      popupProps: const PopupProps.menu(showSearchBox: true),
                    ),
                    const SizedBox(height: 16),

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
                            const Icon(CupertinoIcons.info_circle_fill, color: Colors.blue, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Último Pesaje: ${_ultimoPesaje!['peso_kg']} kg (${_ultimoPesaje!['fecha_pesaje']})',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blue),
                                  ),
                                  Text('Método: ${_ultimoPesaje!['metodo_pesaje']}', style: const TextStyle(fontSize: 11, color: Colors.blue)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Peso Actual en Kg
                    const Text('Peso Corporal Actual (Kg)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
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
                      decoration: InputDecoration(
                        hintText: 'Ej. 450.5',
                        suffixText: 'kg',
                        suffixStyle: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        prefixIcon: const Icon(CupertinoIcons.square_grid_2x2, color: Colors.green),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Método de Pesaje
                    const Text('Método de Medición', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _metodoPesaje,
                      items: _metodos.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _metodoPesaje = val);
                      },
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        prefixIcon: const Icon(Icons.fitness_center, color: Colors.green),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Cálculo GDP si está disponible
                    if (_gdpCalculado != null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _gdpCalculado! >= 0.8
                              ? const Color(0xFFECFDF5)
                              : (_gdpCalculado! >= 0.4 ? const Color(0xFFFEF3C7) : const Color(0xFFFEE2E2)),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _gdpCalculado! >= 0.8
                                ? const Color(0xFFA7F3D0)
                                : (_gdpCalculado! >= 0.4 ? const Color(0xFFFDE68A) : const Color(0xFFFCA5A5)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _gdpCalculado! >= 0.8
                                  ? CupertinoIcons.arrow_up_right_circle_fill
                                  : (_gdpCalculado! >= 0.4 ? CupertinoIcons.minus_circle_fill : CupertinoIcons.arrow_down_right_circle_fill),
                              color: _gdpCalculado! >= 0.8 ? Colors.emerald : (_gdpCalculado! >= 0.4 ? Colors.amber : Colors.rose),
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Ganancia Media Diaria (GDP): ${_gdpCalculado! > 0 ? "+$_gdpCalculado" : "$_gdpCalculado"} kg/día',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                  Text(
                                    _gdpCalculado! >= 0.8
                                        ? '🟢 Desarrollo excelente. Nutrición adecuada.'
                                        : (_gdpCalculado! >= 0.4 ? '🟠 Desarrollo moderado.' : '🔴 Bajo incremento de peso.'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Observaciones
                    const Text('Observaciones', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _observacionesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Ej. Estado de condición corporal, dieta...',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Botón Guardar
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _guardarPesaje,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: _isSaving
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.save),
                        label: Text(_isSaving ? 'Guardando...' : 'Guardar Control de Peso', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
