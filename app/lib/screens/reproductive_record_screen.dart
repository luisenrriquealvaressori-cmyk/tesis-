import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:uuid/uuid.dart';
import '../data/local_database.dart';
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
  final _uuid = const Uuid();

  int _selectedSegment = 0; // 0 = Nuevo Registro, 1 = Historial & Seguimiento
  List<Map<String, dynamic>> _historialEventos = [];
  String _filtroHistorial = 'TODOS';

  // Catálogos desde SQLite
  List<Map<String, dynamic>> _vacas = [];
  List<Map<String, dynamic>> _toros = [];
  
  final List<String> _tiposEvento = [
    'Celo',
    'Inseminación',
    'Monta',
    'Preñez',
    'Parto',
    'Aborto'
  ];

  // Selecciones
  Map<String, dynamic>? _selectedVaca;
  Map<String, dynamic>? _selectedToro;
  String? _selectedTipoEvento;
  DateTime _fechaEvento = DateTime.now();

  // Campos específicos de Parto (Cría)
  int _cantidadCrias = 1;
  int _sexoCria = 1; // 1 = Hembra, 2 = Macho

  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadCatalogs();
  }

  @override
  void dispose() {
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
    }
  }

  Future<void> _saveCurrentDraft() async {
    if (_selectedVaca == null && _selectedTipoEvento == null && _observacionesController.text.isEmpty) return;
    await DraftStorageService.instance.saveDraft('reproductive_record', {
      'vaca_id': _selectedVaca?['id'],
      'toro_id': _selectedToro?['id'],
      'tipo_evento': _selectedTipoEvento,
      'observaciones': _observacionesController.text,
    });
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
      await DraftStorageService.instance.clearDraft('reproductive_record');
      return true;
    } else if (result == 'save') {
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
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF16A34A), // Verde
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _fechaEvento) {
      setState(() {
        _fechaEvento = picked;
      });
    }
  }

  Future<void> _guardarRegistro() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedVaca == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, selecciona una vaca')),
      );
      return;
    }
    if (_selectedTipoEvento == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, selecciona el tipo de evento')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final registro = {
        'id': _uuid.v4(),
        'animal_id': _selectedVaca!['id'],
        'tipo_evento': _selectedTipoEvento,
        'fecha_evento': _fechaEvento.toIso8601String(),
        'toro_id': _selectedToro?['id'],
        'observaciones': _selectedTipoEvento == 'Parto'
            ? 'Parto registrado. Crías: $_cantidadCrias. Sexo: ${_sexoCria == 1 ? 'Hembra' : 'Macho'}. Arete: ${_areteCriaController.text.trim().isNotEmpty ? _areteCriaController.text.trim() : 'Auto'}. ${_observacionesController.text.trim()}'
            : _observacionesController.text.trim(),
        'is_synced': 0, // Pendiente de sincronizar
      };

      await LocalDatabase.instance.insertRegistroReproductivo(registro);

      // Si es un Parto, crear e ingresar automáticamente la nueva cría en el censo
      if (_selectedTipoEvento == 'Parto') {
        for (int i = 0; i < _cantidadCrias; i++) {
          final idCria = _uuid.v4();
          final areteIngresado = _areteCriaController.text.trim();
          final areteFinal = areteIngresado.isNotEmpty
              ? (i == 0 ? areteIngresado : '$areteIngresado-B')
              : 'CRIA-${_selectedVaca!['identificacion']}-${(i + 1)}';

          final nuevaCria = {
            'id': idCria,
            'finca_id': _selectedVaca!['finca_id'],
            'raza_id': _selectedVaca!['raza_id'],
            'identificacion': areteFinal,
            'sexo': _sexoCria,
            'fecha_nacimiento': _fechaEvento.toIso8601String(),
            'estado': 1, // Sana
            'created_at': DateTime.now().toIso8601String(),
            'is_deleted': 0,
            'is_synced': 0,
          };
          await LocalDatabase.instance.insertAnimal(nuevaCria);
        }
      }

      await DraftStorageService.instance.clearDraft('reproductive_record');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_selectedTipoEvento == 'Parto'
              ? '¡Parto guardado y nueva cría añadida al hato exitosamente!'
              : 'Evento reproductivo guardado correctamente'),
          backgroundColor: Colors.green,
        ),
      );
      context.go('/');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al guardar: $e'),
          backgroundColor: Colors.red,
        ),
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
          child: CircularProgressIndicator(color: Color(0xFF16A34A)),
        ),
      );
    }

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
        backgroundColor: Colors.grey[50],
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
          title: const Text('Registro Reproductivo', style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF16A34A),
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              tooltip: 'Escanear arete',
              onPressed: () async {
                final scannedTag = await context.push<String>('/qr_scanner');
                if (scannedTag != null && scannedTag.isNotEmpty && _vacas.isNotEmpty) {
                  try {
                    final match = _vacas.firstWhere(
                      (v) => (v['identificacion'] as String? ?? '').toLowerCase() == scannedTag.toLowerCase(),
                    );
                    setState(() => _selectedVaca = match);
                  } catch (_) {}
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
                              child: const Icon(Icons.touch_app, color: Color(0xFF16A34A), size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'Guía Fácil de Registro',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF166534)),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    '1. Busca la vaca • 2. Elige el evento • 3. Selecciona la fecha. Si es Parto, asigna el sexo y arete de la cría.',
                                    style: TextStyle(fontSize: 12, color: Color(0xFF15803D)),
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
                itemAsString: (v) => '${v['identificacion']} - ${v['sexo']}',
                selectedItem: _selectedVaca,
                onChanged: (val) => setState(() => _selectedVaca = val),
                dropdownDecoratorProps: DropDownDecoratorProps(
                  dropdownSearchDecoration: InputDecoration(
                    hintText: 'Seleccione o busque una vaca...',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: const Icon(Icons.pets, color: Colors.grey),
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
              const SizedBox(height: 24),

              // 2. Tipo de Evento
              const Text(
                'Tipo de Evento',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedTipoEvento,
                hint: const Text('Seleccione el evento'),
                items: _tiposEvento.map((e) {
                  return DropdownMenuItem(value: e, child: Text(e));
                }).toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedTipoEvento = val;
                    // Resetear toro si no es aplicable
                    if (val != 'Inseminación' && val != 'Monta') {
                      _selectedToro = null;
                    }
                  });
                },
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.favorite, color: Colors.pink),
                ),
                validator: (value) => value == null ? 'Requerido' : null,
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
                  onChanged: (val) => setState(() => _selectedToro = val),
                  dropdownDecoratorProps: DropDownDecoratorProps(
                    dropdownSearchDecoration: InputDecoration(
                      hintText: 'Seleccione el toro (opcional)...',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      prefixIcon: const Icon(Icons.male, color: Colors.blue),
                    ),
                  ),
                  popupProps: const PopupProps.menu(
                    showSearchBox: true,
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 4.1 Campos de Parto (Datos de la Cría Naciendo)
              if (_selectedTipoEvento == 'Parto') ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.child_care, color: Color(0xFF16A34A)),
                          SizedBox(width: 8),
                          Text(
                            'Detalles del Nacimiento (Cría)',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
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
                              selectedColor: const Color(0xFF16A34A),
                              labelStyle: TextStyle(color: _cantidadCrias == 1 ? Colors.white : Colors.black),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('2 (Mellizos)'),
                              selected: _cantidadCrias == 2,
                              onSelected: (val) => setState(() => _cantidadCrias = 2),
                              selectedColor: const Color(0xFF16A34A),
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
                              label: const Text('♀ Hembra'),
                              selected: _sexoCria == 1,
                              onSelected: (val) => setState(() => _sexoCria = 1),
                              selectedColor: Colors.pink.shade600,
                              labelStyle: TextStyle(color: _sexoCria == 1 ? Colors.white : Colors.black),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('♂ Macho'),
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
                          prefixIcon: const Icon(Icons.style, color: Colors.green),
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
                    backgroundColor: const Color(0xFF16A34A),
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

            Color colorBadge = IosTheme.systemGreen;
            IconData iconData = CupertinoIcons.heart_fill;
            Widget? accionSeguimiento;

            if (tipo == 'Inseminación' || tipo == 'Monta') {
              colorBadge = IosTheme.systemTeal;
              iconData = CupertinoIcons.bolt_fill;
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
                        const Icon(CupertinoIcons.timer, size: 16, color: IosTheme.systemTeal),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            diasFaltantesPalpacion > 0
                                ? 'Faltan $diasFaltantesPalpacion días para Palpación (45d)'
                                : '⚠️ ¡Listo para Palpación! (45 días cumplidos)',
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
            } else if (tipo == 'Preñez') {
              colorBadge = IosTheme.systemOrange;
              iconData = CupertinoIcons.star_fill;
              final diasRestantesParto = 283 - diasTranscurridos;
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
                        const Icon(CupertinoIcons.heart_circle_fill, size: 18, color: IosTheme.systemOrange),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            diasRestantesParto > 0
                                ? 'Gestando: Faltan $diasRestantesParto días para el parto'
                                : '🚨 ¡Parto Inminente Cumplido!',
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
                    icon: CupertinoIcons.sparkles,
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
            } else if (tipo == 'Parto') {
              colorBadge = IosTheme.systemGreen;
              iconData = CupertinoIcons.sparkles;
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              child: IosGlassContainer(
                padding: const EdgeInsets.all(16),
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
                                color: colorBadge.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(iconData, color: colorBadge, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Arete #$arete', style: IosTheme.headline),
                                Text(
                                  '${fechaEvento.day}/${fechaEvento.month}/${fechaEvento.year} • Hace $diasTranscurridos días',
                                  style: IosTheme.footnote,
                                ),
                              ],
                            ),
                          ],
                        ),
                        IosBadge(
                          label: tipo,
                          color: colorBadge,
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
}
