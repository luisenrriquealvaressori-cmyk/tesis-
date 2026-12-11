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
import '../widgets/notification_service.dart';
import 'qr_scanner_screen.dart';
import '../services/draft_storage_service.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';

class ReproductiveRecordScreen extends StatefulWidget {
  final String? initialAnimalId;
  const ReproductiveRecordScreen({super.key, this.initialAnimalId});

  @override
  State<ReproductiveRecordScreen> createState() => _ReproductiveRecordScreenState();
}

class _ReproductiveRecordScreenState extends State<ReproductiveRecordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _observacionesController = TextEditingController();
  final _areteCriaController = TextEditingController();

  int _selectedSegment = 0; // 0 = Nuevo Registro, 1 = Historial & Seguimiento
  List<Map<String, dynamic>> _historialEventos = [];
  String _filtroHistorial = 'TODOS';

  // Catálogos desde SQLite
  List<Map<String, dynamic>> _vacas = [];
  List<Map<String, dynamic>> _toros = [];

  // Selecciones
  Map<String, dynamic>? _selectedVaca;
  Map<String, dynamic>? _selectedToro;
  String? _selectedTipoEvento;
  DateTime _fechaEvento = DateTime.now();

  // Campos específicos de Parto (Cría)
  int _cantidadCrias = 1;
  int _sexoCria = 1; // 1 = Hembra, 2 = Macho

  // Asistencia Inteligente Zootécnica
  int? _diasAbiertosCalculados;
  Map<String, dynamic>? _ultimoPartoVaca;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _draftClosed = false;

  @override
  void initState() {
    super.initState();
    _observacionesController.addListener(_scheduleDraft);
    _areteCriaController.addListener(_scheduleDraft);
    _loadCatalogs();
  }

  @override
  void dispose() {
    if (!_draftClosed) {
      DraftStorageService.instance.cancelScheduled('reproductive_record');
      final snapshot = _buildDraftData();
      if (snapshot != null) {
        DraftStorageService.instance.saveDraft('reproductive_record', snapshot);
      }
    }
    _observacionesController.dispose();
    _areteCriaController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogs() async {
    final finca = await LocalDatabase.instance.getFinca();
    List<Map<String, dynamic>> animales = [];
    List<Map<String, dynamic>> historial = [];
    
    if (finca != null) {
      animales = await LocalDatabase.instance.getAnimalesByFinca(finca['id'] as String);
      historial = await LocalDatabase.instance.getTodosRegistrosReproductivos(finca['id'] as String);
    }

    setState(() {
      _historialEventos = historial;
      // Filtrar hembras y machos
      _vacas = animales.where((a) => (a['sexo'] == 'Hembra' || a['sexo'] == 1)).toList();
      _toros = animales.where((a) => (a['sexo'] == 'Macho' || a['sexo'] == 2)).toList();
      
      if (widget.initialAnimalId != null) {
        try {
          final vacaMatch = _vacas.where((v) => v['id'] == widget.initialAnimalId);
          if (vacaMatch.isNotEmpty) {
            _selectedVaca = vacaMatch.first;
            _fetchVacaContext(_selectedVaca!['id'] as String);
          } else {
            final toroMatch = _toros.where((t) => t['id'] == widget.initialAnimalId);
            if (toroMatch.isNotEmpty) {
              _selectedToro = toroMatch.first;
              _selectedTipoEvento = 'Monta'; // Asumir monta si se pre-selecciona toro
            }
          }
        } catch (_) {}
      }
      _isLoading = false;
    });
    await _loadDraft();
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  void _recalcularDiasAbiertos() {
    if (_ultimoPartoVaca != null) {
      final fParto = DateTime.tryParse(_ultimoPartoVaca!['fecha_evento']?.toString() ?? '');
      if (fParto != null) {
        _diasAbiertosCalculados = _fechaEvento.difference(fParto).inDays;
      }
    } else {
      _diasAbiertosCalculados = null;
    }
  }

  String? _ultimoServicioToroId;

  Future<void> _fetchVacaContext(String vacaId) async {
    final ultimoParto = await LocalDatabase.instance.getUltimoParto(vacaId);
    final eventos = await LocalDatabase.instance.getRegistrosReproductivosByAnimal(vacaId);
    String? ultimoToroId;
    for (final ev in eventos) {
      final tipo = ev['tipo_evento']?.toString();
      final tid = ev['toro_id']?.toString();
      if ((tipo == 'Inseminación' || tipo == 'Monta') && tid != null && tid.isNotEmpty) {
        ultimoToroId = tid;
        break;
      }
    }
    if (!mounted) return;
    setState(() {
      _ultimoPartoVaca = ultimoParto;
      _ultimoServicioToroId = ultimoToroId;
      _recalcularDiasAbiertos();
    });
  }

  String? _detectarRiesgoConsanguinidad() {
    final vaca = _selectedVaca;
    final toro = _selectedToro;
    if (vaca == null || toro == null) return null;

    final vacaId = vaca['id']?.toString();
    final toroId = toro['id']?.toString();
    final vacaMadre = vaca['madre_id']?.toString();
    final vacaPadre = vaca['padre_id']?.toString();
    final toroMadre = toro['madre_id']?.toString();
    final toroPadre = toro['padre_id']?.toString();

    if (vacaPadre != null && vacaPadre.isNotEmpty && vacaPadre == toroId) {
      return 'Padre e hija: el toro seleccionado figura como padre directo de esta vaca.';
    }
    if (toroMadre != null && toroMadre.isNotEmpty && toroMadre == vacaId) {
      return 'Madre e hijo: la vaca seleccionada figura como madre directa de este toro.';
    }
    if (vacaMadre != null && vacaMadre.isNotEmpty && vacaMadre == toroMadre &&
        vacaPadre != null && vacaPadre.isNotEmpty && vacaPadre == toroPadre) {
      return 'Hermanos completos: la vaca y el toro comparten la misma madre y el mismo padre.';
    }
    if (vacaMadre != null && vacaMadre.isNotEmpty && vacaMadre == toroMadre) {
      return 'Medios hermanos maternos: la vaca y el toro comparten la misma madre.';
    }
    if (vacaPadre != null && vacaPadre.isNotEmpty && vacaPadre == toroPadre) {
      return 'Medios hermanos paternos: la vaca y el toro comparten el mismo padre.';
    }
    return null;
  }

  Future<void> _loadDraft() async {
    final draft = await DraftStorageService.instance.getDraft('reproductive_record');
    if (draft != null) {
      setState(() {
        _observacionesController.text = draft['observaciones'] ?? '';
        _selectedTipoEvento = draft['tipo_evento'];
        if (draft['vaca_id'] != null && _vacas.isNotEmpty) {
          final match = _vacas.firstWhere((v) => v['id'] == draft['vaca_id'], orElse: () => {});
          if (match.isNotEmpty) _selectedVaca = match;
        }
        if (draft['toro_id'] != null && _toros.isNotEmpty) {
          final match = _toros.firstWhere((t) => t['id'] == draft['toro_id'], orElse: () => {});
          if (match.isNotEmpty) _selectedToro = match;
        }
      });
      DraftStorageService.instance.cancelScheduled('reproductive_record');
      if (mounted) {
        final savedAt = DateTime.tryParse(draft['saved_at']?.toString() ?? '');
        final horaStr = savedAt != null
            ? '${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}'
            : 'reciente';
        AppNotificationService.info(
          context,
          'Borrador restaurado ($horaStr)',
          subtitle: 'Se recuperó el evento reproductivo en curso.',
        );
      }
    }
  }

  Map<String, dynamic>? _buildDraftData() {
    if (!_isFormDirty()) return null;
    return {
      'vaca_id': _selectedVaca?['id'],
      'toro_id': _selectedToro?['id'],
      'tipo_evento': _selectedTipoEvento,
      'observaciones': _observacionesController.text,
      'saved_at': DateTime.now().toIso8601String(),
    };
  }

  void _scheduleDraft() {
    if (_draftClosed) return;
    DraftStorageService.instance.scheduleSave('reproductive_record', _buildDraftData);
  }

  Future<void> _saveCurrentDraft() async {
    final data = _buildDraftData();
    if (data == null) return;
    await DraftStorageService.instance.saveDraft('reproductive_record', data);
  }

  bool _isFormDirty() {
    return _selectedVaca != null || _selectedTipoEvento != null || _observacionesController.text.isNotEmpty;
  }

  Future<bool> _confirmDiscardOrSaveDraft() async {
    if (!_isFormDirty()) return true;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desea salir?'),
        content: const Text('Tiene un registro reproductivo en curso. ¿Qué desea hacer con su borrador?'),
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
      DraftStorageService.instance.cancelScheduled('reproductive_record');
      await DraftStorageService.instance.clearDraft('reproductive_record');
      return true;
    } else if (result == 'save') {
      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('reproductive_record');
      return true;
    }
    return false;
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _fechaEvento,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      locale: const Locale('es', 'ES'),
      fieldHintText: 'dd/mm/aaaa',
      fieldLabelText: 'Fecha del evento (dd/mm/aaaa)',
      errorFormatText: 'Usa el formato dd/mm/aaaa (ej: 20/05/2022)',
      errorInvalidText: 'Fecha fuera del rango permitido',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: IosTheme.primaryEmerald, // Verde mate
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _fechaEvento) {
      setState(() {
        _fechaEvento = picked;
        _recalcularDiasAbiertos();
      });
    }
  }

  Future<void> _guardarRegistro() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedVaca == null) {
      AppNotificationService.warning(context, 'Selecciona una vaca');
      return;
    }
    if (_selectedTipoEvento == null) {
      AppNotificationService.warning(context, 'Selecciona el tipo de evento');
      return;
    }

    final usuarioId = context.read<AuthProvider>().usuarioId ?? 'local_user';
    setState(() => _isSaving = true);

    try {
      final registro = {
        'id': IdGenerator.forRecord(usuarioId, 'registro_reproductivo'),
        'animal_id': _selectedVaca!['id'],
        'tipo_evento': _selectedTipoEvento,
        'fecha_evento': _fechaEvento.toIso8601String(),
        'toro_id': _selectedToro?['id'],
        'observaciones': _selectedTipoEvento == 'Parto'
            ? 'Parto registrado. Crías: $_cantidadCrias. Sexo: ${_sexoCria == 1 ? 'Hembra' : 'Macho'}. Arete: ${_areteCriaController.text.trim().isNotEmpty ? _areteCriaController.text.trim() : 'Auto'}. ${_observacionesController.text.trim()}'
            : _observacionesController.text.trim(),
        'created_at': DateTime.now().toIso8601String(),
        'is_deleted': 0,
        'is_synced': 0, // Pendiente de sincronizar
      };

      await LocalDatabase.instance.insertRegistroReproductivo(registro);

      // Si es un Parto, crear e ingresar automáticamente la nueva cría en el censo (verificando arete único)
      if (_selectedTipoEvento == 'Parto') {
        final fincaIdVaca = _selectedVaca!['finca_id'] as String;
        final areteIngresado = _areteCriaController.text.trim();
        for (int i = 0; i < _cantidadCrias; i++) {
          String areteCandidato = areteIngresado.isNotEmpty
              ? (i == 0 ? areteIngresado : '$areteIngresado-${i + 1}')
              : 'CRIA-${_selectedVaca!['identificacion']}-${i + 1}';

          int sufijo = i + 1;
          while (await LocalDatabase.instance.existeIdentificacion(fincaIdVaca, areteCandidato)) {
            sufijo++;
            areteCandidato = areteIngresado.isNotEmpty
                ? '$areteIngresado-$sufijo'
                : 'CRIA-${_selectedVaca!['identificacion']}-$sufijo';
          }

          final idCria = IdGenerator.forAnimal(usuarioId, areteCandidato);
          final nuevaCria = {
            'id': idCria,
            'finca_id': fincaIdVaca,
            'raza_id': _selectedVaca!['raza_id'],
            'identificacion': areteCandidato,
            'sexo': _sexoCria,
            'fecha_nacimiento': _fechaEvento.toIso8601String(),
            'estado': 1, // Sana
            'madre_id': _selectedVaca!['id'],
            'padre_id': _selectedToro?['id'] ?? _ultimoServicioToroId,
            'created_at': DateTime.now().toIso8601String(),
            'is_deleted': 0,
            'is_synced': 0,
          };
          await LocalDatabase.instance.insertAnimal(nuevaCria);
        }
      }

      _draftClosed = true;
      DraftStorageService.instance.cancelScheduled('reproductive_record');
      await DraftStorageService.instance.clearDraft('reproductive_record');

      if (!mounted) return;
      AppNotificationService.success(
        context,
        _selectedTipoEvento == 'Parto'
            ? '¡Parto guardado y nueva cría añadida al hato!'
            : 'Evento reproductivo guardado correctamente',
      );
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/dashboard');
      }
    } catch (e) {
      if (!mounted) return;
      AppNotificationService.error(
        context,
        'Error al guardar evento',
        subtitle: e.toString(),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: IosTheme.primaryEmerald),
        ),
      );
    }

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
        backgroundColor: Colors.grey[50],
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
          title: const Text('Registro Reproductivo', style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: IosTheme.primaryEmerald,
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              tooltip: 'Escanear arete',
              onPressed: () async {
                final scannedTag = await context.push<String>('/qr_scanner');
                if (!context.mounted) return;
                if (scannedTag != null && scannedTag.isNotEmpty && _vacas.isNotEmpty) {
                  try {
                    final match = _vacas.firstWhere(
                      (v) => QRScannerScreen.matchesAnimal(v, scannedTag),
                    );
                    setState(() => _selectedVaca = match);
                    _fetchVacaContext(match['id'] as String);
                    _scheduleDraft();
                  } catch (_) {
                    AppNotificationService.warning(
                      context,
                      'Vaca no encontrada',
                      subtitle: 'El código escaneado no corresponde a una hembra de esta finca.',
                    );
                  }
                }
              },
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Selector de Pestaña iOS
              IosSegmentedControl<int>(
                groupValue: _selectedSegment,
                children: {
                  0: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('Nuevo Registro',
                        style: IosTheme.callout.copyWith(fontWeight: FontWeight.bold)),
                  ),
                  1: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('Historial & Seguimiento',
                        style: IosTheme.callout.copyWith(fontWeight: FontWeight.bold)),
                  ),
                },
                onValueChanged: (val) {
                  if (val != null) setState(() => _selectedSegment = val);
                },
              ),
              const SizedBox(height: 20),

              if (_selectedSegment == 0) ...[
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 0. Banner de Guía Visual e Inclusiva
                      Container(
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6F2),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFC3DFD0)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: const BoxDecoration(
                                color: Color(0xFFEFF6F2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.info_outline_rounded, color: IosTheme.primaryEmerald, size: 24),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Guía Fácil de Registro',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: IosTheme.primaryEmerald),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    '1. Busca la vaca • 2. Elige el evento • 3. Selecciona la fecha. Si es Parto, asigna el sexo y arete de la cría.',
                                    style: TextStyle(fontSize: 12, color: IosTheme.primaryEmerald),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

              // 1. Selección de Vaca
              const Text(
                'Vaca a registrar',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              DropdownSearch<Map<String, dynamic>>(
                items: _vacas,
                itemAsString: (v) => '${v['identificacion']} — Hembra',
                selectedItem: _selectedVaca,
                onChanged: (val) {
                  setState(() => _selectedVaca = val);
                  if (val != null) {
                    _fetchVacaContext(val['id'] as String);
                  } else {
                    setState(() {
                      _ultimoPartoVaca = null;
                      _diasAbiertosCalculados = null;
                    });
                  }
                  _scheduleDraft();
                },
                dropdownDecoratorProps: DropDownDecoratorProps(
                  dropdownSearchDecoration: InputDecoration(
                    hintText: 'Seleccione o busque una vaca...',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: const Icon(Icons.tag, color: Colors.grey),
                  ),
                ),
                popupProps: const PopupProps.menu(
                  showSearchBox: true,
                  searchFieldProps: TextFieldProps(
                    decoration: InputDecoration(
                      hintText: 'Buscar por arete...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
              ),

              // Contexto Inteligente de la Vaca (Días Posparto / Abiertos y Último Parto)
              if (_diasAbiertosCalculados != null && _diasAbiertosCalculados! >= 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _diasAbiertosCalculados! <= 110 ? const Color(0xFFEFF6F2) : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _diasAbiertosCalculados! <= 110 ? const Color(0xFFC3DFD0) : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _diasAbiertosCalculados! <= 110 ? Icons.check_circle : Icons.schedule,
                        size: 16,
                        color: _diasAbiertosCalculados! <= 110 ? IosTheme.primaryEmerald : Colors.orange.shade800,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Días posparto (abiertos): $_diasAbiertosCalculados días ${_diasAbiertosCalculados! <= 110 ? "(Rango óptimo zootécnico)" : "(Alerta: periodo abierto prolongado)"}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _diasAbiertosCalculados! <= 110 ? IosTheme.primaryEmerald : Colors.brown.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),

              // 2. Tipo de Evento (Selector Táctil Rápido)
              const Text(
                'Tipo de Evento Reproductivo',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildEventoChip('Inseminación', Icons.biotech_rounded, IosTheme.systemTeal),
                  _buildEventoChip('Monta', CupertinoIcons.bolt_fill, IosTheme.systemBlue),
                  _buildEventoChip('Preñez', CupertinoIcons.heart_fill, IosTheme.systemRed),
                  _buildEventoChip('Parto', Icons.event_available_rounded, IosTheme.darkEmerald),
                  _buildEventoChip('Celo', CupertinoIcons.flame_fill, IosTheme.systemOrange),
                  _buildEventoChip('Aborto', CupertinoIcons.exclamationmark_triangle_fill, IosTheme.systemRed),
                ],
              ),
              if (_selectedTipoEvento == null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(
                    'Por favor toca un evento para continuar',
                    style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 24),

              // 3. Fecha del Evento
              const Text(
                'Fecha del Evento',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: () => _selectDate(context),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade400),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, color: Colors.grey),
                      const SizedBox(width: 12),
                      Text(
                        '${_fechaEvento.day.toString().padLeft(2, '0')}/${_fechaEvento.month.toString().padLeft(2, '0')}/${_fechaEvento.year}',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Calculadora Obstétrica Bovina Automática ────────
              if (_selectedTipoEvento == 'Inseminación' || _selectedTipoEvento == 'Monta') ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF4F9),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: IosTheme.systemBlue.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.calendar_month_rounded, color: IosTheme.systemBlue, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'CALCULADORA OBSTÉTRICA BOVINA',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: IosTheme.systemBlue, letterSpacing: 0.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Fecha Probable de Parto (+283d)', style: TextStyle(fontSize: 12, color: Colors.black54)),
                                Text(
                                  _formatDate(_fechaEvento.add(const Duration(days: ZootecniaHelper.diasGestacionBovina))),
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: IosTheme.systemBlue),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text('Palpado / Confirmación (+45d)', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: Colors.black54)),
                                Text(
                                  _formatDate(_fechaEvento.add(const Duration(days: 45))),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: IosTheme.systemBlue),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Divider(height: 10, color: Color(0xFFCBD5E1)),
                      Row(
                        children: [
                          const Icon(Icons.pause_circle_outline, size: 14, color: IosTheme.systemBlue),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Secado sugerido: ${_formatDate(_fechaEvento.add(const Duration(days: 223)))} (60d antes de parir)',
                              style: const TextStyle(fontSize: 12, color: IosTheme.systemBlue, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),

              // 4. Toro (Opcional, solo si es Inseminación o Monta)
              if (_selectedTipoEvento == 'Inseminación' || _selectedTipoEvento == 'Monta') ...[
                const Text(
                  'Toro (Semental)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 8),
                DropdownSearch<Map<String, dynamic>>(
                  items: _toros,
                  itemAsString: (t) => '${t['identificacion']} - Macho',
                  selectedItem: _selectedToro,
                  onChanged: (val) {
                    setState(() => _selectedToro = val);
                    _scheduleDraft();
                  },
                  dropdownDecoratorProps: DropDownDecoratorProps(
                    dropdownSearchDecoration: InputDecoration(
                      hintText: 'Seleccione el toro (opcional)...',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      prefixIcon: const Icon(Icons.male, color: IosTheme.systemBlue),
                    ),
                  ),
                  popupProps: const PopupProps.menu(
                    showSearchBox: true,
                  ),
                ),
                if (_detectarRiesgoConsanguinidad() != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFCA5A5), width: 1.5),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(0xFFDC2626),
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Alerta de Consanguinidad',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: Color(0xFF991B1B),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _detectarRiesgoConsanguinidad()!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF7F1D1D),
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],

              // 4.1 Campos de Parto (Datos de la Cría Naciendo)
              if (_selectedTipoEvento == 'Parto') ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6F2),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFC3DFD0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.event_available_rounded, color: IosTheme.primaryEmerald),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Detalles del Nacimiento (Cría)',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: IosTheme.primaryEmerald),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Cantidad de crías
                      const Text('Cantidad de Crías', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('1 (Monoparto)'),
                              selected: _cantidadCrias == 1,
                              onSelected: (val) => setState(() => _cantidadCrias = 1),
                              selectedColor: IosTheme.primaryEmerald,
                              labelStyle: TextStyle(color: _cantidadCrias == 1 ? Colors.white : Colors.black),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('2 (Mellizos)'),
                              selected: _cantidadCrias == 2,
                              onSelected: (val) => setState(() => _cantidadCrias = 2),
                              selectedColor: IosTheme.primaryEmerald,
                              labelStyle: TextStyle(color: _cantidadCrias == 2 ? Colors.white : Colors.black),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Sexo de la cría
                      const Text('Sexo de la Cría', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              avatar: Icon(
                                Icons.female,
                                size: 18,
                                color: _sexoCria == 1 ? Colors.white : Colors.pink.shade700,
                              ),
                              label: const Text('Hembra'),
                              selected: _sexoCria == 1,
                              onSelected: (val) => setState(() => _sexoCria = 1),
                              selectedColor: Colors.pink.shade600,
                              labelStyle: TextStyle(color: _sexoCria == 1 ? Colors.white : Colors.black),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ChoiceChip(
                              avatar: Icon(
                                Icons.male,
                                size: 18,
                                color: _sexoCria == 2 ? Colors.white : Colors.blue.shade700,
                              ),
                              label: const Text('Macho'),
                              selected: _sexoCria == 2,
                              onSelected: (val) => setState(() => _sexoCria = 2),
                              selectedColor: Colors.blue.shade600,
                              labelStyle: TextStyle(color: _sexoCria == 2 ? Colors.white : Colors.black),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Arete de la Cría
                      const Text('Arete / Identificación de la Cría', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _areteCriaController,
                        decoration: InputDecoration(
                          hintText: 'Ej. ARETE-CRIA-105',
                          helperText: 'Si se deja en blanco, la app asignará un arete automático.',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          prefixIcon: const Icon(Icons.tag, color: IosTheme.primaryEmerald),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 5. Observaciones
              const Text(
                'Observaciones',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _observacionesController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Ej. Detalles adicionales sobre el evento...',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 40),

              // Botón Guardar
              SizedBox(
                height: 55,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _guardarRegistro,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: IosTheme.primaryEmerald,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 2,
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: Text(
                    _isSaving ? 'Guardando...' : 'Guardar Registro',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ] else ...[
        _buildHistorialSeguimientoView(),
      ],
    ],
  ),
),
),
);
}

  Widget _buildHistorialSeguimientoView() {
    if (_historialEventos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            children: [
              const Icon(CupertinoIcons.doc_plaintext, size: 48, color: IosTheme.labelSecondary),
              const SizedBox(height: 12),
              Text('Sin historial reproductivo', style: IosTheme.title3),
              const SizedBox(height: 4),
              Text(
                'Registra un celo, inseminación o monta para comenzar el seguimiento.',
                textAlign: TextAlign.center,
                style: IosTheme.subheadline,
              ),
            ],
          ),
        ),
      );
    }

    final hoy = DateTime.now();

    // Identificar el evento más reciente por cada vaca (_historialEventos viene ordenado por fecha_evento DESC)
    final Map<String, String> ultimoEventoIdPorVaca = {};
    final Map<String, List<Map<String, dynamic>>> eventosPorVaca = {};
    for (final ev in _historialEventos) {
      final aId = ev['animal_id'] as String?;
      final evId = ev['id'] as String?;
      if (aId != null && evId != null) {
        ultimoEventoIdPorVaca.putIfAbsent(aId, () => evId);
        eventosPorVaca.putIfAbsent(aId, () => []).add(ev);
      }
    }

    final eventosFiltrados = _historialEventos.where((item) {
      if (_filtroHistorial == 'TODOS') return true;
      return item['tipo_evento'] == _filtroHistorial;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Filtro por tipo de evento
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['TODOS', 'Inseminación', 'Monta', 'Preñez', 'Parto'].map((tipo) {
              final selected = _filtroHistorial == tipo;
              return Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: ChoiceChip(
                  label: Text(tipo),
                  selected: selected,
                  selectedColor: IosTheme.systemGreen,
                  labelStyle: TextStyle(color: selected ? Colors.white : Colors.black87, fontWeight: FontWeight.bold),
                  onSelected: (val) {
                    if (val) setState(() => _filtroHistorial = tipo);
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),

        if (eventosFiltrados.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                'No hay eventos registrados bajo el filtro "$_filtroHistorial"',
                style: IosTheme.subheadline,
              ),
            ),
          )
        else
          ...eventosFiltrados.map((item) {
            final fechaEvento = DateTime.tryParse(item['fecha_evento'] ?? '') ?? hoy;
            final diasTranscurridos = hoy.difference(fechaEvento).inDays;
            final tipo = item['tipo_evento'] as String? ?? 'Evento';
            final arete = item['animal_identificacion'] ?? 'Bovino';
            final animalId = item['animal_id'] as String? ?? '';
            final esUltimoEventoDeVaca = ultimoEventoIdPorVaca[animalId] == item['id'];

            Color colorBadge = IosTheme.systemGreen;
            IconData iconData = CupertinoIcons.heart_fill;
            Widget? accionSeguimiento;

            if (tipo == 'Inseminación' || tipo == 'Monta') {
              colorBadge = IosTheme.systemTeal;
              iconData = CupertinoIcons.bolt_fill;
              if (esUltimoEventoDeVaca) {
                final diasFaltantesPalpacion = 45 - diasTranscurridos;
                accionSeguimiento = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: IosTheme.systemTeal.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            diasFaltantesPalpacion > 0 ? CupertinoIcons.timer : CupertinoIcons.bell_fill,
                            size: 16,
                            color: IosTheme.systemTeal,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              diasFaltantesPalpacion > 0
                                  ? 'Faltan $diasFaltantesPalpacion días para Palpación (45d)'
                                  : '¡Listo para Palpación! (45 días cumplidos)',
                              style: IosTheme.footnote.copyWith(
                                fontWeight: FontWeight.bold,
                                color: IosTheme.systemTeal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    IosPrimaryButton(
                      text: 'Confirmar Preñez (Palpar)',
                      icon: CupertinoIcons.checkmark_seal_fill,
                      backgroundColor: IosTheme.systemTeal,
                      onPressed: () {
                        final vacaMatch = _vacas.where((v) => v['id'] == item['animal_id']);
                        setState(() {
                          if (vacaMatch.isNotEmpty) _selectedVaca = vacaMatch.first;
                          _selectedTipoEvento = 'Preñez';
                          _selectedSegment = 0;
                        });
                      },
                    ),
                  ],
                );
              }
            } else if (tipo == 'Preñez') {
              colorBadge = IosTheme.systemOrange;
              iconData = CupertinoIcons.star_fill;
              if (esUltimoEventoDeVaca) {
                // Buscar el último servicio (Inseminación/Monta) anterior a esta palpación y posterior a cualquier Parto/Aborto
                DateTime fechaBaseServicio = fechaEvento;
                final listaVaca = eventosPorVaca[animalId] ?? [];
                bool encontradoActual = false;
                for (final prev in listaVaca) {
                  if (prev['id'] == item['id']) {
                    encontradoActual = true;
                    continue;
                  }
                  if (!encontradoActual) continue;
                  final prevTipo = (prev['tipo_evento'] as String? ?? '').toLowerCase();
                  if (prevTipo.contains('parto') || prevTipo.contains('aborto')) break;
                  if (prevTipo.contains('insemin') || prevTipo.contains('monta')) {
                    final prevFecha = DateTime.tryParse(prev['fecha_evento'] ?? '');
                    if (prevFecha != null) {
                      final diff = fechaEvento.difference(prevFecha).inDays;
                      if (diff >= 0 && diff <= 280) {
                        fechaBaseServicio = prevFecha;
                        break;
                      }
                    }
                  }
                }
                final diasGestacionReal = hoy.difference(fechaBaseServicio).inDays;
                final diasRestantesParto = 283 - diasGestacionReal;
                accionSeguimiento = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: IosTheme.systemOrange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            diasRestantesParto > 0 ? CupertinoIcons.heart_circle_fill : CupertinoIcons.exclamationmark_circle_fill,
                            size: 18,
                            color: IosTheme.systemOrange,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              diasRestantesParto > 0
                                  ? 'Gestando ($diasGestacionReal d): Faltan $diasRestantesParto días para el parto'
                                  : '¡Parto Inminente / Cumplido ($diasGestacionReal d de gestación)!',
                              style: IosTheme.footnote.copyWith(
                                fontWeight: FontWeight.bold,
                                color: IosTheme.systemOrange,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    IosPrimaryButton(
                      text: 'Registrar Nacimiento / Parto',
                      icon: Icons.event_available_rounded,
                      backgroundColor: IosTheme.systemGreen,
                      onPressed: () {
                        final vacaMatch = _vacas.where((v) => v['id'] == item['animal_id']);
                        setState(() {
                          if (vacaMatch.isNotEmpty) _selectedVaca = vacaMatch.first;
                          _selectedTipoEvento = 'Parto';
                          _selectedSegment = 0;
                        });
                      },
                    ),
                  ],
                );
              }
            } else if (tipo == 'Parto') {
              colorBadge = IosTheme.systemGreen;
              iconData = Icons.event_available_rounded;
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              child: IosGlassContainer(
                blur: false,
                padding: const EdgeInsets.all(16),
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
                                  color: colorBadge.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(iconData, color: colorBadge, size: 18),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Arete #$arete', style: IosTheme.headline),
                                    Text(
                                      '${fechaEvento.day}/${fechaEvento.month}/${fechaEvento.year} • Hace $diasTranscurridos días',
                                      style: IosTheme.footnote,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IosBadge(
                              label: tipo,
                              color: colorBadge,
                            ),
                            IconButton(
                              icon: Icon(Icons.delete_outline, color: Colors.red.shade600, size: 20),
                              tooltip: 'Anular registro',
                              onPressed: () async {
                                final regId = item['id'] as String?;
                                if (regId == null) return;
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('¿Anular evento reproductivo?'),
                                    content: const Text(
                                      'Este registro dejará de contarse en los indicadores reproductivos.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: const Text('Cancelar'),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: const Text('Anular', style: TextStyle(color: Colors.white)),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await LocalDatabase.instance.anularRegistroReproductivo(regId);
                                  await _loadCatalogs();
                                  if (_selectedVaca != null && mounted) {
                                    await _fetchVacaContext(_selectedVaca!['id'] as String);
                                  }
                                }
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (item['observaciones'] != null && (item['observaciones'] as String).isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        item['observaciones'],
                        style: IosTheme.subheadline,
                      ),
                    ],
                    if (accionSeguimiento != null) accionSeguimiento,
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildEventoChip(String tipo, IconData icon, Color accentColor) {
    final isSelected = _selectedTipoEvento == tipo;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _selectedTipoEvento = tipo;
          if (tipo != 'Inseminación' && tipo != 'Monta') {
            _selectedToro = null;
          }
        });
        _scheduleDraft();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? accentColor : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? accentColor : Colors.grey.shade300,
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? Colors.white : accentColor,
            ),
            const SizedBox(width: 8),
            Text(
              tipo,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.black87,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
