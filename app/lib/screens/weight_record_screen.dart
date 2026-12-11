import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:provider/provider.dart';
import '../data/local_database.dart';
import '../providers/auth_provider.dart';
import '../services/draft_storage_service.dart';
import '../theme/ios_theme.dart';
import '../utils/id_generator.dart';
import '../widgets/notification_service.dart';
import 'qr_scanner_screen.dart';

class WeightRecordScreen extends StatefulWidget {
  final String? initialAnimalId;
  const WeightRecordScreen({super.key, this.initialAnimalId});

  @override
  State<WeightRecordScreen> createState() => _WeightRecordScreenState();
}

class _WeightRecordScreenState extends State<WeightRecordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pesoController = TextEditingController();
  final _perimetroController = TextEditingController();
  final _observacionesController = TextEditingController();

  List<Map<String, dynamic>> _animales = [];
  Map<String, dynamic>? _selectedAnimal;
  Map<String, dynamic>? _ultimoPesaje;

  int _modoPesaje = 0; // 0 = Báscula Digital / Manual, 1 = Cinta Torácica (Crevat)
  String _metodoPesaje = 'Báscula Digital';
  DateTime _fechaPesaje = DateTime.now();
  bool _isLoading = true;
  bool _isSaving = false;
  bool _cintaMedidaPorUsuario = false;
  bool _draftClosed = false;

  double? _gdpCalculado; // Ganancia Media Diaria (Kg/día)
  int? _diasTranscurridos;
  int? _edadDias;
  double? _pesoAjustado205; // Peso proyectado al destete a 205 días
  double _perimetroCm = 175.0;

  @override
  void initState() {
    super.initState();
    _pesoController.addListener(_scheduleDraft);
    _observacionesController.addListener(_scheduleDraft);
    _loadCatalogs();
  }

  @override
  void dispose() {
    if (!_draftClosed) {
      DraftStorageService.instance.cancelScheduled('weight_record');
      final snapshot = _buildDraftData();
      if (snapshot != null) {
        DraftStorageService.instance.saveDraft('weight_record', snapshot);
      }
    }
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
    await _loadDraft();
  }

  Future<void> _loadDraft() async {
    final draft = await DraftStorageService.instance.getDraft('weight_record');
    if (draft == null || !mounted) return;
    setState(() {
      if (draft['peso'] != null) {
        _pesoController.text = draft['peso'].toString();
      }
      if (draft['observaciones'] != null) {
        _observacionesController.text = draft['observaciones'].toString();
      }
      if (draft['modo_pesaje'] is int) {
        _modoPesaje = draft['modo_pesaje'] as int;
        _metodoPesaje = _modoPesaje == 1
            ? 'Cinta Pesadora Torácica'
            : 'Báscula Digital';
      }
      if (widget.initialAnimalId == null &&
          draft['animal_id'] != null &&
          _animales.isNotEmpty) {
        final match = _animales.where((a) => a['id'] == draft['animal_id']);
        if (match.isNotEmpty) {
          _selectedAnimal = match.first;
          _fetchUltimoPesaje(_selectedAnimal!['id'] as String);
        }
      }
    });
    _calcularGdp();
    DraftStorageService.instance.cancelScheduled('weight_record');
    if (mounted) {
      final savedAt = DateTime.tryParse(draft['saved_at']?.toString() ?? '');
      final horaStr = savedAt != null
          ? '${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}'
          : 'reciente';
      AppNotificationService.info(
        context,
        'Borrador restaurado ($horaStr)',
        subtitle: 'Se recuperó el registro de pesaje en curso.',
      );
    }
  }

  Map<String, dynamic>? _buildDraftData() {
    if (!_isFormDirty()) return null;
    return {
      'animal_id': _selectedAnimal?['id'],
      'peso': _pesoController.text,
      'observaciones': _observacionesController.text,
      'modo_pesaje': _modoPesaje,
      'saved_at': DateTime.now().toIso8601String(),
    };
  }

  void _scheduleDraft() {
    if (_draftClosed) return;
    DraftStorageService.instance.scheduleSave('weight_record', _buildDraftData);
  }

  Future<void> _saveCurrentDraft() async {
    final data = _buildDraftData();
    if (data == null) return;
    await DraftStorageService.instance.saveDraft('weight_record', data);
  }

  bool _isFormDirty() {
    return _pesoController.text.trim().isNotEmpty ||
        _observacionesController.text.trim().isNotEmpty ||
        (_selectedAnimal != null && widget.initialAnimalId == null);
  }

  Future<bool> _confirmDiscardOrSaveDraft() async {
    if (!_isFormDirty()) return true;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desea salir del pesaje?'),
        content: const Text(
          'Tiene un registro de peso en curso. ¿Qué desea hacer con su borrador?',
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
            child: const Text('Continuar editando'),
          ),
        ],
      ),
    );

    if (result == 'discard') {
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('weight_record');
      await DraftStorageService.instance.clearDraft('weight_record');
      return true;
    } else if (result == 'save') {
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('weight_record');
      return true;
    }
    return false;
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
            const pesoNacimiento = 35.0; // Referencia estándar al nacer (35 kg)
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
      AppNotificationService.warning(
        context,
        'Selecciona un animal',
        subtitle: 'Elige o escanea el arete del bovino antes de guardar.',
      );
      return;
    }
    if (_modoPesaje == 1 &&
        !_cintaMedidaPorUsuario &&
        _pesoController.text.trim().isEmpty) {
      AppNotificationService.warning(
        context,
        'Mide el perímetro torácico',
        subtitle: 'Desliza o ingresa los centímetros reales medidos con la cinta.',
      );
      return;
    }

    final usuarioId = context.read<AuthProvider>().usuarioId ?? 'local_user';
    setState(() => _isSaving = true);

    try {
      final pesoKg = double.parse(_pesoController.text.replaceAll(',', '.'));
      final ahora = DateTime.now();

      final pesajeData = {
        'id': IdGenerator.forRecord(usuarioId, 'pesaje'),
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
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('weight_record');
      await DraftStorageService.instance.clearDraft('weight_record');

      if (mounted) {
        HapticFeedback.heavyImpact();
        AppNotificationService.success(
          context,
          'Pesaje de $pesoKg kg guardado',
          subtitle: 'Registrado en SQLite local para ${_selectedAnimal!['identificacion']}.',
        );
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/dashboard');
        }
      }
    } catch (e) {
      if (mounted) {
        AppNotificationService.error(
          context,
          'Error al guardar pesaje',
          subtitle: e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _seleccionarFechaPesaje() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaPesaje,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
      locale: const Locale('es', 'ES'),
      helpText: 'Fecha del pesaje',
    );
    if (picked != null) {
      setState(() {
        _fechaPesaje = picked;
        _calcularGdp();
      });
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
            context.go('/dashboard');
          }
        }
      },
      child: Scaffold(
      backgroundColor: IosTheme.systemGroupedBackground,
      appBar: AppBar(
        title: const Text('Control de Pesaje & GMD', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Colors.white,
        foregroundColor: IosTheme.primaryEmerald,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Volver',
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
                  _fetchUltimoPesaje(match['id'] as String);
                  _scheduleDraft();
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
                            child: Semantics(
                              button: true,
                              selected: _modoPesaje == 0,
                              label: 'Modo de pesaje Báscula Directa',
                              child: InkWell(
                              onTap: () {
                                setState(() {
                                  _modoPesaje = 0;
                                  _metodoPesaje = 'Báscula Digital';
                                });
                                _scheduleDraft();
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
                                    Icon(CupertinoIcons.speedometer, size: 16, color: _modoPesaje == 0 ? IosTheme.primaryEmerald : Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Báscula Directa',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: _modoPesaje == 0 ? IosTheme.primaryEmerald : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            ),
                          ),
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: _modoPesaje == 1,
                              label: 'Modo de pesaje Cinta Torácica Crevat',
                              child: InkWell(
                              onTap: () {
                                setState(() {
                                  _modoPesaje = 1;
                                  // Solo calcular si el usuario ya midió el perímetro, evitando rellenar 496 kg por accidente
                                  if (_cintaMedidaPorUsuario) {
                                    _actualizarPesoDesdeCinta(_perimetroCm);
                                  }
                                });
                                _scheduleDraft();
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
                                    Icon(Icons.straighten, size: 16, color: _modoPesaje == 1 ? IosTheme.primaryEmerald : Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Cinta Torácica',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: _modoPesaje == 1 ? IosTheme.primaryEmerald : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Selector de Fecha de Pesaje
                    const Text('Fecha del Pesaje', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        ActionChip(
                          label: const Text('Hoy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            setState(() {
                              _fechaPesaje = DateTime.now();
                              _calcularGdp();
                            });
                          },
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          label: const Text('Ayer', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            setState(() {
                              _fechaPesaje = DateTime.now().subtract(const Duration(days: 1));
                              _calcularGdp();
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _seleccionarFechaPesaje,
                            icon: const Icon(Icons.calendar_today, size: 15),
                            label: Text(
                              '${_fechaPesaje.day.toString().padLeft(2, '0')}/${_fechaPesaje.month.toString().padLeft(2, '0')}/${_fechaPesaje.year}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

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
                        _scheduleDraft();
                      },
                      dropdownDecoratorProps: DropDownDecoratorProps(
                        dropdownSearchDecoration: InputDecoration(
                          hintText: 'Seleccionar arete...',
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                          prefixIcon: const Icon(Icons.tag, color: IosTheme.primaryEmerald, size: 18),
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
                                  Text('Método: ${_ultimoPesaje!['metodo_pesaje']}', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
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
                          color: const Color(0xFFEFF6F2),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFC3DFD0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Expanded(
                                  child: Row(
                                    children: [
                                      Icon(Icons.straighten, color: IosTheme.primaryEmerald, size: 18),
                                      SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Perímetro Torácico (PT)',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: IosTheme.primaryEmerald),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFC3DFD0)),
                                  ),
                                  child: Text(
                                    _cintaMedidaPorUsuario ? '${_perimetroCm.toInt()} cm' : 'Desliza para medir',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: IosTheme.primaryEmerald),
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
                              activeColor: IosTheme.primaryEmerald,
                              label: '${_perimetroCm.toInt()} cm',
                              onChanged: (val) {
                                setState(() {
                                  _cintaMedidaPorUsuario = true;
                                  _perimetroCm = val;
                                  _actualizarPesoDesdeCinta(val);
                                });
                              },
                            ),
                            const Text(
                              'Mueve el control con la medida en cm del contorno del pecho detrás de las patas delanteras.',
                              style: TextStyle(fontSize: 12, color: IosTheme.primaryEmerald),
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
                        if (n == null || n < 15 || n > 1500) {
                          return 'Ingresa un peso válido entre 15 y 1500 Kg.';
                        }
                        return null;
                      },
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: IosTheme.primaryEmerald),
                      decoration: InputDecoration(
                        hintText: '0.0',
                        suffixText: 'kg',
                        suffixStyle: const TextStyle(fontWeight: FontWeight.bold, color: IosTheme.primaryEmerald),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                        prefixIcon: const Icon(Icons.scale, color: IosTheme.primaryEmerald),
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
                                    color: const Color(0xFFEEF4F9),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: IosTheme.systemBlue.withValues(alpha: 0.3)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.bolt, size: 14, color: IosTheme.systemBlue),
                                      const SizedBox(width: 3),
                                      Text('Repetir (${_ultimoPesaje!['peso_kg']} kg)',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.systemBlue)),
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
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.primaryEmerald),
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
                              ? const Color(0xFFEFF6F2)
                              : (_gdpCalculado! >= 0.3 ? const Color(0xFFFEF3C7) : const Color(0xFFFEE2E2)),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _gdpCalculado! >= 0.7
                                ? const Color(0xFFC3DFD0)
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
                                  ? IosTheme.primaryEmerald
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
                                      Expanded(
                                        child: Text(
                                          'Ganancia Diaria: ${_gdpCalculado! > 0 ? "+$_gdpCalculado" : "$_gdpCalculado"} kg/día',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13,
                                            color: _gdpCalculado! >= 0.7 ? IosTheme.primaryEmerald : Colors.brown,
                                          ),
                                        ),
                                      ),
                                      if (_diasTranscurridos != null && _diasTranscurridos! > 0) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(alpha: 0.8),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            'en $_diasTranscurridos días',
                                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      if (_gdpCalculado! < 0.3) ...[
                                        Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 14, color: Colors.red.shade800),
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
                                            fontSize: 12,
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
                          color: const Color(0xFFEFF6F2),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFC3DFD0)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.workspace_premium, color: IosTheme.primaryEmerald, size: 26),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'PESO AJUSTADO AL DESTETE (205 DÍAS)',
                                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: IosTheme.primaryEmerald),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: const Color(0xFFEFF6F2), borderRadius: BorderRadius.circular(6)),
                                        child: Text('Edad: $_edadDias d', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IosTheme.primaryEmerald)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$_pesoAjustado205 Kg',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: IosTheme.primaryEmerald),
                                  ),
                                  const Text(
                                    'Proyección de eficiencia biológica materna al destete (referencia nacimiento 35 kg).',
                                    style: TextStyle(fontSize: 12, color: Colors.black54),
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
                    Semantics(
                      button: true,
                      label: 'Guardar Pesaje Oficial',
                      child: SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _isSaving ? null : _guardarPesaje,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: IosTheme.primaryEmerald,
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
                    ),
                  ],
                ),
              ),
            ),
      ),
    );
  }
}
