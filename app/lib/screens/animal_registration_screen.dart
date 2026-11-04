import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:provider/provider.dart';
import '../data/local_database.dart';
import '../providers/auth_provider.dart';
import '../utils/id_generator.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/notification_service.dart';
import '../services/draft_storage_service.dart';

class AnimalRegistrationScreen extends StatefulWidget {
  const AnimalRegistrationScreen({super.key});

  @override
  State<AnimalRegistrationScreen> createState() =>
      _AnimalRegistrationScreenState();
}

class _AnimalRegistrationScreenState extends State<AnimalRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identificacionController = TextEditingController();

  // Catálogos desde SQLite
  List<Map<String, dynamic>> _razas = [];
  Map<String, dynamic>? _selectedRaza;

  // Sexo: 1=Hembra, 2=Macho (igual que la BD PostgreSQL / C# SexoAnimal)
  int _sexo = 1; // Hembra por defecto (producción láctea)

  DateTime? _fechaNacimiento;
  bool _isSaving = false;
  bool _isLoadingCatalogs = true;
  int _currentStep = 0;

  @override
  void initState() {
    super.initState();
    _loadCatalogs();
  }

  @override
  void dispose() {
    _identificacionController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogs() async {
    final razas = await LocalDatabase.instance.getRazas();
    setState(() {
      _razas = razas;
      _isLoadingCatalogs = false;
    });
    await _loadDraft();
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
      if (mounted) {
        AppNotificationService.info(
          context,
          'Borrador restaurado',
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.bolt, color: Colors.amberAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('Siguiente arete sugerido: $siguiente')),
              ],
            ),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } else {
      _identificacionController.text = '1001';
      setState(() {});
    }
  }

  Future<void> _saveCurrentDraft() async {
    if (_identificacionController.text.isEmpty && _selectedRaza == null && _fechaNacimiento == null) return;
    await DraftStorageService.instance.saveDraft('animal_registration', {
      'identificacion': _identificacionController.text,
      'sexo': _sexo,
      'raza_id': _selectedRaza?['id'],
      'fecha_nacimiento': _fechaNacimiento?.toIso8601String(),
    });
  }

  bool _isFormDirty() {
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
      await DraftStorageService.instance.clearDraft('animal_registration');
      return true;
    } else if (result == 'save') {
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
    if (date != null) setState(() => _fechaNacimiento = date);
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
      final animalesExistentes = await LocalDatabase.instance.getAnimalesByFinca(finca['id'] as String);
      final existe = animalesExistentes.any((a) => (a['identificacion'] as String).toUpperCase() == tag);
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

      // ID determinístico: mismo usuario + misma identificación = mismo UUID
      final animalId = IdGenerator.forAnimal(
        usuarioId,
        tag,
      );
      await LocalDatabase.instance.insertAnimal({
        'id': animalId,
        'finca_id': finca['id'],
        'raza_id': _selectedRaza!['id'],
        'identificacion': tag,
        'sexo': _sexo,
        'fecha_nacimiento': _fechaNacimiento!.toIso8601String(),
        'created_at': DateTime.now().toIso8601String(),
        'is_deleted': 0,
        'is_synced': 0,
      });

      await DraftStorageService.instance.clearDraft('animal_registration');

      if (mounted) {
        AppNotificationService.success(context,
          'Animal registrado exitosamente',
          subtitle: '${_identificacionController.text.trim().toUpperCase()} guardado en tu hato',
        );
        context.pop();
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
          Navigator.of(context).pop();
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
          title: const Text('Registrar Animal',
              style: TextStyle(fontWeight: FontWeight.bold)),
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
                  } else {
                    context.pop();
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
                            _buildLabel('Identificación / Arete *'),
                            InkWell(
                              onTap: _sugerirSiguienteArete,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.3)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.bolt, size: 13, color: Color(0xFF0284C7)),
                                    SizedBox(width: 3),
                                    Text('Sugerir siguiente',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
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
                            final proposito = r['proposito'] as int;
                            final label = proposito == 1 ? 'Leche' : proposito == 2 ? 'Carne' : 'Doble';
                            return '${r['nombre']} — $label';
                          },
                          dropdownDecoratorProps: const DropDownDecoratorProps(
                            dropdownSearchDecoration: InputDecoration(hintText: 'Seleccione raza...', prefixIcon: Icon(Icons.category)),
                          ),
                          onChanged: (v) => setState(() => _selectedRaza = v),
                          selectedItem: _selectedRaza,
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Sexo *'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => setState(() => _sexo = 1),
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
                                onTap: () => setState(() => _sexo = 2),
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
                            _buildLabel('Fecha de Nacimiento *'),
                            InkWell(
                              onTap: _ingresarFechaManual,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF16A34A).withValues(alpha: 0.3)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.keyboard_alt_outlined, size: 13, color: Color(0xFF15803D)),
                                    SizedBox(width: 4),
                                    Text('Escribir dd/mm/aaaa',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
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
                              double ugm = 0.4;
                              if (meses >= 24) {
                                categoria = _sexo == 2 ? 'Toro Reproductor' : 'Vaca Adulta';
                                ugm = _sexo == 2 ? 1.2 : 1.0;
                              } else if (meses >= 12) {
                                categoria = _sexo == 2 ? 'Novillo' : 'Vaquilla';
                                ugm = 0.7;
                              } else if (meses >= 6) {
                                categoria = 'Destaque';
                                ugm = 0.4;
                              }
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

  @override
  void initState() {
    super.initState();
    _loadAnimales();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAnimales() async {
    setState(() => _isLoading = true);
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      _fincaId = finca['id'] as String;
      final todos = await LocalDatabase.instance.getAnimalesConRaza(_fincaId!);
      
      // 1. Cargar retiros sanitarios activos
      final retiros = await LocalDatabase.instance.getAnimalesEnRetiroLeche(_fincaId!);
      final Map<String, Map<String, dynamic>> retiroMap = {};
      final ahora = DateTime.now();
      for (final r in retiros) {
        final id = r['animal_id'] as String? ?? '';
        final diasRetiro = r['dias_retiro_leche'] as int? ?? 0;
        final fechaDet = DateTime.tryParse(r['fecha_deteccion'] as String? ?? '') ?? ahora;
        final finRetiro = fechaDet.add(Duration(days: diasRetiro));
        final diasRestantes = finRetiro.difference(ahora).inDays + 1;
        if (diasRestantes > 0) {
          retiroMap[id] = {
            'dias_restantes': diasRestantes,
            'medicamento': r['medicamento_nombre'] ?? 'Tratamiento',
          };
        }
      }

      // 2. Cargar gestantes
      final db = await LocalDatabase.instance.database;
      final gestantesRows = await db.rawQuery('''
        SELECT animal_id, MAX(fecha_evento) as fecha_evento
        FROM registros_reproductivos
        WHERE tipo_evento IN ('Preñez', 'Inseminación', 'Monta')
        GROUP BY animal_id
      ''');
      final Map<String, String> gestacionMap = {};
      for (final g in gestantesRows) {
        final aId = g['animal_id'] as String? ?? '';
        final f = g['fecha_evento'] as String? ?? '';
        if (aId.isNotEmpty) gestacionMap[aId] = f;
      }

      // 3. Cargar promedio de leche de últimos 7 días
      final prodRows = await db.rawQuery('''
        SELECT animal_id, AVG(volumen_litros) as prom_litros
        FROM produccion_leche
        WHERE is_deleted = 0
        GROUP BY animal_id
      ''');
      final Map<String, double> prodMap = {};
      for (final p in prodRows) {
        final aId = p['animal_id'] as String? ?? '';
        final prom = (p['prom_litros'] as num?)?.toDouble() ?? 0.0;
        if (aId.isNotEmpty) prodMap[aId] = prom;
      }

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
    switch (proposito) {
      case 1:
        return 'Leche';
      case 2:
        return 'Carne';
      default:
        return 'Doble Propósito';
    }
  }

  IconData _propositoIcon(int proposito) {
    switch (proposito) {
      case 1:
        return CupertinoIcons.drop;
      case 2:
        return Icons.restaurant;
      default:
        return Icons.balance;
    }
  }

  Color _propositoColor(int proposito) {
    switch (proposito) {
      case 1:
        return const Color(0xFFEFF6FF);
      case 2:
        return const Color(0xFFFEF2F2);
      default:
        return const Color(0xFFFFFBEB);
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
        foregroundColor: const Color(0xFF16A34A),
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
                  (a) => a['id'] == result || a['identificacion'] == result,
                  orElse: () => <String, dynamic>{},
                );
                if (animal.isNotEmpty) {
                  _mostrarHistorial(animal);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Animal no encontrado en el dispositivo')),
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
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF16A34A)))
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
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildStatItem('Total', '${_animales.length}', const Color(0xFF16A34A)),
                            Container(width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                            _buildStatItem('Hembras', '$totalHembras', const Color(0xFFDB2777), icon: Icons.female),
                            Container(width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                            _buildStatItem('Machos', '$totalMachos', const Color(0xFF2563EB), icon: Icons.male),
                            if (totalRetiro > 0) ...[
                              Container(width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                              _buildStatItem('Retiro', '$totalRetiro', const Color(0xFFDC2626), icon: CupertinoIcons.exclamationmark_shield_fill),
                            ],
                          ],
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
                            _buildLotePill('Secas', 'secas', icon: Icons.grass),
                            const SizedBox(width: 6),
                            _buildLotePill('Terneros / Crías', 'crias', icon: Icons.pets),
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
                          color: const Color(0xFF16A34A),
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
        onTap: (index) {
          if (index == 0) context.go('/dashboard');
          if (index == 2) context.go('/health_record');
        },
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
            color: selected ? const Color(0xFF16A34A) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: activeColor),
                const SizedBox(width: 3),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                  color: activeColor,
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
    final activeColor = isAlert ? const Color(0xFFDC2626) : const Color(0xFF16A34A);
    final activeBg = isAlert ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7);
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
                fontSize: 11,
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
                      Container(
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
                            Text(
                              'Retiro ($diasRetiro d)',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                            ),
                          ],
                        ),
                      ),
                    ] else if (isGestante) ...[
                      Container(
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
                            Text(
                              'Preñada',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF9333EA)),
                            ),
                          ],
                        ),
                      ),
                    ] else if (promLitros > 0) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF38BDF8)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(CupertinoIcons.drop_fill, size: 12, color: Color(0xFF0284C7)),
                            const SizedBox(width: 4),
                            Text(
                              'Ordeño · ${promLitros.toStringAsFixed(1)} L/d',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF0284C7)),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const Spacer(),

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
                            fontSize: 10,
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
                            color: esMacho ? const Color(0xFFEFF6FF) : const Color(0xFFFDF2F8),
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
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                              Text('•', style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(CupertinoIcons.calendar, size: 12, color: Colors.grey.shade600),
                                  const SizedBox(width: 3),
                                  Text(
                                    _calcularEdad(animal['fecha_nacimiento'] as String),
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                              if (ultimoPeso != null) ...[
                                Text('•', style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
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
                                          fontSize: 10.5,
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
                Row(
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
                    const Spacer(),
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
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.25), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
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
    final animalId = animal['id'] as String;
    final historialSalud = await LocalDatabase.instance.getHistorialSaludAnimal(animalId);
    final historialReproductivo = await LocalDatabase.instance.getRegistrosReproductivosByAnimal(animalId);
    final historialPesajes = await LocalDatabase.instance.getPesajesByAnimal(animalId);

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.94,
        builder: (_, controller) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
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

              // Encabezado del animal
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Row(
                  children: [
                    Hero(
                      tag: 'avatar_${animal['id']}',
                      child: Material(
                        color: Colors.transparent,
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: _propositoColor((animal['raza_proposito'] as int?) ?? 3),
                            shape: BoxShape.circle,
                            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                          ),
                          child: Center(
                            child: Icon(
                              ((animal['sexo'] as int) == 2) ? Icons.male : Icons.female,
                              size: 28,
                              color: ((animal['sexo'] as int) == 2) ? Colors.blue.shade700 : Colors.pink.shade600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Arete #${animal['identificacion']}',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.black87),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${animal['raza_nombre'] ?? '—'}  ·  ${_calcularEdad(animal['fecha_nacimiento'] as String)}',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Acciones Rápidas para este animal específico
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          context.pop();
                          context.push('/health_record', extra: {'animalId': animal['id']});
                          _loadAnimales();
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFDC2626),
                          side: BorderSide(color: Colors.red.shade200),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(CupertinoIcons.bandage_fill, size: 15),
                        label: const Text('Salud', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          context.pop();
                          context.push('/reproductive_record', extra: {'animalId': animal['id']});
                          _loadAnimales();
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.indigo.shade600,
                          side: BorderSide(color: Colors.indigo.shade200),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(CupertinoIcons.heart_fill, size: 15),
                        label: const Text('Reprod.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          context.pop();
                          context.push('/weight_record', extra: {'animalId': animal['id']});
                          _loadAnimales();
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.amber.shade800,
                          side: BorderSide(color: Colors.amber.shade300),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.scale, size: 15),
                        label: const Text('Pesar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 8),
              const Divider(height: 1),

              // 3 Pestañas Zootécnicas
              Expanded(
                child: DefaultTabController(
                  length: 3,
                  child: Column(
                    children: [
                      TabBar(
                        labelColor: const Color(0xFF16A34A),
                        unselectedLabelColor: Colors.grey.shade600,
                        indicatorColor: const Color(0xFF16A34A),
                        indicatorWeight: 3,
                        tabs: [
                          Tab(text: 'Salud (${historialSalud.length})', icon: const Icon(CupertinoIcons.bandage_fill, size: 18)),
                          Tab(text: 'Reprod (${historialReproductivo.length})', icon: const Icon(CupertinoIcons.heart_fill, size: 18)),
                          Tab(text: 'Pesajes (${historialPesajes.length})', icon: const Icon(Icons.scale, size: 18)),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            // Tab 1: Salud
                            historialSalud.isEmpty
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(32),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(CupertinoIcons.shield_fill, size: 52, color: Color(0xFF16A34A)),
                                          SizedBox(height: 12),
                                          Text('Sin diagnósticos médicos',
                                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                          SizedBox(height: 6),
                                          Text('Este animal no tiene eventos de salud o tratamientos registrados.',
                                              textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    controller: controller,
                                    padding: const EdgeInsets.all(16),
                                    itemCount: historialSalud.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                                    itemBuilder: (_, i) {
                                      final h = historialSalud[i];
                                      final obligatoria = (h['notificacion_obligatoria'] as int?) == 1;
                                      final fecha = h['fecha_deteccion'] as String;
                                      final fechaFmt = fecha.length >= 10 ? fecha.substring(0, 10) : fecha;
                                      return Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: obligatoria ? Colors.red.shade50 : Colors.grey.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: obligatoria ? Colors.red.shade200 : Colors.grey.shade200,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(CupertinoIcons.circle_fill,
                                                    size: 10,
                                                    color: obligatoria ? Colors.red : const Color(0xFF16A34A)),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    h['enfermedad_nombre'] as String,
                                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                                  ),
                                                ),
                                                Text(fechaFmt, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                              ],
                                            ),
                                            if (h['nombre_comercial'] != null) ...[
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  const Icon(CupertinoIcons.bandage_fill, size: 13, color: Colors.blueGrey),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: Text(
                                                      '${h['nombre_comercial']}'
                                                      '${(h['dosis_aplicada'] as double? ?? 0) > 0 ? ' · ${h['dosis_aplicada']} ml' : ''}',
                                                      style: const TextStyle(fontSize: 12, color: Colors.black87),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                            if (h['observaciones'] != null && (h['observaciones'] as String).isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                h['observaciones'] as String,
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    },
                                  ),

                            // Tab 2: Reproducción
                            historialReproductivo.isEmpty
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(32),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(CupertinoIcons.heart_fill, size: 52, color: Colors.pinkAccent),
                                          SizedBox(height: 12),
                                          Text('Sin eventos reproductivos',
                                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                          SizedBox(height: 6),
                                          Text('Este animal no tiene eventos de celo, monta o parto registrados.',
                                              textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    controller: controller,
                                    padding: const EdgeInsets.all(16),
                                    itemCount: historialReproductivo.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                                    itemBuilder: (_, i) {
                                      final h = historialReproductivo[i];
                                      final fecha = h['fecha_evento'] as String;
                                      final fechaFmt = fecha.length >= 10 ? fecha.substring(0, 10) : fecha;
                                      return Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.pink.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: Colors.pink.shade200),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const Icon(CupertinoIcons.heart_fill, size: 14, color: Colors.pink),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    h['tipo_evento'] as String,
                                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                                  ),
                                                ),
                                                Text(fechaFmt, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                              ],
                                            ),
                                            if (h['observaciones'] != null && (h['observaciones'] as String).isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                h['observaciones'] as String,
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    },
                                  ),

                            // Tab 3: Pesajes y Ganancia Diaria
                            historialPesajes.isEmpty
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(32),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.scale, size: 52, color: Colors.amber),
                                          SizedBox(height: 12),
                                          Text('Sin pesajes registrados',
                                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                          SizedBox(height: 6),
                                          Text('Registra pesajes con báscula o cinta torácica para medir la ganancia diaria (GMD).',
                                              textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    controller: controller,
                                    padding: const EdgeInsets.all(16),
                                    itemCount: historialPesajes.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                                    itemBuilder: (_, i) {
                                      final p = historialPesajes[i];
                                      final fecha = p['fecha_pesaje'] as String? ?? '';
                                      final fechaFmt = fecha.length >= 10 ? fecha.substring(0, 10) : fecha;
                                      final peso = (p['peso_kg'] as num?)?.toDouble() ?? 0.0;
                                      final metodo = p['metodo_pesaje'] as String? ?? 'Báscula';

                                      return Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: Colors.amber.shade200),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: Colors.amber.shade200,
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: const Icon(Icons.scale, size: 18, color: Colors.black87),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${peso.toStringAsFixed(1)} kg',
                                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Colors.black87),
                                                  ),
                                                  Text(
                                                    metodo,
                                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Text(fechaFmt, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
                  foregroundColor: const Color(0xFF16A34A),
                  side: const BorderSide(color: Color(0xFF16A34A)),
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
            const Icon(CupertinoIcons.paw_solid, size: 64, color: Color(0xFF94A3B8)),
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
                backgroundColor: const Color(0xFF16A34A),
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

