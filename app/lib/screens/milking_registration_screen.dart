import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../data/local_database.dart';
import '../providers/auth_provider.dart';
import '../utils/id_generator.dart';
import '../utils/zootecnia_helper.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/notification_service.dart';
import '../services/draft_storage_service.dart';
import '../theme/ios_theme.dart';
import 'package:shimmer/shimmer.dart';
import 'qr_scanner_screen.dart';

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
  DateTime _fechaSeleccionada = DateTime.now();
  String? _fincaId;
  Map<String, dynamic>? _jornadaExistente;
  bool _apoyoTernero = false; // Opcional explícito: ajuste con ternero (+1.75 L)
  bool _mostrarOpciones = false;
  bool _draftClosed = false;

  List<Map<String, dynamic>> _animales = [];
  // Set con IDs de animales en período de retiro de leche por medicamentos
  Set<String> _animalesEnRetiroIds = {};
  // Mapa con última producción registrada por animal (animal_id -> registro)
  Map<String, Map<String, dynamic>> _ultimasProducciones = {};
  
  // Map: animalId → TextEditingController y FocusNode para litros
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, FocusNode> _focusNodes = {};

  final TextEditingController _searchController = TextEditingController();
  String _filterTag = '';
  String _selectedFilterChip = 'Todas'; // 'Todas', 'Ordeño', 'Retiro'

  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadAnimales();
  }

  @override
  void dispose() {
    if (!_draftClosed) {
      DraftStorageService.instance.cancelScheduled('milking_registration');
      final snapshot = _buildDraftData();
      if (snapshot != null) {
        DraftStorageService.instance.saveDraft('milking_registration', snapshot);
      }
    }
    _searchController.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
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

  String _formatYmd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _cargarProduccionJornadaExistente() async {
    final fincaId = _fincaId;
    if (fincaId == null) return;
    final info = await LocalDatabase.instance.getProduccionJornadaFecha(
      fincaId,
      _formatYmd(_fechaSeleccionada),
      _jornada,
    );
    if (mounted) {
      setState(() => _jornadaExistente = info);
    }
  }

  Future<void> _loadAnimales() async {
    final finca = await LocalDatabase.instance.getFinca();
    if (finca != null) {
      final fincaId = finca['id'] as String;
      _fincaId = fincaId;

      // Cargar vacas en retiro sanitario (tiempo de carencia de medicamentos)
      final retiroList = await LocalDatabase.instance.getAnimalesEnRetiroLeche(fincaId);
      final retiroIds = retiroList.map((r) => r['animal_id'] as String).toSet();

      // Cargar últimas producciones de la finca para pre-llenado y sugerencias inteligentes
      final ultimas = await LocalDatabase.instance.getUltimasProduccionesFinca(fincaId);

      // Solo hembras (sexo=1) pueden producir leche (incluyendo nombre/propósito de raza)
      final todos = await LocalDatabase.instance.getAnimalesConRaza(fincaId);
      final hembras = todos
          .where((a) => (a['sexo'] as num?)?.toInt() == 1 || a['sexo'] == 'Hembra')
          .toList();

      // Orden estable: aptas primero y ordenadas por identificación ascendente
      hembras.sort((a, b) {
        final aRetiro = retiroIds.contains(a['id'] as String) ? 1 : 0;
        final bRetiro = retiroIds.contains(b['id'] as String) ? 1 : 0;
        if (aRetiro != bRetiro) return aRetiro.compareTo(bRetiro);
        final aId = (a['identificacion'] as String? ?? '').toLowerCase();
        final bId = (b['identificacion'] as String? ?? '').toLowerCase();
        return aId.compareTo(bId);
      });

      // Crear un controller y FocusNode por cada animal hembra
      for (final animal in hembras) {
        final id = animal['id'] as String;
        _controllers[id] = TextEditingController();
        _focusNodes[id] = FocusNode();
      }

      final jornadaInfo = await LocalDatabase.instance.getProduccionJornadaFecha(
        fincaId,
        _formatYmd(_fechaSeleccionada),
        _jornada,
      );

      setState(() {
        _animales = hembras;
        _animalesEnRetiroIds = retiroIds;
        _ultimasProducciones = ultimas;
        _jornadaExistente = jornadaInfo;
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
      AppNotificationService.info(
        context,
        'Sin registros previos',
        subtitle: 'No hay registros de ordeño previos en esta finca para sugerir.',
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.bolt, color: IosTheme.systemBlue),
            SizedBox(width: 8),
            Expanded(child: Text('Sugerir Último Ordeño')),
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
            style: ElevatedButton.styleFrom(backgroundColor: IosTheme.systemBlue),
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
      _scheduleDraft();
      if (mounted) {
        AppNotificationService.success(
          context,
          'Producción pre-cargada',
          subtitle: 'Se sugirió el litraje de $count vacas.',
        );
      }
    }
  }

  Future<void> _loadDraft() async {
    final draft = await DraftStorageService.instance.getDraft('milking_registration');
    if (draft != null) {
      int restauradas = 0;
      final registros = draft['registros'] as Map<String, dynamic>?;
      if (registros != null) {
        registros.forEach((animalId, litros) {
          if (_controllers.containsKey(animalId)) {
            _controllers[animalId]!.text = litros.toString();
            restauradas++;
          }
        });
      }
      if (draft['jornada'] is int) {
        _jornada = draft['jornada'] as int;
      }
      if (draft['apoyo_ternero'] is bool) {
        _apoyoTernero = draft['apoyo_ternero'] as bool;
      }
      if (draft['fecha'] is String) {
        final parsed = DateTime.tryParse(draft['fecha'] as String);
        final hoy = DateTime.now();
        final limite = DateTime(hoy.year, hoy.month, hoy.day).subtract(const Duration(days: 7));
        if (parsed != null && !parsed.isBefore(limite) && !parsed.isAfter(hoy)) {
          _fechaSeleccionada = parsed;
        }
      }
      await _cargarProduccionJornadaExistente();
      if (mounted) {
        setState(() {});
        if (restauradas > 0) {
          final savedAt = DateTime.tryParse(draft['saved_at']?.toString() ?? '');
          final horaStr = savedAt != null
              ? '${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}'
              : 'reciente';
          AppNotificationService.info(
            context,
            'Borrador restaurado ($horaStr)',
            subtitle: 'Se recuperaron $restauradas vaca(s) del ordeño en curso.',
          );
        }
      }
    }
  }

  Map<String, dynamic>? _buildDraftData() {
    final draftData = <String, String>{};
    for (final entry in _controllers.entries) {
      final text = entry.value.text.trim();
      if (text.isNotEmpty && (double.tryParse(text.replaceAll(',', '.')) ?? 0) > 0) {
        draftData[entry.key] = text;
      }
    }
    if (draftData.isEmpty) return null;
    return {
      'jornada': _jornada,
      'fecha': _fechaSeleccionada.toIso8601String(),
      'apoyo_ternero': _apoyoTernero,
      'registros': draftData,
      'saved_at': DateTime.now().toIso8601String(),
    };
  }

  void _scheduleDraft() {
    if (_draftClosed) return;
    DraftStorageService.instance.scheduleSave('milking_registration', _buildDraftData);
  }

  Future<void> _saveCurrentDraft() async {
    final data = _buildDraftData();
    if (data == null) return;
    await DraftStorageService.instance.saveDraft('milking_registration', data);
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
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('milking_registration');
      await DraftStorageService.instance.clearDraft('milking_registration');
      return true;
    } else if (result == 'save') {
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('milking_registration');
      return true;
    }
    return false;
  }

  List<Map<String, dynamic>> _filtrarAnimales() {
    return _animales.where((a) {
      final id = (a['identificacion'] as String? ?? '').toLowerCase();
      final animalId = a['id'] as String;
      final matchesSearch = _filterTag.isEmpty || id.contains(_filterTag);
      if (!matchesSearch) return false;
      if (_selectedFilterChip == 'Retiro') return _animalesEnRetiroIds.contains(animalId);
      if (_selectedFilterChip == 'Ordeño') {
        final txt = _controllers[animalId]?.text.replaceAll(',', '.').trim() ?? '';
        return txt.isNotEmpty && (double.tryParse(txt) ?? 0.0) > 0;
      }
      return true;
    }).toList();
  }

  void _focusSiguiente(String animalId, List<Map<String, dynamic>> ordenActual) {
    final idx = ordenActual.indexWhere((a) => a['id'] == animalId);
    if (idx != -1 && idx + 1 < ordenActual.length) {
      final nextId = ordenActual[idx + 1]['id'] as String;
      final nextNode = _focusNodes[nextId];
      if (nextNode != null) {
        FocusScope.of(context).requestFocus(nextNode);
        return;
      }
    }
    FocusScope.of(context).unfocus();
    HapticFeedback.lightImpact();
  }

  String? _alertaValor(String animalId, double val) {
    if (val <= 0) return null;
    if (val > 45.0) return 'Valor inusual (>45 L/jornada)';
    final ult = (_ultimasProducciones[animalId]?['volumen_litros'] as num?)?.toDouble() ?? 0.0;
    if (ult > 0 && (val > ult * 2.5 || (ult >= 4.0 && val < ult * 0.25))) {
      return 'Difiere mucho del anterior (${ult.toStringAsFixed(1)} L)';
    }
    return null;
  }

  double _calcularTotalLitros() {
    double total = 0.0;
    for (final c in _controllers.values) {
      final v = double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0.0;
      total += v;
    }
    return total;
  }

  double _calcularLitrosRetiro() {
    double total = 0.0;
    for (final entry in _controllers.entries) {
      if (_animalesEnRetiroIds.contains(entry.key)) {
        final v = double.tryParse(entry.value.text.replaceAll(',', '.').trim()) ?? 0.0;
        total += v;
      }
    }
    return total;
  }

  double _calcularLitrosComercializables() {
    return (_calcularTotalLitros() - _calcularLitrosRetiro()).clamp(0.0, double.infinity);
  }

  int _contarVacasConLitros() {
    return _controllers.values.where((c) {
      final v = double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0.0;
      return v > 0;
    }).length;
  }

  String _formatearFechaCorta(String raw) {
    if (raw.isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      return '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
    }
    return raw.length >= 10 ? raw.substring(0, 10) : raw;
  }

  Future<void> _guardarProduccion() async {
    final registros = _animales.where((a) {
      final id = a['id'] as String;
      final litros = double.tryParse(_controllers[id]?.text.replaceAll(',', '.').trim() ?? '') ?? 0.0;
      return litros > 0;
    }).toList();

    if (registros.isEmpty) {
      AppNotificationService.warning(
        context,
        'Ingresa litros de producción',
        subtitle: 'Captura al menos una vaca con volumen mayor a 0 L.',
      );
      return;
    }

    final usuarioId = context.read<AuthProvider>().usuarioId ?? 'local_user';

    final anomalos = <String>[];
    for (final animal in registros) {
      final id = animal['id'] as String;
      final litros = double.tryParse(_controllers[id]?.text.replaceAll(',', '.').trim() ?? '') ?? 0.0;
      final alerta = _alertaValor(id, litros);
      if (alerta != null) {
        anomalos.add('${animal['identificacion']}: ${litros.toStringAsFixed(1)} L ($alerta)');
      }
    }

    if (anomalos.isNotEmpty) {
      final confirmOutliers = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: IosTheme.systemOrange),
              SizedBox(width: 8),
              Expanded(child: Text('Revisa estos valores')),
            ],
          ),
          content: Text(
            'Detectamos litrajes fuera del rango habitual:\n\n• ${anomalos.join('\n• ')}\n\n¿Confirmas que estas cantidades son correctas?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Corregir'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: IosTheme.primaryEmerald),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Son correctos', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (confirmOutliers != true) return;
      if (!mounted) return;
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
              Expanded(child: Text('Alerta de Retiro Sanitario')),
            ],
          ),
          content: Text(
            'Has ingresado producción para ${vacasRetiroIngresadas.length} vaca(s) bajo tratamiento médico.\n\n'
            '¿Deseas registrar esta producción? Recuerda que esta leche debe ser descartada y NO mezclarse en el tanque.',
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
      final ahora = DateTime.now();
      final fechaRegistro = DateTime(
        _fechaSeleccionada.year,
        _fechaSeleccionada.month,
        _fechaSeleccionada.day,
        ahora.hour,
        ahora.minute,
        ahora.second,
      );
      final now = fechaRegistro.toIso8601String();
      final fechaPrefix = _formatYmd(_fechaSeleccionada);
      final nextPrefix = ZootecniaHelper.nextYmd(_fechaSeleccionada);

      final db = await LocalDatabase.instance.database;

      // Evitar duplicar registros del mismo animal + misma fecha + misma jornada
      final existentesRows = await db.rawQuery('''
        SELECT id, animal_id
        FROM produccion_leche
        WHERE is_deleted = 0 AND jornada = ? AND fecha >= ? AND fecha < ?
      ''', [_jornada, fechaPrefix, nextPrefix]);
      final Map<String, String> idExistentePorAnimal = {};
      for (final r in existentesRows) {
        final aId = r['animal_id'] as String?;
        final pId = r['id'] as String?;
        if (aId != null && pId != null) {
          idExistentePorAnimal[aId] = pId;
        }
      }

      final nuevos = <Map<String, dynamic>>[];
      for (final animal in registros) {
        final id = animal['id'] as String;
        final litros = double.parse(_controllers[id]!.text.replaceAll(',', '.').trim());
        nuevos.add({
          'id': idExistentePorAnimal[id] ?? IdGenerator.forRecord(usuarioId, 'produccion_leche'),
          'animal_id': id,
          'fecha': now,
          'jornada': _jornada,
          'volumen_litros': litros,
          'created_at': DateTime.now().toIso8601String(),
          'is_deleted': 0,
          'is_synced': 0,
        });
      }

      // Transacción única: se guardan o actualizan todas las vacas o ninguna.
      await LocalDatabase.instance.insertProduccionesLeche(nuevos);

      if (!mounted) return;
      final totalLitros = _calcularTotalLitros();
      final totalKg = (totalLitros * ZootecniaHelper.factorDensidadLecheKgPorL).toStringAsFixed(1);
      HapticFeedback.mediumImpact();

      AppNotificationService.success(
        context,
        'Ordeño guardado: ${totalLitros.toStringAsFixed(1)} L ($totalKg kg)',
        subtitle: 'Registrado en el teléfono para ${registros.length} vacas.',
      );

      for (final c in _controllers.values) {
        c.clear();
      }
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('milking_registration');
      await DraftStorageService.instance.clearDraft('milking_registration');
      _draftClosed = false;
      await _cargarProduccionJornadaExistente();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        AppNotificationService.error(
          context,
          'No se pudo guardar el ordeño',
          subtitle: 'Tus datos siguen en pantalla, intenta de nuevo.',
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
    c.text = updated <= 0.0 ? '' : updated.toStringAsFixed(1);
    setState(() {});
    _scheduleDraft();
  }

  void _setVolumePreset(String animalId, double value) {
    HapticFeedback.lightImpact();
    final c = _controllers[animalId];
    if (c == null) return;
    c.text = value.toStringAsFixed(1);
    setState(() {});
    _scheduleDraft();
  }

  @override
  Widget build(BuildContext context) {
    // Con el teclado abierto se ocultan controles secundarios para ver más vacas.
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final totalLitros = _calcularTotalLitros();
    final litrosTanque = _calcularLitrosComercializables();
    final litrosRetiro = _calcularLitrosRetiro();
    final totalKg = (litrosTanque * ZootecniaHelper.factorDensidadLecheKgPorL).toStringAsFixed(1);
    final vacasOrdenadas = _contarVacasConLitros();
    final totalBiologico = totalLitros + (_apoyoTernero ? vacasOrdenadas * 1.75 : 0.0);
    final animalesFiltrados = _filtrarAnimales();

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
          title: const Text('Ordeño Veloz de Campo',
              style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              tooltip: 'Escanear arete',
              onPressed: () async {
                final scannedTag = await context.push<String>('/qr_scanner');
                if (scannedTag != null && scannedTag.isNotEmpty) {
                  final cleaned = QRScannerScreen.extractTagOrId(scannedTag);
                  setState(() {
                    _searchController.text = cleaned;
                    _filterTag = cleaned.trim().toLowerCase();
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
                                    onTap: () {
                                      setState(() => _jornada = 1);
                                      _cargarProduccionJornadaExistente();
                                      _scheduleDraft();
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _jornada == 1
                                            ? IosTheme.darkEmerald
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
                                    onTap: () {
                                      setState(() => _jornada = 2);
                                      _cargarProduccionJornadaExistente();
                                      _scheduleDraft();
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _jornada == 2
                                            ? IosTheme.darkEmerald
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

                          // Barra de Resumen en Vivo + progreso de hato
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6F2),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFC3DFD0)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text('LECHE APTO TANQUE',
                                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: IosTheme.primaryEmerald)),
                                          Text(
                                            '${litrosTanque.toStringAsFixed(1)} L  ($totalKg kg)',
                                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: IosTheme.primaryEmerald),
                                          ),
                                          if (litrosRetiro > 0)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.warning_amber_rounded, size: 14, color: Colors.red.shade800),
                                                const SizedBox(width: 4),
                                                Flexible(
                                                  child: Text(
                                                    'En retiro (descarte): ${litrosRetiro.toStringAsFixed(1)} L',
                                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.red.shade800),
                                                  ),
                                                ),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (_apoyoTernero && vacasOrdenadas > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.9),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            const Text('ESTIMADO C/ TERNERO', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.systemTeal)),
                                            Text('${totalBiologico.toStringAsFixed(1)} L', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: IosTheme.systemTeal)),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                                if (_animales.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '$vacasOrdenadas de ${_animales.length} vacas',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: IosTheme.primaryEmerald,
                                        ),
                                      ),
                                      Text(
                                        '${((vacasOrdenadas / _animales.length) * 100).round()}%',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: IosTheme.labelSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: LinearProgressIndicator(
                                      value: (vacasOrdenadas / _animales.length).clamp(0.0, 1.0),
                                      minHeight: 4,
                                      backgroundColor: const Color(0xFFC3DFD0),
                                      color: IosTheme.primaryEmerald,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Opciones colapsables (Fecha + Ternero) + aviso persistente de jornada existente
                          if (!keyboardOpen) ...[
                            Builder(
                              builder: (context) {
                                final now = DateTime.now();
                                final hoy = DateTime(now.year, now.month, now.day);
                                final ayer = hoy.subtract(const Duration(days: 1));
                                final selYmd = _formatYmd(_fechaSeleccionada);
                                final esHoy = selYmd == _formatYmd(hoy);
                                final esAyer = selYmd == _formatYmd(ayer);
                                final fechaLabel = esHoy
                                    ? 'Hoy'
                                    : (esAyer
                                        ? 'Ayer'
                                        : '${_fechaSeleccionada.day.toString().padLeft(2, '0')}/${_fechaSeleccionada.month.toString().padLeft(2, '0')}');
                                final totalPrev = (_jornadaExistente?['totalLitros'] as num?)?.toDouble() ?? 0.0;
                                final countPrev = (_jornadaExistente?['count'] as int?) ?? 0;

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    InkWell(
                                      onTap: () => setState(() => _mostrarOpciones = !_mostrarOpciones),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: Colors.grey.shade100,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.tune, size: 16, color: IosTheme.primaryEmerald),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Opciones: $fechaLabel · Ternero: ${_apoyoTernero ? 'Sí' : 'No'}',
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: IosTheme.labelPrimary,
                                                ),
                                              ),
                                            ),
                                            Icon(
                                              _mostrarOpciones ? Icons.expand_less : Icons.expand_more,
                                              size: 18,
                                              color: IosTheme.labelSecondary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (_mostrarOpciones) ...[
                                      const SizedBox(height: 6),
                                      SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: [
                                            Icon(Icons.calendar_today, size: 15, color: Colors.grey.shade700),
                                            const SizedBox(width: 6),
                                            Text(
                                              'Fecha:',
                                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.grey.shade800),
                                            ),
                                            const SizedBox(width: 8),
                                            ChoiceChip(
                                              label: const Text('Hoy', style: TextStyle(fontSize: 12)),
                                              selected: esHoy,
                                              visualDensity: VisualDensity.compact,
                                              onSelected: (_) {
                                                setState(() => _fechaSeleccionada = DateTime.now());
                                                _cargarProduccionJornadaExistente();
                                                _scheduleDraft();
                                              },
                                            ),
                                            const SizedBox(width: 4),
                                            ChoiceChip(
                                              label: const Text('Ayer', style: TextStyle(fontSize: 12)),
                                              selected: esAyer,
                                              visualDensity: VisualDensity.compact,
                                              onSelected: (_) {
                                                setState(() => _fechaSeleccionada = DateTime.now().subtract(const Duration(days: 1)));
                                                _cargarProduccionJornadaExistente();
                                                _scheduleDraft();
                                              },
                                            ),
                                            const SizedBox(width: 4),
                                            ChoiceChip(
                                              label: Text(
                                                (!esHoy && !esAyer)
                                                    ? '${_fechaSeleccionada.day.toString().padLeft(2, '0')}/${_fechaSeleccionada.month.toString().padLeft(2, '0')}'
                                                    : 'Otra fecha',
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                              selected: !esHoy && !esAyer,
                                              visualDensity: VisualDensity.compact,
                                              onSelected: (_) async {
                                                final picked = await showDatePicker(
                                                  context: context,
                                                  initialDate: _fechaSeleccionada,
                                                  firstDate: hoy.subtract(const Duration(days: 7)),
                                                  lastDate: hoy,
                                                  locale: const Locale('es', 'ES'),
                                                );
                                                if (picked != null && mounted) {
                                                  setState(() => _fechaSeleccionada = picked);
                                                  _cargarProduccionJornadaExistente();
                                                  _scheduleDraft();
                                                }
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Row(
                                              children: [
                                                const Icon(Icons.agriculture_outlined, size: 16, color: IosTheme.systemTeal),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    'Ordeño con apoyo de ternero (+1.75 L est.)',
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade900),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Switch(
                                            value: _apoyoTernero,
                                            activeTrackColor: const Color(0xFFC3DFD0),
                                            activeThumbColor: IosTheme.primaryEmerald,
                                            onChanged: (v) {
                                              setState(() => _apoyoTernero = v);
                                              _scheduleDraft();
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                    if (countPrev > 0 && totalPrev > 0)
                                      Container(
                                        margin: const EdgeInsets.only(top: 6, bottom: 2),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFEF3C7),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.5)),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.info_outline, size: 16, color: Color(0xFFB45309)),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                'Ya registrado en esta jornada: ${totalPrev.toStringAsFixed(1)} L ($countPrev vacas). Si ingresas un valor se actualizará.',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF92400E),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 6),
                          ],

                          // Buscador + Asistencia rápida en Fila 1; Chips de Filtro en Fila 2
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
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Botón de Asistencia Rápida Global: Sugerir Todos
                              InkWell(
                                onTap: _autoLlenarConUltimosRegistros,
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  constraints: const BoxConstraints(minHeight: 44),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEEF4F9),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: IosTheme.systemBlue.withValues(alpha: 0.4)),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.bolt, size: 16, color: IosTheme.systemBlue),
                                      SizedBox(width: 4),
                                      Text(
                                        'Sugerir',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.systemBlue),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: ['Todas', 'Ordeño', 'Retiro'].map((chipLabel) {
                                  final isSel = _selectedFilterChip == chipLabel;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6.0),
                                    child: ChoiceChip(
                                      label: Text(
                                        chipLabel,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                        ),
                                      ),
                                      selected: isSel,
                                      onSelected: (sel) {
                                        if (sel) setState(() => _selectedFilterChip = chipLabel);
                                      },
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Lista de vacas con controles táctiles rápidos
                    Expanded(
                      child: _animales.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.agriculture_outlined, size: 64, color: Colors.grey.shade400),
                                  const SizedBox(height: 16),
                                  const Text('No hay hembras registradas.', style: TextStyle(fontWeight: FontWeight.bold)),
                                  const Text('Registra animales hembra para habilitar el ordeño.'),
                                ],
                              ),
                            )
                          : animalesFiltrados.isEmpty
                              ? const Center(
                                  child: Text('No hay vacas que coincidan con el filtro.'),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                                  itemCount: animalesFiltrados.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final animal = animalesFiltrados[index];
                                    final id = animal['id'] as String;
                                    final controller = _controllers[id]!;
                                    final isEnRetiro = _animalesEnRetiroIds.contains(id);

                                    return _buildAnimalInput(animal, controller, isEnRetiro, animalesFiltrados);
                                  },
                                ),
                    ),
                  ],
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _isSaving ? null : _guardarProduccion,
          backgroundColor: IosTheme.primaryEmerald,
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
        bottomNavigationBar: keyboardOpen
            ? null
            : BottomNavBar(
                currentIndex: 2,
                onTap: (index) async {
                  if (index == 2) return;
                  final shouldLeave = await _confirmDiscardOrSaveDraft();
                  if (shouldLeave && context.mounted) {
                    BottomNavBar.handleTabTap(context, index, 2);
                  }
                },
              ),
      ),
    );
  }

  Widget _buildAnimalInput(
      Map<String, dynamic> animal,
      TextEditingController controller,
      bool isEnRetiro,
      List<Map<String, dynamic>> filtrados) {
    final animalId = animal['id'] as String;
    final currentVal = double.tryParse(controller.text.replaceAll(',', '.')) ?? 0.0;
    final alertaValor = _alertaValor(animalId, currentVal);
    final ultRegistro = _ultimasProducciones[animalId];
    final ultVol = (ultRegistro?['volumen_litros'] as num?)?.toDouble() ?? 0.0;
    final ultFecha = _formatearFechaCorta(ultRegistro?['fecha']?.toString() ?? '');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isEnRetiro ? Colors.red.shade50 : (currentVal > 0 ? const Color(0xFFEFF6F2) : Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isEnRetiro
              ? Colors.red.shade300
              : (currentVal > 0 ? IosTheme.systemGreen : Colors.grey.shade200),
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
                  color: isEnRetiro ? Colors.red.shade100 : const Color(0xFFEFF6F2),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isEnRetiro ? Icons.medical_services : Icons.water_drop_rounded,
                  size: 20,
                  color: isEnRetiro ? Colors.red.shade900 : IosTheme.primaryEmerald,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Builder(
                      builder: (context) {
                        final porAnimal = _jornadaExistente?['porAnimal'] as Map<String, double>?;
                        final litrosYaRegistrados = porAnimal?[animalId];
                        final razaNombre = animal['raza_nombre']?.toString();
                        final razaProp = ZootecniaHelper.propositoLabel(
                          animal['raza_proposito'],
                          short: true,
                        );
                        final razaTexto = (razaNombre != null && razaNombre.isNotEmpty)
                            ? (razaProp.isNotEmpty ? '$razaNombre · $razaProp' : razaNombre)
                            : (animal['raza']?.toString() ?? 'Bovino');

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    animal['identificacion'] as String,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                                  ),
                                ),
                                if (isEnRetiro) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.red.shade600,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'RETIRO',
                                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                                if (litrosYaRegistrados != null && litrosYaRegistrados > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.5)),
                                    ),
                                    child: Text(
                                      'Ya: ${litrosYaRegistrados.toStringAsFixed(1)} L',
                                      style: const TextStyle(
                                        color: Color(0xFF92400E),
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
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
                                Expanded(
                                  child: Text(
                                    isEnRetiro ? 'Bajo Medicamento (Descarte)' : razaTexto,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isEnRetiro ? Colors.red.shade900 : Colors.grey.shade600,
                                      fontWeight: isEnRetiro ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    if (ultVol > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2.0),
                        child: Row(
                          children: [
                            Icon(Icons.history, size: 12, color: Colors.blueGrey.shade600),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                'Anterior: ${ultVol.toStringAsFixed(1)} L${ultFecha.isNotEmpty ? ' ($ultFecha)' : ''}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.blueGrey.shade700,
                                ),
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
                  focusNode: _focusNodes[animalId],
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _focusSiguiente(animalId, filtrados),
                  onChanged: (_) {
                    setState(() {});
                    _scheduleDraft();
                  },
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

          if (alertaValor != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, size: 15, color: IosTheme.systemOrange),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    alertaValor,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: IosTheme.systemOrange,
                    ),
                  ),
                ),
              ],
            ),
          ],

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
                        fontSize: 12,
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
                    color: const Color(0xFFEEF4F9),
                    textColor: IosTheme.systemBlue,
                  ),
                _buildQuickButton(
                  label: '−0.5 L',
                  onTap: () => _incrementVolume(animalId, -0.5),
                  color: Colors.grey.shade100,
                  textColor: IosTheme.labelSecondary,
                ),
                _buildQuickButton(
                  label: '+0.5 L',
                  onTap: () => _incrementVolume(animalId, 0.5),
                  color: const Color(0xFFEFF6F2),
                  textColor: IosTheme.primaryEmerald,
                ),
                _buildQuickButton(
                  label: '+1.0 L',
                  onTap: () => _incrementVolume(animalId, 1.0),
                  color: const Color(0xFFEFF6F2),
                  textColor: IosTheme.primaryEmerald,
                ),
                if (currentVal > 0)
                  _buildQuickButton(
                    label: 'Borrar',
                    icon: Icons.delete_outline,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      controller.clear();
                      setState(() {});
                      _scheduleDraft();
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
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
