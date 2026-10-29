import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../data/local_database.dart';
import '../widgets/bottom_nav_bar.dart';
import '../services/draft_storage_service.dart';
import 'package:shimmer/shimmer.dart';

class MilkingRegistrationScreen extends StatefulWidget {
  const MilkingRegistrationScreen({super.key});

  @override
  State<MilkingRegistrationScreen> createState() =>
      _MilkingRegistrationScreenState();
}

class _MilkingRegistrationScreenState
    extends State<MilkingRegistrationScreen> {
  // Jornada: 1=AM, 2=PM (detecta automáticamente según la hora del día: <12h -> AM, >=12h -> PM)
  int _jornada = DateTime.now().hour < 12 ? 1 : 2;
  bool _apoyoTernero = true; // Ajuste biológico tropical nicaragüense (+1.75 L)

  List<Map<String, dynamic>> _animales = [];
  // Set con IDs de animales en período de retiro de leche por medicamentos
  Set<String> _animalesEnRetiroIds = {};
  // Mapa con última producción registrada por animal (animal_id -> registro)
  Map<String, Map<String, dynamic>> _ultimasProducciones = {};
  
  // Map: animalId → TextEditingController para litros
  final Map<String, TextEditingController> _controllers = {};

  final TextEditingController _searchController = TextEditingController();
  String _filterTag = '';
  String _selectedFilterChip = 'Todas'; // 'Todas', 'Ordeño', 'Retiro'

  bool _isLoading = true;
  bool _isSaving = false;
  final _uuid = const Uuid();

  @override
  void initState() {
    super.initState();
    _loadAnimales();
  }

  @override
  void dispose() {
    _searchController.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _buildShimmerLoading() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 6,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Shimmer.fromColors(
          baseColor: Colors.grey.shade300,
          highlightColor: Colors.grey.shade100,
          child: Container(
            height: 90,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _loadAnimales() async {
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      final fincaId = finca['id'] as String;

      // Cargar vacas en retiro sanitario (tiempo de carencia de medicamentos)
      final retiroList = await LocalDatabase.instance.getAnimalesEnRetiroLeche(fincaId);
      final retiroIds = retiroList.map((r) => r['animal_id'] as String).toSet();

      // Cargar últimas producciones de la finca para pre-llenado y sugerencias inteligentes
      final ultimas = await LocalDatabase.instance.getUltimasProduccionesFinca(fincaId);

      // Solo hembras (sexo=1) pueden producir leche
      final todos = await LocalDatabase.instance.getAnimalesByFinca(fincaId);
      final hembras = todos.where((a) => (a['sexo'] as int) == 1 || a['sexo'] == 'Hembra').toList();

      // Crear un controller por cada animal hembra
      for (final animal in hembras) {
        final id = animal['id'] as String;
        _controllers[id] = TextEditingController();
      }

      setState(() {
        _animales = hembras;
        _animalesEnRetiroIds = retiroIds;
        _ultimasProducciones = ultimas;
        _isLoading = false;
      });
      await _loadDraft();
    } else {
      setState(() => _isLoading = false);
    }
  }

  /// Asistencia de Digitación: Pre-carga los últimos litrajes registrados para vacas en producción
  Future<void> _autoLlenarConUltimosRegistros() async {
    if (_ultimasProducciones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay registros de ordeño previos en esta finca para sugerir.'),
          backgroundColor: Colors.blueGrey,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.bolt, color: Color(0xFF0284C7)),
            SizedBox(width: 8),
            Text('Sugerir Último Ordeño'),
          ],
        ),
        content: const Text(
          '¿Deseas rellenar automáticamente cada vaca con su último litraje registrado?\n\n'
          'Luego podrás ajustar rápidamente solo las vacas que hayan variado hoy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Pre-cargar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      HapticFeedback.mediumImpact();
      int count = 0;
      _ultimasProducciones.forEach((animalId, reg) {
        if (_controllers.containsKey(animalId)) {
          final vol = (reg['volumen_litros'] as num?)?.toDouble() ?? 0.0;
          if (vol > 0) {
            _controllers[animalId]!.text = vol.toStringAsFixed(1);
            count++;
          }
        }
      });
      setState(() {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.bolt, color: Colors.amberAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('Se pre-cargó la producción de $count vacas.')),
              ],
            ),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    }
  }

  Future<void> _loadDraft() async {
    final draft = await DraftStorageService.instance.getDraft('milking_registration');
    if (draft != null) {
      final registros = draft['registros'] as Map<String, dynamic>?;
      if (registros != null) {
        registros.forEach((animalId, litros) {
          if (_controllers.containsKey(animalId)) {
            _controllers[animalId]!.text = litros.toString();
          }
        });
      }
      if (draft['jornada'] != null) {
        _jornada = draft['jornada'] as int;
      }
      if (draft['apoyo_ternero'] != null) {
        _apoyoTernero = draft['apoyo_ternero'] as bool;
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _saveCurrentDraft() async {
    final draftData = <String, String>{};
    for (final entry in _controllers.entries) {
      final text = entry.value.text.trim();
      if (text.isNotEmpty && (double.tryParse(text.replaceAll(',', '.')) ?? 0) > 0) {
        draftData[entry.key] = text;
      }
    }
    if (draftData.isEmpty) return;

    await DraftStorageService.instance.saveDraft('milking_registration', {
      'jornada': _jornada,
      'apoyo_ternero': _apoyoTernero,
      'registros': draftData,
      'saved_at': DateTime.now().toIso8601String(),
    });
  }

  bool _isFormDirty() {
    return _controllers.values.any((c) =>
        c.text.trim().isNotEmpty && (double.tryParse(c.text.replaceAll(',', '.')) ?? 0) > 0);
  }

  Future<bool> _confirmDiscardOrSaveDraft() async {
    if (!_isFormDirty()) return true;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desea salir del ordeño?'),
        content: const Text(
          'Tienes datos de ordeño ingresados. ¿Deseas guardar un borrador para continuar luego o descartar?',
        ),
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
            child: const Text('Continuar en ordeño'),
          ),
        ],
      ),
    );

    if (result == 'discard') {
      await DraftStorageService.instance.clearDraft('milking_registration');
      return true;
    }
    return result == 'save';
  }

  double _calcularTotalLitros() {
    double total = 0.0;
    for (final c in _controllers.values) {
      final v = double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0.0;
      total += v;
    }
    return total;
  }

  int _contarVacasConLitros() {
    return _controllers.values.where((c) {
      final v = double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0.0;
      return v > 0;
    }).length;
  }

  Future<void> _guardarProduccion() async {
    final registros = _animales.where((a) {
      final id = a['id'] as String;
      final litros = double.tryParse(_controllers[id]?.text.replaceAll(',', '.').trim() ?? '') ?? 0.0;
      return litros > 0;
    }).toList();

    if (registros.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ingresa la producción de al menos una vaca (litros mayor a 0)'),
          backgroundColor: Color(0xFF9A3412),
        ),
      );
      return;
    }

    final vacasRetiroIngresadas = registros
        .where((a) => _animalesEnRetiroIds.contains(a['id'] as String))
        .toList();

    if (vacasRetiroIngresadas.isNotEmpty) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red),
              SizedBox(width: 8),
              Text('Alerta de Retiro Sanitario'),
            ],
          ),
          content: Text(
            'Has ingresado producción para ${vacasRetiroIngresadas.length} vaca(s) bajo tratamiento médico.\n\n'
            '¿Deseas registrar esta producción? Recuerda que esta leche debe ser descartada y NO comercializarse.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar y Revisar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirmar y Guardar', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );

      if (confirm != true) return;
    }

    setState(() => _isSaving = true);
    try {
      final now = DateTime.now().toIso8601String();

      final nuevos = <Map<String, dynamic>>[];
      for (final animal in registros) {
        final id = animal['id'] as String;
        final litros = double.parse(_controllers[id]!.text.replaceAll(',', '.').trim());
        nuevos.add({
          'id': _uuid.v4(),
          'animal_id': id,
          'fecha': now,
          'jornada': _jornada,
          'volumen_litros': litros,
          'created_at': now,
          'is_deleted': 0,
          'is_synced': 0,
        });
      }

      // Transacción única: se guardan todas las vacas o ninguna.
      await LocalDatabase.instance.insertProduccionesLeche(nuevos);

      if (!mounted) return;
      final totalLitros = _calcularTotalLitros();
      final totalKg = (totalLitros * 1.032).toStringAsFixed(1);
      HapticFeedback.mediumImpact();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✅ Guardado en el teléfono: ${totalLitros.toStringAsFixed(1)} L ($totalKg kg) en ${registros.length} vacas',
          ),
          backgroundColor: const Color(0xFF166534),
        ),
      );

      for (final c in _controllers.values) {
        c.clear();
      }
      await DraftStorageService.instance.clearDraft('milking_registration');
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'No se pudo guardar el ordeño. Tus datos siguen en pantalla, intenta de nuevo.'),
            backgroundColor: Color(0xFF991B1B),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _incrementVolume(String animalId, double delta) {
    HapticFeedback.selectionClick();
    final c = _controllers[animalId];
    if (c == null) return;
    final current = double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0.0;
    final updated = (current + delta).clamp(0.0, 99.0);
    c.text = updated == 0.0 ? '' : updated.toStringAsFixed(1);
    setState(() {});
  }

  void _setVolumePreset(String animalId, double value) {
    HapticFeedback.lightImpact();
    final c = _controllers[animalId];
    if (c == null) return;
    c.text = value.toStringAsFixed(1);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Con el teclado abierto se ocultan controles secundarios para ver más vacas.
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final totalLitros = _calcularTotalLitros();
    final totalKg = (totalLitros * 1.032).toStringAsFixed(1);
    final vacasOrdenadas = _contarVacasConLitros();
    final totalBiologico = totalLitros + (_apoyoTernero ? vacasOrdenadas * 1.75 : 0.0);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        final shouldLeave = await _confirmDiscardOrSaveDraft();
        if (shouldLeave && context.mounted) {
          context.go('/dashboard');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              final shouldLeave = await _confirmDiscardOrSaveDraft();
              if (shouldLeave && context.mounted) {
                context.go('/dashboard');
              }
            },
          ),
          title: const Text('Ordeño Veloz de Campo',
              style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              tooltip: 'Escanear arete',
              onPressed: () async {
                final scannedTag = await context.push<String>('/qr_scanner');
                if (scannedTag != null && scannedTag.isNotEmpty) {
                  setState(() {
                    _searchController.text = scannedTag;
                    _filterTag = scannedTag.toLowerCase();
                  });
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.sync),
              tooltip: 'Centro de sincronización',
              onPressed: () => context.push('/sync'),
            ),
          ],
        ),
        body: _isLoading
            ? _buildShimmerLoading()
            : SafeArea(
                child: Column(
                  children: [
                    // Panel de Configuración y Resumen de Ordeño
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        children: [
                          // Selector AM / PM
                          if (!keyboardOpen) Container(
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => setState(() => _jornada = 1),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _jornada == 1
                                            ? const Color(0xFF1B4332)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.light_mode,
                                              size: 18,
                                              color: _jornada == 1 ? Colors.white : Colors.grey.shade700),
                                          const SizedBox(width: 6),
                                          Text('Jornada AM',
                                              style: TextStyle(
                                                  color: _jornada == 1 ? Colors.white : Colors.grey.shade700,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: InkWell(
                                    onTap: () => setState(() => _jornada = 2),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _jornada == 2
                                            ? const Color(0xFF1B4332)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.dark_mode,
                                              size: 18,
                                              color: _jornada == 2 ? Colors.white : Colors.grey.shade700),
                                          const SizedBox(width: 6),
                                          Text('Jornada PM',
                                              style: TextStyle(
                                                  color: _jornada == 2 ? Colors.white : Colors.grey.shade700,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!keyboardOpen) const SizedBox(height: 10),

                          // Barra de Resumen en Vivo
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE8F5E9), Color(0xFFC8E6C9)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.green.shade300),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('LECHE EN BALDE ($vacasOrdenadas vacas)',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.green.shade900)),
                                    Text(
                                      '${totalLitros.toStringAsFixed(1)} L  ($totalKg kg)',
                                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Color(0xFF1B4332)),
                                    ),
                                  ],
                                ),
                                if (_apoyoTernero && vacasOrdenadas > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.8),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text('BIOLÓGICO REAL', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal.shade800)),
                                        Text('${totalBiologico.toStringAsFixed(1)} L', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Colors.teal)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Switch de Apoyo de Ternero (Doble Propósito)
                          if (!keyboardOpen) Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.child_care, size: 16, color: Colors.teal.shade700),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Ordeño con apoyo de ternero (+1.75 L bio)',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade900),
                                  ),
                                ],
                              ),
                              Switch(
                                value: _apoyoTernero,
                                activeTrackColor: const Color(0xFF81C784),
                                activeThumbColor: const Color(0xFF1B4332),
                                onChanged: (v) => setState(() => _apoyoTernero = v),
                              ),
                            ],
                          ),

                          // Buscador y Chips de Filtro
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  onChanged: (v) => setState(() => _filterTag = v.trim().toLowerCase()),
                                  decoration: InputDecoration(
                                    hintText: 'Buscar arete...',
                                    prefixIcon: const Icon(Icons.search, size: 18),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ...['Todas', 'Ordeño', 'Retiro'].map((chipLabel) {
                                final isSel = _selectedFilterChip == chipLabel;
                                return Padding(
                                  padding: const EdgeInsets.only(left: 4.0),
                                  child: ChoiceChip(
                                    label: Text(chipLabel, style: TextStyle(fontSize: 12, fontWeight: isSel ? FontWeight.bold : FontWeight.normal)),
                                    selected: isSel,
                                    onSelected: (sel) {
                                      if (sel) setState(() => _selectedFilterChip = chipLabel);
                                    },
                                  ),
                                );
                              }),
                              const SizedBox(width: 6),
                              // Botón de Asistencia Rápida Global: Sugerir Todos
                              InkWell(
                                onTap: _autoLlenarConUltimosRegistros,
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE0F2FE),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.4)),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(Icons.bolt, size: 15, color: Color(0xFF0284C7)),
                                      SizedBox(width: 3),
                                      Text(
                                        'Sugerir',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Lista de vacas con controles táctiles rápidos
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final animalesFiltrados = _animales.where((a) {
                            final id = (a['identificacion'] as String? ?? '').toLowerCase();
                            final animalId = a['id'] as String;
                            final matchesSearch = _filterTag.isEmpty || id.contains(_filterTag);
                            if (!matchesSearch) return false;
                            if (_selectedFilterChip == 'Retiro') return _animalesEnRetiroIds.contains(animalId);
                            if (_selectedFilterChip == 'Ordeño') {
                              final txt = _controllers[animalId]?.text.trim() ?? '';
                              return txt.isNotEmpty && (double.tryParse(txt) ?? 0.0) > 0;
                            }
                            return true;
                          }).toList();

                          if (_animales.isEmpty) {
                            return Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.cruelty_free, size: 64, color: Colors.grey.shade400),
                                  const SizedBox(height: 16),
                                  const Text('No hay hembras registradas.', style: TextStyle(fontWeight: FontWeight.bold)),
                                  const Text('Registra animales hembra para habilitar el ordeño.'),
                                ],
                              ),
                            );
                          }

                          if (animalesFiltrados.isEmpty) {
                            return const Center(
                              child: Text('No hay vacas que coincidan con el filtro.'),
                            );
                          }

                          return ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                            itemCount: animalesFiltrados.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final animal = animalesFiltrados[index];
                              final id = animal['id'] as String;
                              final controller = _controllers[id]!;
                              final isEnRetiro = _animalesEnRetiroIds.contains(id);

                              return _buildAnimalInput(animal, controller, isEnRetiro);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _isSaving ? null : _guardarProduccion,
          backgroundColor: const Color(0xFF1B4332),
          icon: _isSaving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.save, color: Colors.white),
          label: Text(
            _isSaving ? 'Guardando...' : 'Guardar Producción (${totalLitros.toStringAsFixed(1)} L)',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        bottomNavigationBar: BottomNavBar(
          currentIndex: 1,
          onTap: (index) {
            if (index == 0) context.go('/dashboard');
          },
        ),
      ),
    );
  }

  Widget _buildAnimalInput(
      Map<String, dynamic> animal, TextEditingController controller, bool isEnRetiro) {
    final animalId = animal['id'] as String;
    final currentVal = double.tryParse(controller.text.replaceAll(',', '.')) ?? 0.0;
    final ultRegistro = _ultimasProducciones[animalId];
    final ultVol = (ultRegistro?['volumen_litros'] as num?)?.toDouble() ?? 0.0;
    final ultFecha = ultRegistro?['fecha']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isEnRetiro ? Colors.red.shade50 : (currentVal > 0 ? Colors.green.shade50.withValues(alpha: 0.5) : Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isEnRetiro
              ? Colors.red.shade300
              : (currentVal > 0 ? Colors.green.shade400 : Colors.grey.shade200),
          width: currentVal > 0 ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isEnRetiro ? Colors.red.shade100 : Colors.green.shade100,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isEnRetiro ? Icons.medical_services : Icons.cruelty_free,
                  size: 20,
                  color: isEnRetiro ? Colors.red.shade900 : const Color(0xFF1B4332),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          animal['identificacion'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                        ),
                        if (isEnRetiro) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.shade600,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'RETIRO',
                              style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Row(
                      children: [
                        if (isEnRetiro) ...[
                          Icon(Icons.warning_amber_rounded, size: 13, color: Colors.red.shade800),
                          const SizedBox(width: 3),
                        ],
                        Text(
                          isEnRetiro ? 'Bajo Medicamento (Descarte)' : (animal['raza'] ?? 'Bovino'),
                          style: TextStyle(
                            fontSize: 12,
                            color: isEnRetiro ? Colors.red.shade900 : Colors.grey.shade600,
                            fontWeight: isEnRetiro ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                    if (ultVol > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2.0),
                        child: Row(
                          children: [
                            Icon(Icons.history, size: 12, color: Colors.blueGrey.shade600),
                            const SizedBox(width: 3),
                            Text(
                              'Anterior: ${ultVol.toStringAsFixed(1)} L${ultFecha.isNotEmpty ? ' ($ultFecha)' : ''}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 105,
                child: TextFormField(
                  controller: controller,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    hintText: '0.0',
                    suffixText: ' L',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: isEnRetiro ? Colors.red.shade400 : Colors.grey.shade300),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // ── Alerta destacada para vacas en retiro sanitario ──
          if (isEnRetiro) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.red.shade600,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.block, color: Colors.white, size: 16),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'VACA CON MEDICAMENTO: NO MEZCLAR LECHE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Botones Rápidos de Litraje Táctiles (Speed-Milking) ────────
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (ultVol > 0)
                  _buildQuickButton(
                    label: 'Repetir ${ultVol.toStringAsFixed(1)} L',
                    icon: Icons.bolt,
                    onTap: () => _setVolumePreset(animalId, ultVol),
                    color: const Color(0xFFE0F2FE),
                    textColor: const Color(0xFF0369A1),
                  ),
                _buildQuickButton(
                  label: '+1.0 L',
                  onTap: () => _incrementVolume(animalId, 1.0),
                  color: const Color(0xFFE8F5E9),
                  textColor: const Color(0xFF0F5132),
                ),
                _buildQuickButton(
                  label: '+2.0 L',
                  onTap: () => _incrementVolume(animalId, 2.0),
                  color: const Color(0xFFE8F5E9),
                  textColor: const Color(0xFF0F5132),
                ),
                _buildQuickButton(
                  label: '+5.0 L',
                  onTap: () => _incrementVolume(animalId, 5.0),
                  color: const Color(0xFFE8F5E9),
                  textColor: const Color(0xFF1B5E20),
                ),
                _buildQuickButton(
                  label: '+10 L',
                  onTap: () => _incrementVolume(animalId, 10.0),
                  color: const Color(0xFFE8F5E9),
                  textColor: const Color(0xFF1B5E20),
                ),
                _buildQuickButton(
                  label: '6.0 L',
                  onTap: () => _setVolumePreset(animalId, 6.0),
                  color: Colors.grey.shade100,
                  textColor: Colors.grey.shade800,
                ),
                _buildQuickButton(
                  label: '12.0 L',
                  onTap: () => _setVolumePreset(animalId, 12.0),
                  color: Colors.grey.shade100,
                  textColor: Colors.grey.shade800,
                ),
                if (currentVal > 0)
                  _buildQuickButton(
                    label: 'Borrar',
                    icon: Icons.delete_outline,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      controller.clear();
                      setState(() {});
                    },
                    color: Colors.red.shade50,
                    textColor: Colors.red.shade700,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickButton({
    required String label,
    required VoidCallback onTap,
    required Color color,
    required Color textColor,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: color == Colors.grey.shade100
                  ? Colors.grey.shade300
                  : textColor.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: textColor),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
