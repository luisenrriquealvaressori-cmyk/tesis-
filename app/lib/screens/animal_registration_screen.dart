import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:provider/provider.dart';
import '../data/local_database.dart';
import '../providers/auth_provider.dart';
import '../utils/id_generator.dart';
import '../utils/zootecnia_helper.dart';
import '../widgets/animal_ficha_sheet.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/notification_service.dart';
import '../services/draft_storage_service.dart';
import '../theme/ios_theme.dart';
import 'qr_scanner_screen.dart';

class AnimalRegistrationScreen extends StatefulWidget {
  final Map<String, dynamic>? initialAnimal;
  const AnimalRegistrationScreen({super.key, this.initialAnimal});

  @override
  State<AnimalRegistrationScreen> createState() =>
      _AnimalRegistrationScreenState();
}

class _AnimalRegistrationScreenState extends State<AnimalRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identificacionController = TextEditingController();

  // Catálogos desde SQLite
  List<Map<String, dynamic>> _razas = [];
  List<Map<String, dynamic>> _hembras = [];
  List<Map<String, dynamic>> _machos = [];
  Map<String, dynamic>? _selectedRaza;
  Map<String, dynamic>? _selectedMadre;
  Map<String, dynamic>? _selectedPadre;

  // Sexo: 1=Hembra, 2=Macho (igual que la BD PostgreSQL / C# SexoAnimal)
  int _sexo = 1; // Hembra por defecto (producción láctea)

  DateTime? _fechaNacimiento;
  bool _isSaving = false;
  bool _isLoadingCatalogs = true;
  bool _draftClosed = false;
  int _currentStep = 0;

  bool get _isEditMode => widget.initialAnimal != null;

  @override
  void initState() {
    super.initState();
    _identificacionController.addListener(_scheduleDraft);
    _loadCatalogs();
  }

  @override
  void dispose() {
    if (!_isEditMode && !_draftClosed) {
      DraftStorageService.instance.cancelScheduled('animal_registration');
      final snapshot = _buildDraftData();
      if (snapshot != null) {
        DraftStorageService.instance.saveDraft('animal_registration', snapshot);
      }
    }
    _identificacionController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogs() async {
    final razas = await LocalDatabase.instance.getRazas();
    final finca = await LocalDatabase.instance.getFinca();
    List<Map<String, dynamic>> animales = [];
    if (finca != null) {
      animales =
          await LocalDatabase.instance.getAnimalesByFinca(finca['id'] as String);
    }
    final editingId = widget.initialAnimal?['id'] as String?;
    final otros = animales.where((a) => a['id'] != editingId).toList();
    final hembras = otros.where((a) => (a['sexo'] as int? ?? 1) == 1).toList();
    final machos = otros.where((a) => (a['sexo'] as int? ?? 1) == 2).toList();

    Map<String, dynamic>? initRaza;
    Map<String, dynamic>? initMadre;
    Map<String, dynamic>? initPadre;
    if (_isEditMode) {
      final initial = widget.initialAnimal!;
      _identificacionController.text =
          (initial['identificacion'] as String? ?? '').trim();
      _sexo = initial['sexo'] as int? ?? 1;
      _fechaNacimiento =
          DateTime.tryParse(initial['fecha_nacimiento'] as String? ?? '');
      final razaId = initial['raza_id'];
      if (razaId != null && razas.isNotEmpty) {
        final match =
            razas.firstWhere((r) => r['id'] == razaId, orElse: () => {});
        if (match.isNotEmpty) initRaza = match;
      }
      final madreId = initial['madre_id'];
      if (madreId != null && hembras.isNotEmpty) {
        final match =
            hembras.firstWhere((a) => a['id'] == madreId, orElse: () => {});
        if (match.isNotEmpty) initMadre = match;
      }
      final padreId = initial['padre_id'];
      if (padreId != null && machos.isNotEmpty) {
        final match =
            machos.firstWhere((a) => a['id'] == padreId, orElse: () => {});
        if (match.isNotEmpty) initPadre = match;
      }
    }

    if (!mounted) return;
    setState(() {
      _razas = razas;
      _hembras = hembras;
      _machos = machos;
      if (_isEditMode) {
        _selectedRaza = initRaza;
        _selectedMadre = initMadre;
        _selectedPadre = initPadre;
      }
      _isLoadingCatalogs = false;
    });

    if (!_isEditMode) {
      await _loadDraft();
    }
  }

  Future<void> _loadDraft() async {
    final draft = await DraftStorageService.instance.getDraft('animal_registration');
    if (draft != null) {
      setState(() {
        _identificacionController.text = draft['identificacion'] ?? '';
        _sexo = draft['sexo'] ?? 1;
        if (draft['fecha_nacimiento'] != null) {
          _fechaNacimiento = DateTime.tryParse(draft['fecha_nacimiento']);
        }
        if (draft['raza_id'] != null && _razas.isNotEmpty) {
          final match = _razas.firstWhere((r) => r['id'] == draft['raza_id'], orElse: () => {});
          if (match.isNotEmpty) _selectedRaza = match;
        }
      });
      DraftStorageService.instance.cancelScheduled('animal_registration');
      if (mounted) {
        final savedAt = DateTime.tryParse(draft['saved_at']?.toString() ?? '');
        final horaStr = savedAt != null
            ? '${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}'
            : 'reciente';
        AppNotificationService.info(
          context,
          'Borrador restaurado ($horaStr)',
          subtitle: 'Se han cargado los datos previamente ingresados.',
        );
      }
    }
  }

  /// Asistencia de Digitación: Sugiere el siguiente número de arete correlativo en la finca
  Future<void> _sugerirSiguienteArete() async {
    final finca = await LocalDatabase.instance.getFinca();
    if (finca == null) return;
    final animales = await LocalDatabase.instance.getAnimalesByFinca(finca['id'] as String);
    if (animales.isEmpty) {
      _identificacionController.text = '1001';
      setState(() {});
      _scheduleDraft();
      return;
    }

    int maxNum = 0;
    String prefix = '';
    final regExp = RegExp(r'^([A-Za-z\-_\s]*?)(\d+)$');

    for (final a in animales) {
      final tag = (a['identificacion'] as String? ?? '').trim();
      final match = regExp.firstMatch(tag);
      if (match != null) {
        final p = match.group(1) ?? '';
        final n = int.tryParse(match.group(2) ?? '') ?? 0;
        if (n > maxNum) {
          maxNum = n;
          prefix = p;
        }
      }
    }

    if (maxNum > 0) {
      final siguiente = '$prefix${maxNum + 1}';
      _identificacionController.text = siguiente;
      HapticFeedback.selectionClick();
      setState(() {});
      _scheduleDraft();
      if (mounted) {
        AppNotificationService.info(
          context,
          'Siguiente arete sugerido: $siguiente',
        );
      }
    } else {
      _identificacionController.text = '1001';
      setState(() {});
      _scheduleDraft();
    }
  }

  Map<String, dynamic>? _buildDraftData() {
    if (!_isFormDirty()) return null;
    return {
      'identificacion': _identificacionController.text,
      'sexo': _sexo,
      'raza_id': _selectedRaza?['id'],
      'fecha_nacimiento': _fechaNacimiento?.toIso8601String(),
      'saved_at': DateTime.now().toIso8601String(),
    };
  }

  void _scheduleDraft() {
    if (_isEditMode || _draftClosed) return;
    DraftStorageService.instance.scheduleSave('animal_registration', _buildDraftData);
  }

  Future<void> _saveCurrentDraft() async {
    final data = _buildDraftData();
    if (data == null) return;
    await DraftStorageService.instance.saveDraft('animal_registration', data);
  }

  bool _isFormDirty() {
    if (_isEditMode) return false;
    return _identificacionController.text.isNotEmpty || _selectedRaza != null || _fechaNacimiento != null;
  }

  Future<bool> _confirmDiscardOrSaveDraft() async {
    if (!_isFormDirty()) return true;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desea salir?'),
        content: const Text('Tiene cambios sin guardar en el formulario. ¿Qué desea hacer con su borrador?'),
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
      DraftStorageService.instance.cancelScheduled('animal_registration');
      await DraftStorageService.instance.clearDraft('animal_registration');
      return true;
    } else if (result == 'save') {
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('animal_registration');
      return true;
    }
    return false;
  }

  Future<void> _pickFechaNacimiento() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _fechaNacimiento ?? DateTime.now().subtract(const Duration(days: 365)),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      locale: const Locale('es', 'ES'),
      helpText: 'Selecciona fecha de nacimiento',
      cancelText: 'Cancelar',
      confirmText: 'Confirmar',
      fieldHintText: 'dd/mm/aaaa',
      fieldLabelText: 'Fecha de nacimiento (dd/mm/aaaa)',
      errorFormatText: 'Usa el formato dd/mm/aaaa (ej: 20/05/2022)',
      errorInvalidText: 'Fecha fuera del rango permitido (2000 - hoy)',
    );
    if (date != null) {
      setState(() => _fechaNacimiento = date);
      _scheduleDraft();
    }
  }

  Future<void> _ingresarFechaManual() async {
    final ctrl = TextEditingController(
      text: _fechaNacimiento != null
          ? '${_fechaNacimiento!.day.toString().padLeft(2, '0')}/${_fechaNacimiento!.month.toString().padLeft(2, '0')}/${_fechaNacimiento!.year}'
          : '',
    );
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Escribir Fecha de Nacimiento'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ingresa el día, mes y año en formato dd/mm/aaaa:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.datetime,
                decoration: InputDecoration(
                  hintText: 'Ej: 20/05/2022',
                  prefixIcon: const Icon(Icons.edit_calendar),
                  errorText: errorMsg,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final raw = ctrl.text.trim();
                final parts = raw.split(RegExp(r'[/\-\.]'));
                if (parts.length == 3) {
                  final d = int.tryParse(parts[0]);
                  final m = int.tryParse(parts[1]);
                  final y = int.tryParse(parts[2]);
                  if (d != null &&
                      m != null &&
                      y != null &&
                      y >= 2000 &&
                      y <= DateTime.now().year &&
                      m >= 1 &&
                      m <= 12 &&
                      d >= 1 &&
                      d <= 31) {
                    final parsed = DateTime(y, m, d);
                    if (parsed.month == m &&
                        parsed.day == d &&
                        !parsed.isAfter(DateTime.now())) {
                      setState(() => _fechaNacimiento = parsed);
                      _scheduleDraft();
                      Navigator.of(ctx).pop();
                      return;
                    }
                  }
                }
                setDialogState(() {
                  errorMsg = 'Formato inválido. Usa dd/mm/aaaa (ej: 20/05/2022)';
                });
              },
              child: const Text('Aceptar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveAnimal() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedRaza == null) {
      AppNotificationService.warning(context,
        'Selecciona una raza',
        subtitle: 'Elige la raza del animal antes de continuar',
      );
      return;
    }
    if (_fechaNacimiento == null) {
      AppNotificationService.warning(context,
        'Fecha de nacimiento requerida',
        subtitle: 'Selecciona la fecha de nacimiento del animal',
      );
      return;
    }

    final now = DateTime.now();
    if (_fechaNacimiento!.isAfter(now)) {
      AppNotificationService.warning(context, 'Fecha inválida', subtitle: 'La fecha de nacimiento no puede estar en el futuro.');
      return;
    }

    final ageInYears = now.difference(_fechaNacimiento!).inDays / 365.25;
    if (ageInYears > 30) {
      AppNotificationService.warning(context, 'Edad inválida', subtitle: 'El animal no puede tener más de 30 años.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      // Leer el usuarioId ANTES de cualquier await para evitar
      // el uso de BuildContext a través de gaps asíncronos.
      final usuarioId = context.read<AuthProvider>().usuarioId ?? 'local_user';

      // Obtener la finca del usuario
      final finca = await LocalDatabase.instance.getFinca();
      if (finca == null) {
        if (mounted) {
          AppNotificationService.error(context,
            'Finca no configurada',
            subtitle: 'Ve a Configuración y registra tu finca primero',
          );
        }
        return;
      }

      final tag = _identificacionController.text.trim().toUpperCase();
      final fincaId = _isEditMode
          ? (widget.initialAnimal!['finca_id'] as String? ?? finca['id'] as String)
          : finca['id'] as String;
      final animalesExistentes = await LocalDatabase.instance.getAnimalesByFinca(fincaId);
      final existe = animalesExistentes.any((a) =>
          a['id'] != widget.initialAnimal?['id'] &&
          (a['identificacion'] as String).toUpperCase() == tag);
      if (existe) {
        if (mounted) {
          AppNotificationService.warning(context,
            'Identificación duplicada',
            subtitle: 'Ya existe un animal registrado con el arete $tag en tu finca',
          );
        }
        setState(() => _isSaving = false);
        return;
      }

      // ID determinístico en alta nueva; en edición se conserva el existente
      final animalId = _isEditMode
          ? widget.initialAnimal!['id'] as String
          : IdGenerator.forAnimal(usuarioId, tag);
      await LocalDatabase.instance.insertAnimal({
        'id': animalId,
        'finca_id': fincaId,
        'raza_id': _selectedRaza!['id'],
        'identificacion': tag,
        'sexo': _sexo,
        'fecha_nacimiento': _fechaNacimiento!.toIso8601String(),
        'estado': _isEditMode ? (widget.initialAnimal!['estado'] ?? 1) : 1,
        'madre_id': _selectedMadre?['id'],
        'padre_id': _selectedPadre?['id'],
        'created_at': _isEditMode
            ? (widget.initialAnimal!['created_at'] ?? DateTime.now().toIso8601String())
            : DateTime.now().toIso8601String(),
        'is_deleted': 0,
        'is_synced': 0,
      });

      if (!_isEditMode) {
        _draftClosed = true;
        DraftStorageService.instance.cancelScheduled('animal_registration');
        await DraftStorageService.instance.clearDraft('animal_registration');
      }

      if (mounted) {
        AppNotificationService.success(context,
          _isEditMode ? 'Animal actualizado exitosamente' : 'Animal registrado exitosamente',
          subtitle: '$tag guardado en tu hato',
        );
        if (context.canPop()) {
          context.pop(true);
        } else {
          context.go('/ganado');
        }
      }
    } catch (e) {
      if (mounted) {
        AppNotificationService.error(context,
          'Error al guardar animal',
          subtitle: e.toString().length > 60 ? '${e.toString().substring(0, 60)}...' : e.toString(),
        );
      }
    } finally {
      setState(() => _isSaving = false);
    }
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
            context.go('/ganado');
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
                  context.go('/ganado');
                }
              }
            },
          ),
          title: Text(_isEditMode ? 'Editar Animal' : 'Registrar Animal',
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      body: _isLoadingCatalogs
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: Stepper(
                currentStep: _currentStep,
                controlsBuilder: (BuildContext context, ControlsDetails details) {
                  final isLastStep = _currentStep == 2;
                  return Padding(
                    padding: const EdgeInsets.only(top: 24.0),
                    child: Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _isSaving ? null : details.onStepContinue,
                            icon: _isSaving && isLastStep
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : Icon(isLastStep ? Icons.save : Icons.arrow_forward),
                            label: Text(isLastStep
                                ? (_isSaving ? 'Guardando...' : 'Guardar Animal')
                                : 'Continuar'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                          ),
                        ),
                        if (_currentStep > 0) ...[
                          const SizedBox(width: 16),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _isSaving ? null : details.onStepCancel,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                              ),
                              child: const Text('Atrás'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
                onStepContinue: () {
                  if (_currentStep == 0) {
                    // Validar paso 1
                    if (!_formKey.currentState!.validate() || _selectedRaza == null || _fechaNacimiento == null) {
                      AppNotificationService.warning(context, 'Faltan datos', subtitle: 'Completa todos los campos obligatorios.');
                      return;
                    }
                  }
                  if (_currentStep < 2) {
                    setState(() => _currentStep++);
                  } else {
                    if (!_isSaving) _saveAnimal();
                  }
                },
                onStepCancel: () {
                  if (_currentStep > 0) {
                    setState(() => _currentStep--);
                  } else if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/ganado');
                  }
                },
                steps: [
                  Step(
                    title: const Text('Datos Básicos'),
                    isActive: _currentStep >= 0,
                    state: _currentStep > 0 ? StepState.complete : StepState.indexed,
                    content: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(child: _buildLabel('Identificación / Arete *')),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: _sugerirSiguienteArete,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEF4F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: IosTheme.systemBlue.withValues(alpha: 0.3)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.bolt, size: 13, color: IosTheme.systemBlue),
                                    SizedBox(width: 3),
                                    Text('Sugerir siguiente',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.systemBlue)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _identificacionController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(hintText: 'Ej: B-4592', prefixIcon: Icon(Icons.tag)),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingresa la identificación' : null,
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Raza *'),
                        const SizedBox(height: 8),
                        DropdownSearch<Map<String, dynamic>>(
                          popupProps: PopupProps.menu(showSearchBox: true),
                          items: _razas,
                          itemAsString: (r) {
                            final label = ZootecniaHelper.propositoLabel(
                              r['proposito'],
                              short: true,
                            );
                            return '${r['nombre']} — ${label.isNotEmpty ? label : 'Doble'}';
                          },
                          dropdownDecoratorProps: const DropDownDecoratorProps(
                            dropdownSearchDecoration: InputDecoration(hintText: 'Seleccione raza...', prefixIcon: Icon(Icons.category)),
                          ),
                          onChanged: (v) {
                            setState(() => _selectedRaza = v);
                            _scheduleDraft();
                          },
                          selectedItem: _selectedRaza,
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Sexo *'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  setState(() => _sexo = 1);
                                  _scheduleDraft();
                                },
                                child: _buildSexoButton(
                                  icon: Icons.female,
                                  label: 'Hembra',
                                  isSelected: _sexo == 1,
                                  activeColor: Colors.pink.shade600,
                                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  setState(() => _sexo = 2);
                                  _scheduleDraft();
                                },
                                child: _buildSexoButton(
                                  icon: Icons.male,
                                  label: 'Macho',
                                  isSelected: _sexo == 2,
                                  activeColor: Colors.blue.shade700,
                                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(child: _buildLabel('Fecha de Nacimiento *')),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: _ingresarFechaManual,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6F2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: IosTheme.primaryEmerald.withValues(alpha: 0.3)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.keyboard_alt_outlined, size: 13, color: IosTheme.primaryEmerald),
                                    SizedBox(width: 4),
                                    Text('Escribir dd/mm/aaaa',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.primaryEmerald)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: _pickFechaNacimiento,
                          child: InputDecorator(
                            decoration: const InputDecoration(prefixIcon: Icon(Icons.calendar_today), suffixIcon: Icon(Icons.arrow_drop_down)),
                            child: Text(
                              _fechaNacimiento != null
                                  ? '${_fechaNacimiento!.day.toString().padLeft(2, '0')}/${_fechaNacimiento!.month.toString().padLeft(2, '0')}/${_fechaNacimiento!.year}'
                                  : 'Seleccionar fecha...',
                              style: _fechaNacimiento != null
                                  ? Theme.of(context).textTheme.bodyLarge
                                  : Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Madre (opcional)'),
                        const SizedBox(height: 8),
                        DropdownSearch<Map<String, dynamic>>(
                          popupProps: const PopupProps.menu(showSearchBox: true),
                          clearButtonProps: const ClearButtonProps(isVisible: true),
                          items: _hembras,
                          itemAsString: (a) => 'Arete #${a['identificacion']}',
                          dropdownDecoratorProps: const DropDownDecoratorProps(
                            dropdownSearchDecoration: InputDecoration(
                              hintText: 'Seleccionar madre...',
                              prefixIcon: Icon(Icons.female),
                            ),
                          ),
                          onChanged: (v) => setState(() => _selectedMadre = v),
                          selectedItem: _selectedMadre,
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Padre / Semental (opcional)'),
                        const SizedBox(height: 8),
                        DropdownSearch<Map<String, dynamic>>(
                          popupProps: const PopupProps.menu(showSearchBox: true),
                          clearButtonProps: const ClearButtonProps(isVisible: true),
                          items: _machos,
                          itemAsString: (a) => 'Arete #${a['identificacion']}',
                          dropdownDecoratorProps: const DropDownDecoratorProps(
                            dropdownSearchDecoration: InputDecoration(
                              hintText: 'Seleccionar padre...',
                              prefixIcon: Icon(Icons.male),
                            ),
                          ),
                          onChanged: (v) => setState(() => _selectedPadre = v),
                          selectedItem: _selectedPadre,
                        ),
                      ],
                    ),
                  ),
                  Step(
                    title: const Text('Indicadores'),
                    isActive: _currentStep >= 1,
                    state: _currentStep > 1 ? StepState.complete : StepState.indexed,
                    content: _fechaNacimiento == null
                        ? const Text('Selecciona la fecha de nacimiento en el paso anterior.', style: TextStyle(color: Colors.red))
                        : Builder(
                            builder: (context) {
                              final dias = DateTime.now().difference(_fechaNacimiento!).inDays;
                              final meses = (dias / 30.44).floor();
                              final anios = (meses / 12).toStringAsFixed(1);
                              String categoria = 'Ternero/a';
                              if (meses >= 24) {
                                categoria = _sexo == 2 ? 'Toro Reproductor' : 'Vaca Adulta';
                              } else if (meses >= 12) {
                                categoria = _sexo == 2 ? 'Novillo' : 'Vaquilla';
                              } else if (meses >= 6) {
                                categoria = 'Destaque';
                              }
                              final ugm = ZootecniaHelper.calcularUgm(
                                fechaNacimiento: _fechaNacimiento,
                                sexo: _sexo,
                              );
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Theme.of(context).colorScheme.primaryContainer),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.analytics, size: 18, color: Theme.of(context).colorScheme.primary),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Indicadores Zootécnicos Estimados',
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Theme.of(context).colorScheme.primary),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text('• Edad: $meses meses (~$anios años)'),
                                    Text('• Categoría: $categoria'),
                                    Text('• Equivalencia UGM: $ugm UGM'),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  Step(
                    title: const Text('Confirmación'),
                    isActive: _currentStep >= 2,
                    content: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.sync_problem, color: Colors.orange),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Guardado en el dispositivo.', style: TextStyle(fontWeight: FontWeight.bold)),
                                    Text('Se sincronizará con el servidor cuando haya conexión.'),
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
            ),
      ),
    );
  }

  Widget _buildSexoButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required Color activeColor,
    required BorderRadius borderRadius,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: isSelected ? activeColor : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: borderRadius,
        border: Border.all(
          color: isSelected ? activeColor : Theme.of(context).colorScheme.outlineVariant,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: isSelected ? Colors.white : Colors.grey.shade700),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey.shade800,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(text,
        style: Theme.of(context)
            .textTheme
            .bodyMedium
            ?.copyWith(fontWeight: FontWeight.bold));
  }
}

