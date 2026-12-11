import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:provider/provider.dart';
import '../data/local_database.dart';
import '../providers/auth_provider.dart';
import '../utils/id_generator.dart';
import 'qr_scanner_screen.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/notification_service.dart';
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
  DateTime _fechaDeteccion = DateTime.now();

  // Asistencia Inteligente Zootécnica
  double? _pesoAnimalKg;

  bool _isLoading = true;
  bool _isLoadingSintomas = false;
  bool _isSaving = false;
  bool _draftClosed = false;

  @override
  void initState() {
    super.initState();
    _observacionesController.addListener(_scheduleDraft);
    _dosisController.addListener(_scheduleDraft);
    _loadCatalogs();
  }

  @override
  void dispose() {
    if (!_draftClosed) {
      DraftStorageService.instance.cancelScheduled('health_record');
      final snapshot = _buildDraftData();
      if (snapshot != null) {
        DraftStorageService.instance.saveDraft('health_record', snapshot);
      }
    }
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
        // Si venimos con un animal preseleccionado desde su ficha, no sobrescribirlo con el borrador
        if (widget.initialAnimalId == null && draft['animal_id'] != null && _animales.isNotEmpty) {
          final match = _animales.firstWhere((a) => a['id'] == draft['animal_id'], orElse: () => {});
          if (match.isNotEmpty) {
            _selectedAnimal = match;
            _fetchAnimalHealthContext(match['id'] as String);
          }
        }
        if (draft['enfermedad_id'] != null && _enfermedades.isNotEmpty) {
          final match = _enfermedades.firstWhere((e) => e['id'] == draft['enfermedad_id'], orElse: () => {});
          if (match.isNotEmpty) {
            _selectedEnfermedad = match;
            _onEnfermedadSelected(match);
          }
        }
      });
      DraftStorageService.instance.cancelScheduled('health_record');
      if (mounted) {
        final savedAt = DateTime.tryParse(draft['saved_at']?.toString() ?? '');
        final horaStr = savedAt != null
            ? '${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}'
            : 'reciente';
        AppNotificationService.info(
          context,
          'Borrador restaurado ($horaStr)',
          subtitle: 'Se recuperó el diagnóstico médico en curso.',
        );
      }
    }
  }

  /// Referencia orientativa de retiro en carne (faena/venta) según principio activo o familia.
  int _estimarRetiroCarneDias(Map<String, dynamic> med) {
    final texto =
        '${med['nombre_comercial'] ?? ''} ${med['principio_activo'] ?? ''}'.toLowerCase();
    final retiroLeche = (med['dias_retiro_leche'] as num?)?.toInt() ?? 0;

    if (texto.contains('ivermectina') || texto.contains('doramectina')) return 35;
    if (texto.contains('oxitetraciclina') || texto.contains('terramicina')) return 28;
    if (texto.contains('penicilina') || texto.contains('estreptomicina')) return 21;
    if (texto.contains('albendazol') || texto.contains('fenbendazol') || texto.contains('levamisol')) return 14;
    if (texto.contains('enrofloxacina') || texto.contains('tilosina') || texto.contains('gentamicina')) return 21;
    if (texto.contains('flunixin') || texto.contains('ketoprofeno') || texto.contains('dipirona')) return 7;
    if (texto.contains('ceftiofur')) return 4;
    if (texto.contains('vitamina') || texto.contains('calcio') || texto.contains('suero') || texto.contains('hierro')) {
      return 0;
    }
    return retiroLeche > 0 ? (retiroLeche * 3).clamp(7, 28) : 0;
  }

  Future<void> _seleccionarFechaDeteccion() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaDeteccion,
      firstDate: now.subtract(const Duration(days: 90)),
      lastDate: now,
      locale: const Locale('es', 'ES'),
      helpText: 'Fecha del diagnóstico / aplicación',
    );
    if (picked != null) {
      setState(() => _fechaDeteccion = picked);
    }
  }

  Map<String, dynamic>? _buildDraftData() {
    if (!_isFormDirty()) return null;
    return {
      'animal_id': _selectedAnimal?['id'],
      'enfermedad_id': _selectedEnfermedad?['id'],
      'observaciones': _observacionesController.text,
      'dosis': _dosisController.text,
      'saved_at': DateTime.now().toIso8601String(),
    };
  }

  void _scheduleDraft() {
    if (_draftClosed) return;
    DraftStorageService.instance.scheduleSave('health_record', _buildDraftData);
  }

  Future<void> _saveCurrentDraft() async {
    final data = _buildDraftData();
    if (data == null) return;
    await DraftStorageService.instance.saveDraft('health_record', data);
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
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('health_record');
      await DraftStorageService.instance.clearDraft('health_record');
      return true;
    } else if (result == 'save') {
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('health_record');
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
    _scheduleDraft();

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
      final dosisVal = double.tryParse(_dosisController.text.replaceAll(',', '.').trim());
      if (dosisVal == null || dosisVal <= 0 || dosisVal > 250) {
        _showError('Ingresa una dosis válida (entre 0.5 y 250 ml) para el medicamento seleccionado');
        return;
      }
    }

    setState(() => _isSaving = true);
    final usuarioId = context.read<AuthProvider>().usuarioId ?? 'local_user';
    try {
      final registroId = IdGenerator.forRecord(usuarioId, 'registro_salud');
      final dosis = double.tryParse(_dosisController.text.replaceAll(',', '.').trim()) ?? 0.0;

      // Preparar lista de tratamientos
      final List<Map<String, dynamic>> tratamientos = [];
      if (_selectedMedicamento != null) {
        final medId = _selectedMedicamento!['id'] as String;
        tratamientos.add({
          'id': IdGenerator.forTratamiento(usuarioId, registroId, medId),
          'registro_salud_id': registroId,
          'medicamento_id': medId,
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
          'fecha_deteccion': _fechaDeteccion.toIso8601String(),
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

      await LocalDatabase.instance.actualizarEstadoSaludAnimal(
        _selectedAnimal!['id'] as String,
        tratamientos.isNotEmpty ? 3 : 2,
      );

      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('health_record');
      await DraftStorageService.instance.clearDraft('health_record');

      if (mounted) {
        AppNotificationService.success(
          context,
          'Registro médico guardado',
          subtitle: 'Actualizado para arete #${_selectedAnimal!['identificacion']}.',
        );
        if (context.canPop()) {
          context.pop();
        } else {
          _resetForm();
          _draftClosed = false;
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
      _pesoAnimalKg = null;
    });
  }

  void _showError(String msg) {
    AppNotificationService.error(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        final shouldLeave = await _confirmDiscardOrSaveDraft();
        if (shouldLeave && context.mounted) {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/dashboard');
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              final shouldLeave = await _confirmDiscardOrSaveDraft();
              if (shouldLeave && context.mounted) {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/dashboard');
                }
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
                if (!context.mounted) return;
                if (scannedTag != null && scannedTag.isNotEmpty && _animales.isNotEmpty) {
                  try {
                    final match = _animales.firstWhere(
                      (a) => QRScannerScreen.matchesAnimal(a, scannedTag),
                    );
                    setState(() => _selectedAnimal = match);
                    _fetchAnimalHealthContext(match['id'] as String);
                  } catch (_) {
                    AppNotificationService.warning(
                      context,
                      'Animal no encontrado',
                      subtitle: 'El código escaneado no pertenece a esta finca.',
                    );
                  }
                }
              },
            ),
          ],
        ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: IosTheme.primaryEmerald))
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
                                            prefixIcon: Icon(Icons.tag, color: IosTheme.primaryEmerald, size: 18),
                                          ),
                                        ),
                                        onChanged: (v) {
                                          setState(() => _selectedAnimal = v);
                                          if (v != null) {
                                            _fetchAnimalHealthContext(v['id'] as String);
                                          } else {
                                            setState(() => _pesoAnimalKg = null);
                                          }
                                          _scheduleDraft();
                                        },
                                        selectedItem: _selectedAnimal,
                                      ),
                                if (_pesoAnimalKg != null) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.scale, size: 14, color: IosTheme.primaryEmerald),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Último peso registrado: ${_pesoAnimalKg!.toStringAsFixed(1)} kg',
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.primaryEmerald),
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
                                      prefixIcon: Icon(CupertinoIcons.bandage_fill, color: IosTheme.primaryEmerald, size: 18),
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

                                // Fecha del diagnóstico / aplicación
                                _buildLabel('Fecha de detección / aplicación'),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    ActionChip(
                                      label: const Text('Hoy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                      onPressed: () => setState(() => _fechaDeteccion = DateTime.now()),
                                    ),
                                    const SizedBox(width: 6),
                                    ActionChip(
                                      label: const Text('Ayer', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                      onPressed: () => setState(
                                        () => _fechaDeteccion = DateTime.now().subtract(const Duration(days: 1)),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: _seleccionarFechaDeteccion,
                                        icon: const Icon(Icons.calendar_today, size: 15),
                                        label: Text(
                                          '${_fechaDeteccion.day.toString().padLeft(2, '0')}/${_fechaDeteccion.month.toString().padLeft(2, '0')}/${_fechaDeteccion.year}',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                // Medicamento (siempre muestra el catálogo completo; los sugeridos salen como accesos rápidos)
                                _buildLabel('Medicamento a aplicar (opcional)'),
                                if (_medicamentosSugeridos.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: _medicamentosSugeridos.map((med) {
                                      final isSel = _selectedMedicamento?['id'] == med['id'];
                                      return ChoiceChip(
                                        avatar: Icon(
                                          Icons.star_rounded,
                                          size: 16,
                                          color: isSel ? IosTheme.primaryEmerald : Colors.amber.shade700,
                                        ),
                                        label: Text(
                                          '${med['nombre_comercial']}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                          ),
                                        ),
                                        selected: isSel,
                                        onSelected: (_) {
                                          final match = _medicamentos.firstWhere(
                                            (m) => m['id'] == med['id'],
                                            orElse: () => med,
                                          );
                                          setState(() => _selectedMedicamento = match);
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                DropdownSearch<Map<String, dynamic>>(
                                  popupProps: const PopupProps.menu(
                                      showSearchBox: true),
                                  items: _medicamentos,
                                  itemAsString: (m) =>
                                      '${m['nombre_comercial']} (Retiro leche: ${m['dias_retiro_leche'] ?? 0}d)',
                                  dropdownDecoratorProps:
                                      const DropDownDecoratorProps(
                                    dropdownSearchDecoration: InputDecoration(
                                      hintText: 'Seleccione medicamento del catálogo...',
                                      prefixIcon: Icon(CupertinoIcons.shield_fill, color: IosTheme.primaryEmerald, size: 18),
                                    ),
                                  ),
                                  onChanged: (v) =>
                                      setState(() => _selectedMedicamento = v),
                                  selectedItem: _selectedMedicamento,
                                ),

                                // Alertas de retiro sanitario (leche y referencia en carne)
                                if (_selectedMedicamento != null) ...[
                                  Builder(
                                    builder: (context) {
                                      final diasLeche = (_selectedMedicamento!['dias_retiro_leche'] as num?)?.toInt() ?? 0;
                                      final diasCarne = _estimarRetiroCarneDias(_selectedMedicamento!);
                                      final fechaFinLeche = _fechaDeteccion.add(Duration(days: diasLeche));
                                      final fFinLecheStr =
                                          '${fechaFinLeche.day.toString().padLeft(2, '0')}/${fechaFinLeche.month.toString().padLeft(2, '0')}/${fechaFinLeche.year}';
                                      final fechaFinCarne = _fechaDeteccion.add(Duration(days: diasCarne));
                                      final fFinCarneStr =
                                          '${fechaFinCarne.day.toString().padLeft(2, '0')}/${fechaFinCarne.month.toString().padLeft(2, '0')}/${fechaFinCarne.year}';
                                      return Column(
                                        children: [
                                          if (diasLeche > 0)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 8),
                                              child: _buildWarning(
                                                'RETIRO EN LECHE: $diasLeche días. No mezclar en tanque ni vender hasta el $fFinLecheStr (inclusive).',
                                                color: Colors.red,
                                                icon: CupertinoIcons.slash_circle_fill,
                                              ),
                                            ),
                                          if (diasCarne > 0)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 6),
                                              child: _buildWarning(
                                                'RETIRO EN CARNE (Ref.): ~$diasCarne días antes de faena/rastro (hasta $fFinCarneStr). Verificar prospecto del fabricante.',
                                                color: Colors.deepOrange,
                                                icon: Icons.info_outline,
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
                                ],

                                const SizedBox(height: 16),

                                // Dosis
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(child: _buildLabel('Dosis aplicada (ml/cc)')),
                                    if (_pesoAnimalKg != null) ...[
                                      const SizedBox(width: 8),
                                      InkWell(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          // Sugerencia orientativa: 1 ml por cada 50 kg de peso vivo (clamped 1..60 ml)
                                          final dosisSugerida = (_pesoAnimalKg! / 50.0).clamp(1.0, 60.0);
                                          _dosisController.text = dosisSugerida.toStringAsFixed(1);
                                        },
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEEF4F9),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: IosTheme.systemBlue.withValues(alpha: 0.3)),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.bolt, size: 13, color: IosTheme.systemBlue),
                                              const SizedBox(width: 3),
                                              Text(
                                                'Ref. 1ml/50kg (${(_pesoAnimalKg! / 50.0).clamp(1.0, 60.0).toStringAsFixed(1)} ml)',
                                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.systemBlue),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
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
                                    prefixIcon: const Icon(Icons.straighten, color: IosTheme.primaryEmerald),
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
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(color: Colors.grey.shade300),
                                            ),
                                            child: Text(
                                              '${d.toInt()} ml',
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.primaryEmerald),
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
                              backgroundColor: IosTheme.primaryEmerald,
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
        currentIndex: 3,
        onTap: (index) async {
          if (index == 3) return;
          final shouldLeave = await _confirmDiscardOrSaveDraft();
          if (shouldLeave && context.mounted) {
            BottomNavBar.handleTabTap(context, index, 3);
          }
        },
      ),
    ),
  );
  }

  Widget _buildEnfermeriaRetiroView() {
    final animalesEnfermos = _animales.where((a) {
      final est = (a['estado'] as num?)?.toInt() ?? 1;
      return est == 2 || est == 3;
    }).toList();

    if (_animalesEnRetiro.isEmpty && animalesEnfermos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            children: [
              const Icon(CupertinoIcons.shield_fill, size: 54, color: IosTheme.primaryEmerald),
              const SizedBox(height: 14),
              const Text('Hato 100% Sano', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                'No hay vacas enfermas ni bajo período de retiro de medicamentos en este momento.',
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
        if (_animalesEnRetiro.isNotEmpty) ...[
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
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.red.shade100,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.medical_services_rounded, color: Colors.red, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Arete #${vaca['identificacion']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                  Text(vaca['enfermedad_nombre'] ?? 'Diagnóstico', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text('NO ORDEÑAR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      const Icon(CupertinoIcons.shield_fill, color: Colors.orange, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Medicamento: ${vaca['medicamento_nombre'] ?? 'Tratamiento'}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(CupertinoIcons.clock_fill, color: Colors.grey, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          vaca['fecha_fin_retiro'] != null
                              ? 'Retiro activo: restan ${vaca['dias_restantes'] ?? vaca['dias_retiro_leche']} día(s) · No mezclar hasta ${vaca['fecha_fin_retiro']}'
                              : 'Tiempo de Carencia: ${vaca['dias_retiro_leche']} días de retiro',
                          style: TextStyle(color: Colors.grey.shade800, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 12),
        ],
        if (animalesEnfermos.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'ANIMALES EN ENFERMERÍA / TRATAMIENTO (${animalesEnfermos.length})',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: Color(0xFF9A3412),
              ),
            ),
          ),
          ...animalesEnfermos.map((animal) {
            final est = (animal['estado'] as num?)?.toInt() ?? 2;
            final esTratamiento = est == 3;
            final badgeColor = esTratamiento ? const Color(0xFFD97706) : const Color(0xFFDC2626);
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: badgeColor.withValues(alpha: 0.4), width: 1.3),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.medical_services_outlined, color: badgeColor, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Arete #${animal['identificacion'] ?? 'S/N'}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            esTratamiento ? 'EN TRATAMIENTO' : 'ENFERMO',
                            style: TextStyle(
                              color: badgeColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: IosTheme.primaryEmerald,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () async {
                      final animalId = animal['id'] as String?;
                      if (animalId == null) return;
                      await LocalDatabase.instance.actualizarEstadoSaludAnimal(animalId, 1);
                      await _loadCatalogs();
                      if (mounted) {
                        AppNotificationService.success(
                          context,
                          'Alta médica registrada',
                          subtitle: 'Arete #${animal['identificacion'] ?? 'Animal'} marcado como sano.',
                        );
                      }
                    },
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('Dar Alta Médica', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            );
          }),
        ],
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
