import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _telefonoController = TextEditingController();
  final _claveController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  int _selectedSegment = 0; // 0 = Iniciar Sesión, 1 = Crear Cuenta

  @override
  void dispose() {
    _telefonoController.dispose();
    _claveController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.isLoading) return;

    final success = await authProvider.login(
      _telefonoController.text.trim(),
      _claveController.text.trim(),
    );

    if (!mounted) return;

    if (success) {
      context.go('/');
    } else {
      showCupertinoDialog(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: const Text('Error de Acceso'),
          content: Text(authProvider.lastError ?? 'Credenciales incorrectas.'),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
    }
  }

  void _navigateToCreateAccountForm() {
    context.go('/setup');
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: IosTheme.darkEmerald,
      body: Stack(
        children: [
          // ── Fondo Gradiente Mesh Estilo Apple ─────────────────────────────
          Container(
            width: size.width,
            height: size.height,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF042F22), Color(0xFF065F46), Color(0xFF10B981)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: IosTheme.systemGreen.withValues(alpha: 0.15),
              ),
            ),
          ),

          // ── Formulario Glassmorphic ──────────────────────────────────────
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // ── Logo Oficial Ganadería NIC ──────────────────────────────
                    Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          'assets/images/logo.png',
                          width: 90,
                          height: 90,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Center(
                            child: Icon(
                              CupertinoIcons.leaf_arrow_circlepath,
                              size: 42,
                              color: IosTheme.primaryEmerald,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      'Ganadería NIC',
                      style: IosTheme.largeTitle.copyWith(
                        color: Colors.white,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Gestión Ganadera Avanzada',
                      style: IosTheme.callout.copyWith(
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // ── Tarjeta de Cristal Traslúcida ─────────────────────────
                    IosGlassContainer(
                      blur: true,
                      blurSigma: 24,
                      backgroundColor: Colors.white.withValues(alpha: 0.88),
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Segmented Picker iOS
                          IosSegmentedControl<int>(
                            groupValue: _selectedSegment,
                            children: {
                              0: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text('Iniciar Sesión',
                                    style: IosTheme.callout
                                        .copyWith(fontWeight: FontWeight.bold)),
                              ),
                              1: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text('Crear Cuenta',
                                    style: IosTheme.callout
                                        .copyWith(fontWeight: FontWeight.bold)),
                              ),
                            },
                            onValueChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedSegment = val);
                              }
                            },
                          ),

                          const SizedBox(height: 24),

                          if (_selectedSegment == 0) ...[
                            AutofillGroup(
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  children: [
                                    IosTextField(
                                      controller: _telefonoController,
                                      label: 'Número de teléfono',
                                      placeholder: 'Ej: 88888888',
                                      prefixIcon: CupertinoIcons.phone_fill,
                                      keyboardType: TextInputType.phone,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [AutofillHints.telephoneNumber],
                                      validator: (v) {
                                        if (v == null || v.trim().isEmpty) {
                                          return 'Ingresa tu teléfono';
                                        }
                                        final clean =
                                            v.trim().replaceAll(RegExp(r'[\s\-]'), '');
                                        if (clean.length < 8 ||
                                            !RegExp(r'^\d+$').hasMatch(clean)) {
                                          return 'Número no válido (mínimo 8 dígitos)';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 16),
                                    IosTextField(
                                      controller: _claveController,
                                      label: 'Contraseña',
                                      placeholder: 'Tu contraseña',
                                      prefixIcon: CupertinoIcons.lock_fill,
                                      obscureText: true,
                                      textInputAction: TextInputAction.done,
                                      autofillHints: const [AutofillHints.password],
                                      onFieldSubmitted: (_) => _handleLogin(),
                                      validator: (v) => v == null || v.isEmpty
                                          ? 'Ingresa tu contraseña'
                                          : null,
                                    ),
                                    const SizedBox(height: 24),
                                    Consumer<AuthProvider>(
                                      builder: (context, auth, child) {
                                        return IosPrimaryButton(
                                          text: 'Iniciar Sesión',
                                          icon: CupertinoIcons.arrow_right_circle_fill,
                                          isLoading: auth.isLoading,
                                          onPressed: _handleLogin,
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ] else ...[
                            Column(
                              children: [
                                IosGroupedCard(
                                  margin: EdgeInsets.zero,
                                  children: const [
                                    IosListTile(
                                      title: 'Onboarding Rápido',
                                      subtitle: 'Configura tu finca y GPS en segundos',
                                      leading: Icon(CupertinoIcons.location_fill,
                                          color: IosTheme.systemGreen),
                                    ),
                                    IosListTile(
                                      title: 'Control Zootécnico',
                                      subtitle: 'Censo de ganado, UGM y producción',
                                      leading: Icon(Icons.agriculture_rounded,
                                          color: IosTheme.systemGreen),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                IosPrimaryButton(
                                  text: 'Completar Registro de Finca',
                                  icon: CupertinoIcons.arrow_right_circle_fill,
                                  onPressed: _navigateToCreateAccountForm,
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),
                    Text(
                      'Ganadería NIC · v2.2',
                      style: IosTheme.footnote.copyWith(
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
