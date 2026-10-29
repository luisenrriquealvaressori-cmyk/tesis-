import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:uuid/uuid.dart';
import '../data/local_database.dart';
import '../widgets/bottom_nav_bar.dart';
import '../services/draft_storage_service.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';

class HealthRecordScreen extends StatefulWidget {
  final String? initialAnimalId;
  const HealthRecordScreen({super.key, this.initialAnimalId});

  @override
  State<HealthRecordScreen> createState() => _HealthRecordScreenState();
}

class _HealthRecordScreenState extends State<HealthRecordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _observacionesController = TextEditingController();
  final _dosisController = TextEditingController();
  final _uuid = const Uuid();

  int _selectedSegment = 0; // 0 = Nuevo Diagnóstico, 1 = Retiro & Enfermería Activa
  List<Map<String, dynamic>> _animalesEnRetiro = [];

  // Catálogos desde SQLite
  List<Map<String, dynamic>> _animales = [];
  List<Map<String, dynamic>> _enfermedades = [];
  List<Map<String, dynamic>> _sintomasDisponibles = [];
  List<Map<String, dynamic>> _medicamentos = [];
  List<Map<String, dynamic>> _medicamentosSugeridos = [];

  // Selecciones
  Map<String, dynamic>? _selectedAnimal;
  Map<String, dynamic>? _selectedEnfermedad;
  Map<String, dynamic>? _selectedMedicamento;
  final Set<String> _sintomasSeleccionados = {};

  // Asistencia Inteligente Zootécnica
  double? _pesoAnimalKg;

  bool _isLoading = true;
  bool _isLoadingSintomas = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadCatalogs();
  }

  @override
  void dispose() {
    _observacionesController.dispose();
    _dosisController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogs() async {
    // Obtener la finca primero para filtrar animales
    final finca = await LocalDatabase.instance.getFinca();
    final enfermedades = await LocalDatabase.instance.getEnfermedades();
    final medicamentos = await LocalDatabase.instance.getMedicamentos();

    List<Map<String, dynamic>> animales = [];
    List<Map<String, dynamic>> enRetiro = [];
    if (finca != null) {
      animales = await LocalDatabase.instance
          .getAnimalesByFinca(finca['id'] as String);
      enRetiro = await LocalDatabase.instance
          .getAnimalesEnRetiroLeche(finca['id'] as String);
    }

    setState(() {
      _animales = animales;
      _enfermedades = enfermedades;
      _medicamentos = medicamentos;
      _animalesEnRetiro = enRetiro;
      
      if (widget.initialAnimalId != null) {
        try {
          _selectedAnimal = _animales.firstWhere((a) => a['id'] == widget.initialAnimalId);
          _fetchAnimalHealthContext(_selectedAnimal!['id'] as String);
        } catch (_) {
          _selectedAnimal = null;
        }
      }
      _isLoading = false;
    });
    await _loadDraft();
  }

  Future<void> _fetchAnimalHealthContext(String animalId) async {
    final pesaje = await LocalDatabase.instance.getUltimoPesaje(animalId);
    setState(() {
      _pesoAnimalKg = (pesaje?['peso_kg'] as num?)?.toDouble();
    });
  }

  Future<void> _loadDraft() async {
    final draft = await DraftStorageService.instance.getDraft('health_record');
    if (draft != null) {
      setState(() {
        _observacionesController.text = draft['observaciones'] ?? '';
        _dosisController.text = draft['dosis'] ?? '';
        if (draft['animal_id'] != null && _animales.isNotEmpty) {
          final match = _animales.firstWhere((a) => a['id'] == draft['animal_id'], orElse: () => {});
          if (match.isNotEmpty) _selectedAnimal = match;
        }
        if (draft['enfermedad_id'] != null && _enfermedades.isNotEmpty) {
          final match = _enfermedades.firstWhere((e) => e['id'] == draft['enfermedad_id'], orElse: () => {});
          if (match.isNotEmpty) {
            _selectedEnfermedad = match;
            _onEnfermedadSelected(match);
          }
        }
      });
    }
  }

  Future<void> _saveCurrentDraft() async {
    if (_selectedAnimal == null && _selectedEnfermedad == null && _observacionesController.text.isEmpty) return;
    await DraftStorageService.instance.saveDraft('health_record', {
      'animal_id': _selectedAnimal?['id'],
      'enfermedad_id': _selectedEnfermedad?['id'],
      'observaciones': _observacionesController.text,
      'dosis': _dosisController.text,
    });
  }

  bool _isFormDirty() {
    return _selectedAnimal != null || _selectedEnfermedad != null || _observacionesController.text.isNotEmpty || _dosisController.text.isNotEmpty;
  }

  Future<bool> _confirmDiscardOrSaveDraft() async {
    if (!_isFormDirty()) return true;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desea salir?'),
        content: const Text('Tiene un registro de salud en curso. ¿Qué desea hacer con su borrador?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('Descartar', style: TextStyle(color: Colors.red)),
          ),
          TextButton(
            onPressed: () async {
              await _saveCurrentDraft();
              if (ctx.mounted) Navigator.of(ctx).pop('save');
            },
            child: const Text('Guardar borrador'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('Continuar editando'),
          ),
        ],
      ),
    );

    if (result == 'discard') {
      await DraftStorageService.instance.clearDraft('health_record');
      return true;
    } else if (result == 'save') {
      return true;
    }
    return false;
  }

  Future<void> _onEnfermedadSelected(Map<String, dynamic>? enfermedad) async {
    setState(() {
      _selectedEnfermedad = enfermedad;
      _sintomasDisponibles = [];
      _sintomasSeleccionados.clear();
    });

    if (enfermedad != null) {
      setState(() => _isLoadingSintomas = true);
      final enfermedadId = enfermedad['id'] as String;
      final sintomas = await LocalDatabase.instance.getSintomasByEnfermedad(enfermedadId);
      final sugeridos = await LocalDatabase.instance.getMedicamentosSugeridos(enfermedadId);
      setState(() {
        _sintomasDisponibles = sintomas;
        _medicamentosSugeridos = sugeridos;
        _isLoadingSintomas = false;
      });
    }
  }

  Future<void> _saveRegistroSalud() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAnimal == null) {
      _showError('Selecciona un animal');
      return;
    }
    if (_selectedEnfermedad == null) {
      _showError('Selecciona una enfermedad/diagnóstico');
      return;
    }

    if (_selectedMedicamento != null) {
      final dosisVal = double.tryParse(_dosisController.text.trim());
      if (dosisVal == null || dosisVal <= 0) {
        _showError('Ingresa una dosis válida mayor a 0 para el medicamento seleccionado');
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final registroId = _uuid.v4();
      final dosis = double.tryParse(_dosisController.text) ?? 0.0;

      // Preparar lista de tratamientos
      final List<Map<String, dynamic>> tratamientos = [];
      if (_selectedMedicamento != null) {
        tratamientos.add({
          'id': _uuid.v4(),
          'registro_salud_id': registroId,
          'medicamento_id': _selectedMedicamento!['id'],
          'dosis_aplicada': dosis,
          'created_at': DateTime.now().toIso8601String(),
          'is_synced': 0,
        });
      }

      await LocalDatabase.instance.insertRegistroSalud(
        {
          'id': registroId,
          'animal_id': _selectedAnimal!['id'],
          'enfermedad_id': _selectedEnfermedad!['id'],
          'fecha_deteccion': DateTime.now().toIso8601String(),
          'observaciones': _observacionesController.text.trim().isEmpty
              ? null
              : _observacionesController.text.trim(),
          'created_at': DateTime.now().toIso8601String(),
          'is_deleted': 0,
          'is_synced': 0,
        },
        _sintomasSeleccionados.toList(),
        tratamientos,
      );

      await DraftStorageService.instance.clearDraft('health_record');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ Registro médico guardado para ${_selectedAnimal!['identificacion']}',
            ),
            backgroundColor: Colors.green,
          ),
        );
        if (context.canPop()) {
          context.pop();
        } else {
          _resetForm();
        }
      }
    } catch (e) {
      if (mounted) {
        _showError('Error al guardar: $e');
      }
    } finally {
      setState(() => _isSaving = false);
    }
  }

  void _resetForm() {
    setState(() {
      _selectedAnimal = null;
      _selectedEnfermedad = null;
      _selectedMedicamento = null;
      _sintomasDisponibles.clear();
      _sintomasSeleccionados.clear();
      _medicamentosSugeridos.clear();
      _dosisController.clear();
      _observacionesController.clear();
    });
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        final shouldLeave = await _confirmDiscardOrSaveDraft();
        if (shouldLeave && context.mounted) {
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              final shouldLeave = await _confirmDiscardOrSaveDraft();
              if (shouldLeave && context.mounted) {
                context.pop();
              }
            },
          ),
          title: const Text('Registro de Sanidad',
              style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              tooltip: 'Escanear arete',
              onPressed: () async {
                final scannedTag = await context.push<String>('/qr_scanner');
                if (scannedTag != null && scannedTag.isNotEmpty && _animales.isNotEmpty) {
                  try {
                    final match = _animales.firstWhere(
                      (a) => (a['identificacion'] as String? ?? '').toLowerCase() == scannedTag.toLowerCase(),
                    );
                    setState(() => _selectedAnimal = match);
                  } catch (_) {}
                }
              },
            ),
          ],
        ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF16A34A)))
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 96.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Selector de Pestaña iOS
                  IosSegmentedControl<int>(
                    groupValue: _selectedSegment,
                    children: {
                      0: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('Nuevo Chequeo',
                            style: IosTheme.callout.copyWith(fontWeight: FontWeight.bold)),
                      ),
                      1: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_animalesEnRetiro.isNotEmpty) ...[
                              Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 14, color: Colors.red.shade700),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              _animalesEnRetiro.isNotEmpty
                                  ? 'En Retiro (${_animalesEnRetiro.length})'
                                  : 'Enfermería (0)',
                              style: IosTheme.callout.copyWith(
                                fontWeight: FontWeight.bold,
                                color: _animalesEnRetiro.isNotEmpty ? Colors.red.shade700 : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    },
                    onValueChanged: (val) {
                      if (val != null) setState(() => _selectedSegment = val);
                    },
                  ),
                  const SizedBox(height: 16),

                  if (_selectedSegment == 0) ...[
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Animal
                                _buildLabel('Animal afectado *'),
                                const SizedBox(height: 8),
                                _animales.isEmpty
                                    ? _buildWarning(
                                        'No hay animales registrados. Registra un animal primero.')
                                    : DropdownSearch<Map<String, dynamic>>(
                                        popupProps: const PopupProps.menu(
                                          showSearchBox: true,
                                          searchFieldProps: TextFieldProps(
                                            decoration: InputDecoration(
                                              hintText: 'Buscar por arete...',
                                              prefixIcon: Icon(Icons.search),
                                            ),
                                          ),
                                        ),
                                        items: _animales,
                                        itemAsString: (a) =>
                                            '${a['identificacion']} — ${a['sexo'] == 2 ? 'Macho' : 'Hembra'}',
                                        dropdownDecoratorProps:
                                            const DropDownDecoratorProps(
                                          dropdownSearchDecoration: InputDecoration(
                                            hintText: 'Seleccione animal...',
                                            prefixIcon: Icon(CupertinoIcons.paw_solid, color: Color(0xFF16A34A), size: 18),
                                          ),
                                        ),
                                        onChanged: (v) {
                                          setState(() => _selectedAnimal = v);
                                          if (v != null) {
                                            _fetchAnimalHealthContext(v['id'] as String);
                                          } else {
                                            setState(() => _pesoAnimalKg = null);
                                          }
                                        },
                                        selectedItem: _selectedAnimal,
                                      ),
                                if (_pesoAnimalKg != null) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.scale, size: 14, color: Color(0xFF16A34A)),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Último peso registrado: ${_pesoAnimalKg!.toStringAsFixed(1)} kg',
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF166534)),
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 16),

                                // Enfermedad
                                _buildLabel('Enfermedad / Diagnóstico *'),
                                const SizedBox(height: 8),
                                DropdownSearch<Map<String, dynamic>>(
                                  popupProps: const PopupProps.menu(
                                      showSearchBox: true),
                                  items: _enfermedades,
                                  itemAsString: (e) {
                                    final obligatoria =
                                        (e['notificacion_obligatoria'] as int) == 1;
                                    return '${e['nombre']}${obligatoria ? ' (Notif. Obligatoria)' : ''}';
                                  },
                                  dropdownDecoratorProps:
                                      const DropDownDecoratorProps(
                                    dropdownSearchDecoration: InputDecoration(
                                      hintText: 'Seleccione diagnóstico...',
                                      prefixIcon: Icon(CupertinoIcons.bandage_fill, color: Color(0xFF16A34A), size: 18),
                                    ),
                                  ),
                                  onChanged: _onEnfermedadSelected,
                                  selectedItem: _selectedEnfermedad,
                                ),

                                // Advertencia enfermedad de notificación obligatoria
                                if (_selectedEnfermedad != null &&
                                    (_selectedEnfermedad!['notificacion_obligatoria']
                                            as int) ==
                                        1)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: _buildWarning(
                                      'Esta enfermedad es de NOTIFICACIÓN OBLIGATORIA. Reportar a las autoridades sanitarias.',
                                      color: Colors.red,
                                      icon: CupertinoIcons.exclamationmark_octagon_fill,
                                    ),
                                  ),

                                const SizedBox(height: 16),

                                // Síntomas dinámicos
                                _buildLabel('Síntomas observados'),
                                const SizedBox(height: 8),
                                if (_selectedEnfermedad == null)
                                  Text(
                                    'Selecciona una enfermedad para ver los síntomas asociados.',
                                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                  )
                                else if (_isLoadingSintomas)
                                  const Center(
                                      child: CircularProgressIndicator(strokeWidth: 2))
                                else if (_sintomasDisponibles.isEmpty)
                                  Text(
                                    'No hay síntomas catalogados para esta enfermedad.',
                                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                  )
                                else
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: _sintomasDisponibles.map((sintoma) {
                                      final id = sintoma['id'] as String;
                                      final isSelected =
                                          _sintomasSeleccionados.contains(id);
                                      return FilterChip(
                                        label: Text(sintoma['nombre'] as String),
                                        selected: isSelected,
                                        onSelected: (selected) {
                                          setState(() {
                                            if (selected) {
                                              _sintomasSeleccionados.add(id);
                                            } else {
                                              _sintomasSeleccionados.remove(id);
                                            }
                                          });
                                        },
                                      );
                                    }).toList(),
                                  ),
                                const SizedBox(height: 16),

                                // Medicamento
                                _buildLabel('Medicamento a aplicar (opcional)'),
                                const SizedBox(height: 8),
                                DropdownSearch<Map<String, dynamic>>(
                                  popupProps: const PopupProps.menu(
                                      showSearchBox: true),
                                  items: _medicamentosSugeridos.isNotEmpty
                                      ? _medicamentosSugeridos
                                      : _medicamentos,
                                  itemAsString: (m) =>
                                      '${m['nombre_comercial']} (Retiro: ${m['dias_retiro_leche'] ?? 0} días)',
                                  dropdownDecoratorProps:
                                      const DropDownDecoratorProps(
                                    dropdownSearchDecoration: InputDecoration(
                                      hintText: 'Seleccione medicamento...',
                                      prefixIcon: Icon(CupertinoIcons.shield_fill, color: Color(0xFF16A34A), size: 18),
                                    ),
                                  ),
                                  onChanged: (v) =>
                                      setState(() => _selectedMedicamento = v),
                                  selectedItem: _selectedMedicamento,
                                ),

                                // Alerta de retiro de leche
                                if (_selectedMedicamento != null &&
                                    (_selectedMedicamento!['dias_retiro_leche'] as int? ?? 0) > 0) ...[
                                  Builder(
                                    builder: (context) {
                                      final dias = _selectedMedicamento!['dias_retiro_leche'] as int;
                                      final fechaFin = DateTime.now().add(Duration(days: dias));
                                      final fFinStr = '${fechaFin.day.toString().padLeft(2, '0')}/${fechaFin.month.toString().padLeft(2, '0')}/${fechaFin.year}';
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: _buildWarning(
                                          'RETIRO DE LECHE: $dias días. No ordeñar esta leche para consumo ni venta. Fin del retiro sanitario: $fFinStr.',
                                          color: Colors.red,
                                          icon: CupertinoIcons.slash_circle_fill,
                                        ),
                                      );
                                    },
                                  ),
                                ],

                                const SizedBox(height: 16),

                                // Dosis
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    _buildLabel('Dosis aplicada (ml/cc)'),
                                    if (_pesoAnimalKg != null)
                                      InkWell(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          // Sugerencia estándar: 1 ml por cada 50 kg de peso vivo
                                          final dosisSugerida = (_pesoAnimalKg! / 50.0).clamp(1.0, 60.0);
                                          _dosisController.text = dosisSugerida.toStringAsFixed(1);
                                        },
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE0F2FE),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.3)),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.bolt, size: 13, color: Color(0xFF0284C7)),
                                              const SizedBox(width: 3),
                                              Text(
                                                'Sugerir (${(_pesoAnimalKg! / 50.0).toStringAsFixed(1)} ml)',
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _dosisController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: InputDecoration(
                                    hintText: '0.0',
                                    suffixText: 'ml',
                                    filled: true,
                                    fillColor: Colors.grey.shade50,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    prefixIcon: const Icon(Icons.straighten, color: Color(0xFF16A34A)),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                // Chips rápidos de volumen de dosis
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      ...[5.0, 10.0, 15.0, 20.0, 25.0].map((d) => Padding(
                                        padding: const EdgeInsets.only(right: 6.0),
                                        child: InkWell(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            _dosisController.text = d.toStringAsFixed(1);
                                          },
                                          borderRadius: BorderRadius.circular(8),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(color: Colors.grey.shade300),
                                            ),
                                            child: Text(
                                              '${d.toInt()} ml',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF166534)),
                                            ),
                                          ),
                                        ),
                                      )),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),

                                // Observaciones
                                _buildLabel('Observaciones (opcional)'),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _observacionesController,
                                  maxLines: 3,
                                  decoration: InputDecoration(
                                    hintText: 'Notas adicionales sobre el estado del animal...',
                                    filled: true,
                                    fillColor: Colors.grey.shade50,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          ElevatedButton.icon(
                            onPressed: _isSaving ? null : _saveRegistroSalud,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(CupertinoIcons.bandage_fill, color: Colors.white),
                            label: Text(_isSaving
                                ? 'Guardando...'
                                : 'Guardar Registro Médico'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(double.infinity, 54),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    _buildEnfermeriaRetiroView(),
                  ],
                ],
              ),
            ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: 2,
        onTap: (index) {
          if (index == 0) context.go('/dashboard');
          if (index == 1) context.go('/ganado');
        },
      ),
    ),
  );
  }

  Widget _buildEnfermeriaRetiroView() {
    if (_animalesEnRetiro.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            children: [
              const Icon(CupertinoIcons.shield_fill, size: 54, color: Color(0xFF16A34A)),
              const SizedBox(height: 14),
              const Text('Hato 100% Sano', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                'No hay vacas bajo período de retiro de medicamentos en este momento.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.red.shade200),
          ),
          child: const Row(
            children: [
              Icon(CupertinoIcons.exclamationmark_shield_fill, color: Colors.red, size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'ATENCIÓN: La leche de estos animales no debe mezclarse con el tanque general.',
                  style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ..._animalesEnRetiro.map((vaca) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.red.shade300, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.red.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.red.shade100,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(CupertinoIcons.paw_solid, color: Colors.red, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Arete #${vaca['identificacion']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            Text(vaca['enfermedad_nombre'] ?? 'Diagnóstico', style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text('NO ORDEÑAR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Icon(CupertinoIcons.shield_fill, color: Colors.orange, size: 16),
                    const SizedBox(width: 6),
                    Text('Medicamento: ${vaca['medicamento_nombre'] ?? 'Tratamiento'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(CupertinoIcons.clock_fill, color: Colors.grey, size: 16),
                    const SizedBox(width: 6),
                    Text('Tiempo de Carencia: ${vaca['dias_retiro_leche']} días de retiro', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
    );
  }

  Widget _buildWarning(String text, {Color color = Colors.orange, IconData? icon}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? CupertinoIcons.exclamationmark_triangle_fill, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
