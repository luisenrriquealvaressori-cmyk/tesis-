import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import '../data/local_database.dart';
import '../data/catalog_seeder.dart';
import '../providers/auth_provider.dart';
import '../utils/id_generator.dart';
import '../widgets/custom_app_bar.dart';
import '../widgets/notification_service.dart';
import '../services/draft_storage_service.dart';

class FarmSetupScreen extends StatefulWidget {
  const FarmSetupScreen({super.key});

  @override
  State<FarmSetupScreen> createState() => _FarmSetupScreenState();
}

class _FarmSetupScreenState extends State<FarmSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  
  // Controladores de texto
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _farmNameController = TextEditingController(); // OPCIONAL
  final _comarcaController = TextEditingController();

  // Catálogos cargados desde SQLite
  List<Map<String, dynamic>> _departamentos = [];
  List<Map<String, dynamic>> _municipios = [];
  List<Map<String, dynamic>> _comarcas = [];

  // Selecciones actuales (IDs en String)
  String? _selectedDepartamentoId;
  String? _selectedMunicipioId;
  String? _selectedComarcaId;

  bool _isGettingLocation = false;
  bool _isSaving = false;
  bool _isLoadingCatalogs = true;
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _loadCatalogs();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _farmNameController.dispose();
    _comarcaController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogs() async {
    setState(() => _isLoadingCatalogs = true);
    final authProvider = context.read<AuthProvider>();
    final authNombre = authProvider.nombre;
    final token = authProvider.token;

    // Conectarse al servidor para descargar los catálogos maestros actualizados
    await CatalogSyncService.downloadAndCache(token);
    await CatalogSyncService.ensureBaseCatalogs();

    final deptos = await LocalDatabase.instance.getAll('departamentos');
    
    if (authNombre != null && authNombre.isNotEmpty) {
      _fullNameController.text = authNombre;
    }
    
    setState(() {
      _departamentos = deptos;
      _isLoadingCatalogs = false;
    });
    await _loadDraft();
  }

  Future<void> _loadDraft() async {
    final draft = await DraftStorageService.instance.getDraft('farm_setup');
    if (draft != null) {
      setState(() {
        if (_fullNameController.text.isEmpty && draft['fullName'] != null) {
          _fullNameController.text = draft['fullName'];
        }
        _phoneController.text = draft['phone'] ?? '';
        _farmNameController.text = draft['farmName'] ?? '';
        _comarcaController.text = draft['comarca'] ?? '';
        if (draft['deptoId'] != null) {
          _selectedDepartamentoId = draft['deptoId'];
          _onDepartamentoSelected(draft['deptoId']);
        }
      });
    }
  }

  Future<void> _saveCurrentDraft() async {
    if (_fullNameController.text.isEmpty && _farmNameController.text.isEmpty && _phoneController.text.isEmpty) return;
    await DraftStorageService.instance.saveDraft('farm_setup', {
      'fullName': _fullNameController.text,
      'phone': _phoneController.text,
      'farmName': _farmNameController.text,
      'comarca': _comarcaController.text,
      'deptoId': _selectedDepartamentoId,
      'muniId': _selectedMunicipioId,
    });
  }

  bool _isFormDirty() {
    return _fullNameController.text.isNotEmpty || _phoneController.text.isNotEmpty || _farmNameController.text.isNotEmpty || _comarcaController.text.isNotEmpty;
  }

  Future<bool> _confirmDiscardOrSaveDraft() async {
    if (!_isFormDirty()) return true;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desea salir?'),
        content: const Text('Tiene la configuración de finca en curso. ¿Qué desea hacer con su borrador?'),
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
      await DraftStorageService.instance.clearDraft('farm_setup');
      return true;
    } else if (result == 'save') {
      return true;
    }
    return false;
  }

  Future<void> _onDepartamentoSelected(String? deptoId) async {
    setState(() {
      _selectedDepartamentoId = deptoId;
      _selectedMunicipioId = null;
      _selectedComarcaId = null;
      _municipios = [];
      _comarcas = [];
    });
    if (deptoId != null) {
      final munis = await LocalDatabase.instance
          .getMunicipiosByDepartamento(deptoId);
      setState(() => _municipios = munis);
    }
  }

  Future<void> _onMunicipioSelected(String? muniId) async {
    setState(() {
      _selectedMunicipioId = muniId;
      _selectedComarcaId = null;
      _comarcas = [];
    });
    if (muniId != null) {
      final coms = await LocalDatabase.instance
          .getComarcasByMunicipio(muniId);
      setState(() => _comarcas = coms);
    }
  }

  Future<void> _captureLocation() async {
    setState(() => _isGettingLocation = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw Exception('Servicios de ubicación deshabilitados.');

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Permisos de ubicación denegados.');
        }
      }
      if (permission == LocationPermission.deniedForever) {
        throw Exception('Permisos de ubicación denegados permanentemente.');
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() => _currentPosition = position);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isGettingLocation = false);
    }
  }

  Future<void> _saveOnboardingAndFarm() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedMunicipioId == null) {
      AppNotificationService.warning(context,
        'Municipio requerido',
        subtitle: 'Selecciona el municipio de tu finca para continuar',
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      Map<String, dynamic>? selectedComarca;
      for (final c in _comarcas) {
        if (c['id'] == _selectedComarcaId) {
          selectedComarca = c;
          break;
        }
      }
      final comarcaText = selectedComarca?['nombre'] as String? ?? _comarcaController.text.trim();
      final municipioId = _selectedMunicipioId!;

      // 1. Si no estaba autenticado, registrar usuario
      if (!authProvider.isAuthenticated) {
        final registered = await authProvider.register(
          nombre: _fullNameController.text.trim(),
          telefono: _phoneController.text.trim(),
          clave: _passwordController.text.trim(),
          municipioId: municipioId,
          comarca: comarcaText,
        );

        if (!registered) {
          if (mounted) {
            AppNotificationService.error(
              context,
              'No se pudo registrar la cuenta',
              subtitle: authProvider.lastError ??
                  'Verifica tus datos o inicia sesión si ya tienes cuenta.',
            );
          }
          return;
        }
      }

      // 2. Definir Nombre de Finca (OPCIONAL: si no lo ingresa, se usa por defecto)
      String farmName = _farmNameController.text.trim();
      if (farmName.isEmpty) {
        final nameOwner = _fullNameController.text.trim();
        farmName = nameOwner.isNotEmpty ? 'Finca de $nameOwner' : 'Finca Principal';
      }

      final fincaId = IdGenerator.forFinca(authProvider.usuarioId!, farmName);

      // 3. Insertar Finca en SQLite local
      await LocalDatabase.instance.insertFinca({
        'id': fincaId,
        'nombre': farmName,
        'municipio_id': municipioId,
        'comarca': comarcaText,
        'latitud': _currentPosition?.latitude ?? 0.0,
        'longitud': _currentPosition?.longitude ?? 0.0,
        'created_at': DateTime.now().toIso8601String(),
        'is_deleted': 0,
        'is_synced': 0,
      });

      await DraftStorageService.instance.clearDraft('farm_setup');

      if (mounted) {
        AppNotificationService.success(context,
          'Finca registrada exitosamente',
          subtitle: '$farmName está lista para operar',
        );
        context.go('/dashboard');
      }
    } catch (e) {
      if (mounted) {
        AppNotificationService.error(context,
          'Error al guardar',
          subtitle: e.toString().length > 60 ? '${e.toString().substring(0, 60)}...' : e.toString(),
        );
      }
    } finally {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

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
        appBar: const CustomAppBar(),
      body: _isLoadingCatalogs
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 96.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Registro de Cuenta y Finca',
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Completa tus datos personales y los de tu propiedad para comenzar.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 24),

                      // --- Sección 1: Datos Personales del Ganadero ---
                      _buildCard(
                        title: '1. Datos Personales',
                        children: [
                          _buildLabel('Nombre Completo *'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _fullNameController,
                            decoration: const InputDecoration(
                              hintText: 'Ej: Juan Pérez Castellón',
                              prefixIcon: Icon(Icons.badge_outlined, color: Color(0xFF16A34A)),
                            ),
                            validator: (v) =>
                                (v == null || v.trim().isEmpty) ? 'Ingresa tu nombre completo' : null,
                          ),
                          const SizedBox(height: 16),

                          _buildLabel('Número de Teléfono *'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              hintText: 'Ej: 88889999',
                              prefixIcon: Icon(Icons.phone),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Ingresa tu teléfono';
                              final clean = v.trim().replaceAll(RegExp(r'[\s\-]'), '');
                              if (clean.length < 8 || !RegExp(r'^\d+$').hasMatch(clean)) {
                                return 'Ingresa un número telefónico válido (mínimo 8 dígitos)';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          if (!authProvider.isAuthenticated) ...[
                            _buildLabel('Contraseña *'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                hintText: 'Crea una contraseña segura',
                                prefixIcon: Icon(Icons.lock),
                              ),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) return 'Ingresa una contraseña';
                                if (v.trim().length < 6) return 'La contraseña debe tener al menos 6 caracteres';
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                          ],
                        ],
                      ),

                      const SizedBox(height: 16),

                      // --- Sección 2: Ubicación Geográfica ---
                      _buildCard(
                        title: '2. Ubicación Geográfica',
                        children: [
                          if (_departamentos.isEmpty && !_isLoadingCatalogs) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.amber.shade700),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.cloud_off, color: Colors.amber.shade900),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'No se descargaron catálogos del servidor.',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ElevatedButton.icon(
                                    onPressed: _loadCatalogs,
                                    icon: const Icon(Icons.refresh, size: 16),
                                    label: const Text('Reintentar cargar desde Neon DB'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Departamento
                          _buildLabel('Departamento *'),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: ValueKey('depto_select_$_selectedDepartamentoId'),
                            isExpanded: true,
                            initialValue: _selectedDepartamentoId,
                            hint: const Text(
                              'Selecciona departamento',
                              overflow: TextOverflow.ellipsis,
                            ),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.map),
                            ),
                            items: _departamentos
                                .map((d) => DropdownMenuItem<String>(
                                      value: d['id'] as String,
                                      child: Text(
                                        d['nombre'] as String,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ))
                                .toList(),
                            onChanged: _onDepartamentoSelected,
                            validator: (v) => v == null ? 'Selecciona un departamento' : null,
                          ),
                          const SizedBox(height: 16),

                          // Municipio
                          _buildLabel('Municipio *'),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: ValueKey('muni_select_$_selectedMunicipioId'),
                            isExpanded: true,
                            initialValue: _selectedMunicipioId,
                            hint: Text(
                              _selectedDepartamentoId == null
                                  ? 'Selecciona departamento primero'
                                  : 'Selecciona un municipio',
                              overflow: TextOverflow.ellipsis,
                            ),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.location_city),
                            ),
                            items: _municipios
                                .map((m) => DropdownMenuItem<String>(
                                      value: m['id'] as String,
                                      child: Text(
                                        m['nombre'] as String,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ))
                                .toList(),
                            onChanged: _selectedDepartamentoId == null
                                ? null
                                : _onMunicipioSelected,
                            validator: (v) => v == null ? 'Selecciona un municipio' : null,
                          ),
                          const SizedBox(height: 16),

                          // Comarca
                          _buildLabel('Comarca *'),
                          const SizedBox(height: 8),
                          if (_comarcas.isNotEmpty) ...[
                            DropdownButtonFormField<String>(
                              key: ValueKey('comarca_select_$_selectedComarcaId'),
                              isExpanded: true,
                              initialValue: _selectedComarcaId,
                              hint: const Text(
                                'Selecciona una comarca',
                                overflow: TextOverflow.ellipsis,
                              ),
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.place),
                              ),
                              items: _comarcas
                                  .map((c) => DropdownMenuItem<String>(
                                        value: c['id'] as String,
                                        child: Text(
                                          c['nombre'] as String,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (v) => setState(() => _selectedComarcaId = v),
                            ),
                          ] else ...[
                            TextFormField(
                              controller: _comarcaController,
                              decoration: const InputDecoration(
                                hintText: 'Ej: Comarca San Antonio',
                                prefixIcon: Icon(Icons.place),
                              ),
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 16),

                      // --- Sección 3: Datos de la Finca (Nombre Opcional) ---
                      _buildCard(
                        title: '3. Información de la Finca',
                        children: [
                          _buildLabel('Nombre de la Finca (Opcional)'),
                          const SizedBox(height: 4),
                          Text(
                            'Si lo dejas en blanco, se asignará un nombre predeterminado.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _farmNameController,
                            decoration: const InputDecoration(
                              hintText: 'Ej: Finca San José (Opcional)',
                              prefixIcon: Icon(Icons.agriculture),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // --- Sección 4: Ubicación GPS ---
                      _buildCard(
                        title: '4. Coordenadas GPS',
                        children: [
                          Text(
                            'Captura la posición GPS de tu finca para el registro cartográfico.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: _isGettingLocation ? null : _captureLocation,
                            icon: _isGettingLocation
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.my_location),
                            label: Text(_isGettingLocation
                                ? 'Capturando Coordenadas...'
                                : 'Capturar Ubicación GPS'),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 52),
                              backgroundColor: Colors.blue[700],
                              foregroundColor: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: _currentPosition != null
                                  ? Colors.green.withValues(alpha: 0.1)
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _currentPosition != null
                                    ? Colors.green
                                    : Theme.of(context).colorScheme.outlineVariant,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _currentPosition != null
                                      ? Icons.check_circle
                                      : Icons.location_off,
                                  color: _currentPosition != null
                                      ? Colors.green
                                      : Colors.grey,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _currentPosition != null
                                        ? 'Lat: ${_currentPosition!.latitude.toStringAsFixed(5)}, Lng: ${_currentPosition!.longitude.toStringAsFixed(5)}'
                                        : 'Ubicación GPS no capturada aún (opcional)',
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 80),
                    ],
                  ),
                ),
              ),
            ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.only(bottom: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(
                top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          ),
          child: ElevatedButton.icon(
            onPressed: (_isSaving || _isLoadingCatalogs) ? null : _saveOnboardingAndFarm,
            icon: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.check_circle),
            label: Text(_isSaving ? 'Guardando...' : 'Completar y Entrar'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, 56),
            ),
          ),
        ),
      ),
    ),
  );
  }

  Widget _buildCard({required String title, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: Theme.of(context)
          .textTheme
          .bodyMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    );
  }
}