// =============================================================================
// GANADO SCREEN — Pantalla "Mi Ganado" con lista, filtros e historial médico
// =============================================================================

class GanadoScreen extends StatefulWidget {
  const GanadoScreen({super.key});

  @override
  State<GanadoScreen> createState() => _GanadoScreenState();
}

class _GanadoScreenState extends State<GanadoScreen> {
  List<Map<String, dynamic>> _animales = [];
  Map<String, Map<String, dynamic>> _retiroMap = {};
  Map<String, String> _gestacionMap = {};
  Map<String, double> _produccionMap = {};
  Map<String, double> _pesajesMap = {};
  
  bool _isLoading = true;
  String? _fincaId;
  String _filtroSexo = 'todos';
  String _filtroLote = 'todos'; // todos, ordeno, gestantes, retiro, secas, crias, toros
  String _searchQuery = '';
  final _searchController = TextEditingController();
  StreamSubscription<void>? _dbChangesSub;

  @override
  void initState() {
    super.initState();
    _dbChangesSub = LocalDatabase.instance.onDataChanged.listen((_) {
      if (mounted) _loadAnimales();
    });
    _loadAnimales();
  }

  @override
  void dispose() {
    _dbChangesSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAnimales() async {
    setState(() => _isLoading = true);
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      _fincaId = finca['id'] as String;
      final todos = await LocalDatabase.instance.getAnimalesConRaza(_fincaId!);
      
      // 1. Cargar retiros sanitarios activos (reutilizando regla zootécnica unificada)
      final retiros = await LocalDatabase.instance.getAnimalesEnRetiroLeche(_fincaId!);
      final Map<String, Map<String, dynamic>> retiroMap = {};
      for (final r in retiros) {
        final id = r['animal_id'] as String? ?? '';
        if (id.isEmpty) continue;
        final diasRestantes = (r['dias_restantes'] as num?)?.toInt() ?? 0;
        if (diasRestantes <= 0) continue;
        final finParsed = DateTime.tryParse(r['fecha_fin_retiro'] as String? ?? '');
        final fechaFinLabel = finParsed != null
            ? '${finParsed.day.toString().padLeft(2, '0')}/${finParsed.month.toString().padLeft(2, '0')}/${finParsed.year}'
            : (r['fecha_fin_retiro'] as String? ?? '');
        retiroMap[id] = {
          'dias_restantes': diasRestantes,
          'medicamento': r['medicamento_nombre'] ?? 'Tratamiento',
          'fecha_fin': fechaFinLabel,
        };
      }

      // 2. Cargar gestantes activas (solo si su último evento reproductivo sigue en gestación)
      final estadoRepro = await LocalDatabase.instance.getEstadoReproductivoFinca(_fincaId!);
      final Map<String, String> gestacionMap = {};
      for (final entry in estadoRepro.entries) {
        if (entry.value['en_gestacion'] == true) {
          gestacionMap[entry.key] = (entry.value['fecha_servicio_base'] as String?) ?? '';
        }
      }

      // 3. Cargar promedio diario real de leche (AM + PM sumados por día, últimos 14 días)
      final prodMap = await LocalDatabase.instance.getPromedioLecheDiarioPorFinca(
        _fincaId!,
        dias: 14,
      );

      // 4. Cargar últimos pesajes de la finca
      final pesajesMap = await LocalDatabase.instance.getUltimosPesajesFinca(_fincaId!);

      if (mounted) {
        setState(() {
          _animales = todos;
          _retiroMap = retiroMap;
          _gestacionMap = gestacionMap;
          _produccionMap = prodMap;
          _pesajesMap = pesajesMap;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _animalesFiltrados {
    var filtrados = _animales;
    final ahora = DateTime.now();

    // 1. Filtro por buscador (arete o raza)
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      filtrados = filtrados.where((a) {
        final arete = (a['identificacion'] as String? ?? '').toLowerCase();
        final raza = (a['raza_nombre'] as String? ?? '').toLowerCase();
        return arete.contains(q) || raza.contains(q);
      }).toList();
    }

    // 2. Filtro por sexo
    if (_filtroSexo == 'hembras') {
      filtrados = filtrados.where((a) => (a['sexo'] as int) == 1).toList();
    } else if (_filtroSexo == 'machos') {
      filtrados = filtrados.where((a) => (a['sexo'] as int) == 2).toList();
    }

    // 3. Filtro por lote zootécnico
    if (_filtroLote != 'todos') {
      filtrados = filtrados.where((a) {
        final id = a['id'] as String;
        final esHembra = (a['sexo'] as int) == 1;
        int meses = 0;
        try {
          final fn = DateTime.parse(a['fecha_nacimiento'] as String);
          meses = (ahora.year - fn.year) * 12 + (ahora.month - fn.month);
        } catch (_) {}

        if (_filtroLote == 'ordeno') {
          return esHembra && (_produccionMap.containsKey(id) || (meses >= 24 && !_retiroMap.containsKey(id)));
        }
        if (_filtroLote == 'gestantes') {
          return esHembra && _gestacionMap.containsKey(id);
        }
        if (_filtroLote == 'retiro') {
          return _retiroMap.containsKey(id);
        }
        if (_filtroLote == 'secas') {
          return esHembra && meses >= 24 && !_produccionMap.containsKey(id) && !_retiroMap.containsKey(id);
        }
        if (_filtroLote == 'crias') {
          return meses < 12;
        }
        if (_filtroLote == 'toros') {
          return !esHembra && meses >= 12;
        }
        return true;
      }).toList();
    }

    return filtrados;
  }

  String _calcularEdad(String fechaNacimientoStr) {
    try {
      final fn = DateTime.parse(fechaNacimientoStr);
      final ahora = DateTime.now();
      final meses = (ahora.year - fn.year) * 12 + (ahora.month - fn.month);
      if (meses < 12) return '$meses meses';
      final anios = meses ~/ 12;
      final mesesResto = meses % 12;
      if (mesesResto == 0) return '$anios año${anios > 1 ? 's' : ''}';
      return '$anios a. $mesesResto m.';
    } catch (_) {
      return 'N/A';
    }
  }

  String _propositoLabel(int proposito) {
    final lbl = ZootecniaHelper.propositoLabel(proposito);
    return lbl.isNotEmpty ? lbl : 'Doble Propósito';
  }

  IconData _propositoIcon(int proposito) {
    switch (proposito) {
      case 1:
        return CupertinoIcons.drop;
      case 2:
        return Icons.monitor_weight_outlined;
      default:
        return Icons.balance;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtrados = _animalesFiltrados;
    final totalHembras = _animales.where((a) => (a['sexo'] as int) == 1).length;
    final totalMachos = _animales.where((a) => (a['sexo'] as int) == 2).length;
    final totalOrdeno = _animales.where((a) => (a['sexo'] as int) == 1 && _produccionMap.containsKey(a['id'])).length;
    final totalRetiro = _retiroMap.length;
    final totalGestantes = _gestacionMap.length;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Mi Hato Ganadero', style: TextStyle(fontWeight: FontWeight.w900)),
        backgroundColor: Colors.white,
        foregroundColor: IosTheme.primaryEmerald,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(CupertinoIcons.qrcode_viewfinder, size: 24),
            tooltip: 'Escanear Arete QR',
            onPressed: () async {
              final result = await context.push('/qr_scanner');
              if (!context.mounted) return;
              if (result != null && result is String) {
                final animal = _animales.firstWhere(
                  (a) => QRScannerScreen.matchesAnimal(a, result),
                  orElse: () => <String, dynamic>{},
                );
                if (animal.isNotEmpty) {
                  _mostrarHistorial(animal);
                } else {
                  AppNotificationService.warning(
                    context,
                    'Animal no encontrado en el dispositivo',
                    subtitle: 'Verifica el arete o sincroniza tu hato.',
                  );
                }
              }
            },
          ),
          IconButton(
            icon: const Icon(CupertinoIcons.plus_circle_fill, size: 24),
            tooltip: 'Registrar Bovino',
            onPressed: () async {
              await context.push('/register_animal');
              _loadAnimales();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: IosTheme.primaryEmerald))
          : Column(
              children: [
                // ── Buscador + KPIs Compactos ──────────────────────
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    children: [
                      // Buscador Rápido
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) => setState(() => _searchQuery = val),
                          style: const TextStyle(fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Buscar por arete, chapa o raza...',
                            hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                            prefixIcon: const Icon(CupertinoIcons.search, size: 18, color: Colors.grey),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(CupertinoIcons.clear_circled_solid, size: 18, color: Colors.grey),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Resumen de Censo Zootécnico en Cápsula
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildStatItem('Total', '${_animales.length}', IosTheme.primaryEmerald),
                              Container(margin: const EdgeInsets.symmetric(horizontal: 10), width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                              _buildStatItem('Hembras', '$totalHembras', const Color(0xFFDB2777), icon: Icons.female),
                              Container(margin: const EdgeInsets.symmetric(horizontal: 10), width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                              _buildStatItem('Machos', '$totalMachos', const Color(0xFF2563EB), icon: Icons.male),
                              if (totalRetiro > 0) ...[
                                Container(margin: const EdgeInsets.symmetric(horizontal: 10), width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                                _buildStatItem('Retiro', '$totalRetiro', const Color(0xFFDC2626), icon: CupertinoIcons.exclamationmark_shield_fill),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Filtros Rápidos (Sexo & Lotes Zootécnicos) ─────
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      // Segmented Sexo
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            _buildSexFilterChip('Todos', 'todos'),
                            const SizedBox(width: 8),
                            _buildSexFilterChip('Hembras ($totalHembras)', 'hembras', icon: Icons.female),
                            const SizedBox(width: 8),
                            _buildSexFilterChip('Machos ($totalMachos)', 'machos', icon: Icons.male),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Lotes Zootécnicos Scrollables
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            _buildLotePill('Todos (${_animales.length})', 'todos'),
                            const SizedBox(width: 6),
                            _buildLotePill('En Ordeño ($totalOrdeno)', 'ordeno', icon: CupertinoIcons.drop_fill),
                            const SizedBox(width: 6),
                            _buildLotePill('Gestantes ($totalGestantes)', 'gestantes', icon: CupertinoIcons.heart_fill),
                            if (totalRetiro > 0) ...[
                              const SizedBox(width: 6),
                              _buildLotePill('En Retiro ($totalRetiro)', 'retiro', icon: CupertinoIcons.exclamationmark_shield_fill, isAlert: true),
                            ],
                            const SizedBox(width: 6),
                            _buildLotePill('Secas', 'secas', icon: Icons.pause_circle_outline),
                            const SizedBox(width: 6),
                            _buildLotePill('Terneros / Crías', 'crias', icon: Icons.trending_up_rounded),
                            if (_filtroSexo != 'hembras') ...[
                              const SizedBox(width: 6),
                              _buildLotePill('Sementales', 'toros', icon: Icons.shield_outlined),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1, color: Color(0xFFE2E8F0)),

                // ── Listado de Animales ─────────────────────────────
                Expanded(
                  child: filtrados.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _loadAnimales,
                          color: IosTheme.primaryEmerald,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                            itemCount: filtrados.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, i) => _buildAnimalCard(filtrados[i]),
                          ),
                        ),
                ),
              ],
            ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: 1,
        onTap: (index) => BottomNavBar.handleTabTap(context, index, 1),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color, {IconData? icon}) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          value,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _buildSexFilterChip(String label, String valor, {IconData? icon}) {
    final selected = _filtroSexo == valor;
    final activeColor = selected ? Colors.white : Colors.grey.shade700;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _filtroSexo = valor;
          _filtroLote = 'todos';
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected ? IosTheme.primaryEmerald : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: activeColor),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                    color: activeColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLotePill(String label, String valor, {IconData? icon, bool isAlert = false}) {
    final selected = _filtroLote == valor;
    final activeColor = isAlert ? const Color(0xFFDC2626) : IosTheme.primaryEmerald;
    final activeBg = isAlert ? const Color(0xFFFEE2E2) : const Color(0xFFEFF6F2);
    final iconColor = selected ? activeColor : (isAlert ? const Color(0xFFDC2626) : Colors.grey.shade600);

    return GestureDetector(
      onTap: () => setState(() => _filtroLote = valor),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? activeColor : const Color(0xFFE2E8F0),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: iconColor),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? activeColor : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnimalCard(Map<String, dynamic> animal) {
    final animalId = animal['id'] as String;
    final esMacho = (animal['sexo'] as int) == 2;
    final proposito = (animal['raza_proposito'] as int?) ?? 3;
    final synced = (animal['is_synced'] as int) == 1;

    // Estados zootécnicos dinámicos
    final isRetiro = _retiroMap.containsKey(animalId);
    final diasRetiro = _retiroMap[animalId]?['dias_restantes'] as int? ?? 0;
    final isGestante = _gestacionMap.containsKey(animalId);
    final promLitros = _produccionMap[animalId] ?? 0.0;
    final ultimoPeso = _pesajesMap[animalId];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isRetiro ? const Color(0xFFFCA5A5) : const Color(0xFFE2E8F0),
          width: isRetiro ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isRetiro ? Colors.red.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _mostrarHistorial(animal),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fila Superior: Arete Caravana + Semáforo de Estado
                Row(
                  children: [
                    // Arete Caravana
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF08A),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFEAB308), width: 1.2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sell, size: 12, color: Colors.amber.shade900),
                          const SizedBox(width: 4),
                          Text(
                            '#${animal['identificacion']}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: Color(0xFF78350F),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Status Pill Dinámico
                    if (isRetiro) ...[
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFF87171)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(CupertinoIcons.exclamationmark_shield_fill, size: 12, color: Color(0xFFDC2626)),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Retiro ($diasRetiro d)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else if (isGestante) ...[
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3E8FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFC084FC)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(CupertinoIcons.heart_fill, size: 12, color: Color(0xFF9333EA)),
                              SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Preñada',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF9333EA)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else if (promLitros > 0) ...[
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF4F9),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: IosTheme.systemBlue.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(CupertinoIcons.drop_fill, size: 12, color: IosTheme.systemBlue),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Ordeño · ${promLitros.toStringAsFixed(1)} L/d',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: IosTheme.systemBlue),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(width: 6),

                    if (!synced)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Local',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFFD97706),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 10),

                // Fila Central: Avatar + Datos Zootécnicos + Peso
                Row(
                  children: [
                    // Avatar Zootécnico
                    Hero(
                      tag: 'avatar_${animal['id']}',
                      child: Material(
                        color: Colors.transparent,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: esMacho ? const Color(0xFFEEF4F9) : const Color(0xFFFDF2F8),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: esMacho ? const Color(0xFFBFDBFE) : const Color(0xFFFBCFE8),
                              width: 1.5,
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              esMacho ? Icons.male : Icons.female,
                              size: 24,
                              color: esMacho ? const Color(0xFF2563EB) : const Color(0xFFDB2777),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Raza, Propósito, Edad y Peso
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${animal['raza_nombre'] ?? 'Sin raza definida'}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(_propositoIcon(proposito), size: 12, color: Colors.grey.shade600),
                                  const SizedBox(width: 3),
                                  Text(
                                    _propositoLabel(proposito),
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                              Text('•', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(CupertinoIcons.calendar, size: 12, color: Colors.grey.shade600),
                                  const SizedBox(width: 3),
                                  Text(
                                    _calcularEdad(animal['fecha_nacimiento'] as String),
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                              if (ultimoPeso != null) ...[
                                Text('•', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFFFDE68A), width: 0.8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.scale, size: 11, color: Color(0xFFB45309)),
                                      const SizedBox(width: 3),
                                      Text(
                                        '${ultimoPeso.toStringAsFixed(0)} kg',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFB45309),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),

                    Icon(CupertinoIcons.chevron_right, size: 16, color: Colors.grey.shade400),
                  ],
                ),

                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 8),

                // Acciones Rápidas con 1 Toque Directo
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildQuickActionButton(
                        icon: Icons.scale_outlined,
                        label: 'Pesar',
                        color: const Color(0xFFD97706),
                        bgColor: const Color(0xFFFEF3C7),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          context.push('/weight_record', extra: {'animalId': animalId}).then((_) => _loadAnimales());
                        },
                      ),
                      const SizedBox(width: 6),
                      _buildQuickActionButton(
                        icon: CupertinoIcons.bandage_fill,
                        label: 'Salud',
                        color: const Color(0xFFDC2626),
                        bgColor: const Color(0xFFFEE2E2),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          context.push('/health_record', extra: {'animalId': animalId}).then((_) => _loadAnimales());
                        },
                      ),
                      if (!esMacho) ...[
                        const SizedBox(width: 6),
                        _buildQuickActionButton(
                          icon: CupertinoIcons.heart_fill,
                          label: 'Reprod.',
                          color: const Color(0xFF7C3AED),
                          bgColor: const Color(0xFFF5F3FF),
                          onTap: () {
                            HapticFeedback.lightImpact();
                            context.push('/reproductive_record', extra: {'animalId': animalId}).then((_) => _loadAnimales());
                          },
                        ),
                      ],
                      const SizedBox(width: 6),
                      _buildQuickActionButton(
                        icon: CupertinoIcons.doc_text_search,
                        label: 'Ficha',
                        color: const Color(0xFF475569),
                        bgColor: const Color(0xFFF1F5F9),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          _mostrarHistorial(animal);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _mostrarHistorial(Map<String, dynamic> animal) async {
    await AnimalFichaSheet.show(
      context,
      animal: animal,
      onChanged: _loadAnimales,
    );
  }

  Widget _buildEmptyState() {
    if (_searchQuery.trim().isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(CupertinoIcons.search, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                'No se encontró "$_searchQuery"',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87),
              ),
              const SizedBox(height: 6),
              Text(
                'Verifica el número de arete o el nombre de la raza.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                icon: const Icon(CupertinoIcons.clear_circled, size: 16),
                label: const Text('Limpiar búsqueda'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: IosTheme.primaryEmerald,
                  side: const BorderSide(color: IosTheme.primaryEmerald),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.agriculture_outlined, size: 64, color: Color(0xFF94A3B8)),
            const SizedBox(height: 16),
            Text(
              _filtroSexo == 'hembras'
                  ? 'Sin hembras registradas'
                  : _filtroSexo == 'machos'
                      ? 'Sin machos registrados'
                      : 'Sin animales en esta categoría',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87),
            ),
            const SizedBox(height: 6),
            Text(
              'Registra un nuevo bovino con su arete oficial y raza.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () async {
                await context.push('/register_animal');
                _loadAnimales();
              },
              icon: const Icon(CupertinoIcons.plus_circle_fill, size: 18),
              label: const Text('Registrar Nuevo Animal', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: IosTheme.primaryEmerald,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

