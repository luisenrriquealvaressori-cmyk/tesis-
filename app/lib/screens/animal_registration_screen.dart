import 'package:flutter/material.dart';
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
      initialDate: DateTime.now().subtract(const Duration(days: 365)),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      locale: const Locale('es', 'NI'),
      helpText: 'Selecciona fecha de nacimiento',
      cancelText: 'Cancelar',
      confirmText: 'Confirmar',
    );
    if (date != null) setState(() => _fechaNacimiento = date);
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
                        _buildLabel('Identificación / Arete *'),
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
                            final label = proposito == 1 ? '🥛 Leche' : proposito == 2 ? '🥩 Carne' : '⚖️ Doble';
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
                                  label: 'Hembra ♀',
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
                                  label: 'Macho ♂',
                                  isSelected: _sexo == 2,
                                  activeColor: Colors.blue.shade700,
                                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Fecha de Nacimiento *'),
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
  bool _isLoading = true;
  String? _fincaId;
  String _filtroSexo = 'todos';
  String _filtroCategoria = 'todas';

  @override
  void initState() {
    super.initState();
    _loadAnimales();
  }

  Future<void> _loadAnimales() async {
    setState(() => _isLoading = true);
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      _fincaId = finca['id'] as String;
      final todos = await LocalDatabase.instance.getAnimalesConRaza(_fincaId!);
      setState(() {
        _animales = todos;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _animalesFiltrados {
    var filtrados = _animales;
    
    // Filtro por sexo
    if (_filtroSexo == 'hembras') {
      filtrados = filtrados.where((a) => (a['sexo'] as int) == 1).toList();
    } else if (_filtroSexo == 'machos') {
      filtrados = filtrados.where((a) => (a['sexo'] as int) == 2).toList();
    }

    // Filtro por categoría
    if (_filtroCategoria != 'todas') {
      filtrados = filtrados.where((a) {
        int meses = 0;
        try {
          final fn = DateTime.parse(a['fecha_nacimiento'] as String);
          final ahora = DateTime.now();
          meses = (ahora.year - fn.year) * 12 + (ahora.month - fn.month);
        } catch (_) {}
        
        final esHembra = (a['sexo'] as int) == 1;
        
        if (_filtroCategoria == 'terneros') return meses < 12;
        if (_filtroCategoria == 'novillas') return esHembra && meses >= 12 && meses < 24;
        if (_filtroCategoria == 'vacas') return esHembra && meses >= 24;
        if (_filtroCategoria == 'toros') return !esHembra && meses >= 12;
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
        return '🥛 Leche';
      case 2:
        return '🥩 Carne';
      default:
        return '⚖️ Doble';
    }
  }

  Color _propositoColor(int proposito) {
    switch (proposito) {
      case 1:
        return Colors.blue.shade50;
      case 2:
        return Colors.red.shade50;
      default:
        return Colors.orange.shade50;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtrados = _animalesFiltrados;
    final totalHembras = _animales.where((a) => (a['sexo'] as int) == 1).length;
    final totalMachos = _animales.where((a) => (a['sexo'] as int) == 2).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi Ganado', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Escanear QR',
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
            icon: const Icon(Icons.add),
            tooltip: 'Registrar animal',
            onPressed: () async {
              await context.push('/register_animal');
              _loadAnimales();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // ── Resumen de conteos ─────────────────────────────
                Container(
                  color: Theme.of(context).colorScheme.surface,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      _buildStat('${_animales.length}', 'Total'),
                      const SizedBox(width: 20),
                      _buildStat('$totalHembras', '♀ Hembras', color: Colors.pink),
                      const SizedBox(width: 20),
                      _buildStat('$totalMachos', '♂ Machos', color: Colors.blue),
                    ],
                  ),
                ),
                // ── Filtro sexo ────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      children: [
                        _buildFiltroChip('Todos', 'todos'),
                        _buildFiltroChip('♀ Hembras', 'hembras'),
                        _buildFiltroChip('♂ Machos', 'machos'),
                      ],
                    ),
                  ),
                ),
                // ── Filtro categoría ───────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: -8,
                      children: [
                        _buildCategoriaChip('Todas', 'todas'),
                        _buildCategoriaChip('Terneros (<1a)', 'terneros'),
                        if (_filtroSexo != 'machos') _buildCategoriaChip('Novillas', 'novillas'),
                        if (_filtroSexo != 'machos') _buildCategoriaChip('Vacas', 'vacas'),
                        if (_filtroSexo != 'hembras') _buildCategoriaChip('Toros', 'toros'),
                      ],
                    ),
                  ),
                ),
                // ── Lista de animales ──────────────────────────────
                Expanded(
                  child: filtrados.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _loadAnimales,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: filtrados.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, i) => _buildAnimalCard(filtrados[i]),
                          ),
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/register_animal');
          _loadAnimales();
        },
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Nuevo Animal',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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

  Widget _buildStat(String value, String label, {Color? color}) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: color ?? Theme.of(context).colorScheme.primary),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildFiltroChip(String label, String valor) {
    final selected = _filtroSexo == valor;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() {
        _filtroSexo = valor;
        _filtroCategoria = 'todas'; // Reset category when sex changes
      }),
      selectedColor: Theme.of(context).colorScheme.secondaryContainer,
    );
  }

  Widget _buildCategoriaChip(String label, String valor) {
    final selected = _filtroCategoria == valor;
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => setState(() => _filtroCategoria = valor),
      selectedColor: Theme.of(context).colorScheme.tertiaryContainer,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildAnimalCard(Map<String, dynamic> animal) {
    final esMacho = (animal['sexo'] as int) == 2;
    final proposito = (animal['raza_proposito'] as int?) ?? 3;
    final synced = (animal['is_synced'] as int) == 1;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _mostrarHistorial(animal),
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                      color: _propositoColor(proposito),
                      shape: BoxShape.circle,
                      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                    ),
                    child: Center(
                      child: Text(
                        esMacho ? '♂' : '♀',
                        style: TextStyle(
                            fontSize: 24,
                            color: esMacho ? Colors.blue.shade700 : Colors.pink.shade600),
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            animal['identificacion'] as String,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                        if (!synced)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade100,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('Sin sync',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.orange,
                                    fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${animal['raza_nombre'] ?? '—'}  ·  ${_propositoLabel(proposito)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '📅 ${_calcularEdad(animal['fecha_nacimiento'] as String)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _mostrarHistorial(Map<String, dynamic> animal) async {
    final animalId = animal['id'] as String;
    final historialSalud = await LocalDatabase.instance.getHistorialSaludAnimal(animalId);
    final historialReproductivo = await LocalDatabase.instance.getRegistrosReproductivosByAnimal(animalId);

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (_, controller) => Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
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
                          child: Text(
                            ((animal['sexo'] as int) == 2) ? '♂' : '♀',
                            style: TextStyle(
                                fontSize: 24,
                                color: ((animal['sexo'] as int) == 2) ? Colors.blue.shade700 : Colors.pink.shade600),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(animal['identificacion'] as String,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 18)),
                      Text(
                        '${animal['raza_nombre'] ?? '—'}  ·  ${_calcularEdad(animal['fecha_nacimiento'] as String)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant),
                      ),
                    ],
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.health_and_safety, color: Colors.redAccent),
                    tooltip: 'Reportar Sanidad',
                    onPressed: () {
                      context.pop(); // Cerrar modal
                      context.push('/health_record', extra: {'animalId': animal['id']});
                      _loadAnimales();
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.favorite, color: Colors.pink),
                    tooltip: 'Registrar Evento Reproductivo',
                    onPressed: () {
                      context.pop(); // Cerrar modal
                      context.push('/reproductive_record', extra: {'animalId': animal['id']});
                      _loadAnimales();
                    },
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const TabBar(
                      labelColor: Color(0xFF16A34A),
                      unselectedLabelColor: Colors.grey,
                      indicatorColor: Color(0xFF16A34A),
                      tabs: [
                        Tab(text: 'Salud', icon: Icon(Icons.health_and_safety)),
                        Tab(text: 'Reproducción', icon: Icon(Icons.favorite)),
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
                            Icon(Icons.health_and_safety_outlined,
                                size: 56, color: Colors.green),
                            SizedBox(height: 12),
                            Text('Sin registros médicos',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16)),
                            SizedBox(height: 6),
                            Text(
                              'Este animal no tiene eventos de salud registrados.',
                              textAlign: TextAlign.center,
                            ),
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
                        final obligatoria =
                            (h['notificacion_obligatoria'] as int?) == 1;
                        final fecha = h['fecha_deteccion'] as String;
                        final fechaFmt =
                            fecha.length >= 10 ? fecha.substring(0, 10) : fecha;
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: obligatoria
                                ? Colors.red.shade50
                                : Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: obligatoria
                                  ? Colors.red.shade200
                                  : Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.circle,
                                      size: 10,
                                      color: obligatoria
                                          ? Colors.red
                                          : Theme.of(context)
                                              .colorScheme
                                              .primary),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      h['enfermedad_nombre'] as String,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  Text(fechaFmt,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall),
                                ],
                              ),
                              if (h['nombre_comercial'] != null) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(Icons.vaccines,
                                        size: 14, color: Colors.blueGrey),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        '${h['nombre_comercial']}'
                                        '${(h['dosis_aplicada'] as double? ?? 0) > 0 ? '  ·  ${h['dosis_aplicada']} ml' : ''}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (h['observaciones'] != null &&
                                  (h['observaciones'] as String).isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  h['observaciones'] as String,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant),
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
                                  Icon(Icons.favorite_border, size: 56, color: Colors.pink),
                                  SizedBox(height: 12),
                                  Text('Sin registros reproductivos',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                  SizedBox(height: 6),
                                  Text(
                                    'Este animal no tiene eventos reproductivos registrados.',
                                    textAlign: TextAlign.center,
                                  ),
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
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.pink.shade200),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.favorite, size: 16, color: Colors.pink),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            h['tipo_evento'] as String,
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        Text(fechaFmt, style: Theme.of(context).textTheme.labelSmall),
                                      ],
                                    ),
                                    if (h['observaciones'] != null && (h['observaciones'] as String).isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        h['observaciones'] as String,
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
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
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cruelty_free,
              size: 72,
              color: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant
                  .withValues(alpha: 0.4)),
          const SizedBox(height: 16),
          Text(
            _filtroSexo == 'hembras'
                ? 'Sin hembras registradas'
                : _filtroSexo == 'machos'
                    ? 'Sin machos registrados'
                    : 'Sin animales registrados',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () async {
              await context.push('/register_animal');
              _loadAnimales();
            },
            icon: const Icon(Icons.add),
            label: const Text('Registrar primer animal'),
          ),
        ],
      ),
    );
  }
}

