import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'theme/theme.dart';
import 'screens/splash_screen.dart';
import 'screens/farm_setup_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/health_record_screen.dart';
import 'screens/reproductive_record_screen.dart';
import 'screens/qr_scanner_screen.dart';
import 'screens/animal_registration_screen.dart';
import 'screens/milking_registration_screen.dart';
import 'screens/sync_center_screen.dart';
import 'screens/logistics_screen.dart';
import 'screens/weight_record_screen.dart';
import 'screens/login_screen.dart';
import 'package:provider/provider.dart';
import 'providers/sync_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/ui_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final authProvider = AuthProvider();
  await authProvider.initAuth(); // Cargar token desde SharedPreferences

  final uiProvider = UiProvider();
  await uiProvider.init();

  final syncProvider = SyncProvider();
  syncProvider.attachCredentialsProvider(
    () => authProvider.usuarioId,
    () => authProvider.token,
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProvider.value(value: uiProvider),
        ChangeNotifierProvider.value(value: syncProvider),
      ],
      child: const AgroUxApp(),
    ),
  );
}


final GoRouter _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/setup',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final editMode = extra?['editMode'] == true;
        return FarmSetupScreen(editMode: editMode);
      },
    ),
    GoRoute(
      path: '/dashboard',
      builder: (context, state) => const DashboardScreen(),
    ),
    GoRoute(
      path: '/health_record',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final initialAnimalId = extra?['animalId'] as String?;
        return HealthRecordScreen(initialAnimalId: initialAnimalId);
      },
    ),
    GoRoute(
      path: '/reproductive_record',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final initialAnimalId = extra?['animalId'] as String?;
        return ReproductiveRecordScreen(initialAnimalId: initialAnimalId);
      },
    ),
    GoRoute(
      path: '/qr_scanner',
      builder: (context, state) => const QRScannerScreen(),
    ),
    GoRoute(
      path: '/register_animal',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final initialAnimal = extra?['animal'] as Map<String, dynamic>?;
        return AnimalRegistrationScreen(initialAnimal: initialAnimal);
      },
    ),
    GoRoute(
      path: '/animal_registration',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final initialAnimal = extra?['animal'] as Map<String, dynamic>?;
        return AnimalRegistrationScreen(initialAnimal: initialAnimal);
      },
    ),
    GoRoute(
      path: '/milking',
      builder: (context, state) => const MilkingRegistrationScreen(),
    ),
    GoRoute(
      path: '/milking_registration',
      builder: (context, state) => const MilkingRegistrationScreen(),
    ),
    GoRoute(
      path: '/sync',
      builder: (context, state) => const SyncCenterScreen(),
    ),
    GoRoute(
      path: '/ganado',
      builder: (context, state) => const GanadoScreen(),
    ),
    GoRoute(
      path: '/mi_ganado',
      builder: (context, state) => const GanadoScreen(),
    ),
    GoRoute(
      path: '/logistics',
      builder: (context, state) => const LogisticsScreen(),
    ),
    GoRoute(
      path: '/weight_record',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final initialAnimalId = extra?['animalId'] as String?;
        return WeightRecordScreen(initialAnimalId: initialAnimalId);
      },
    ),
    GoRoute(
      path: '/weight',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final initialAnimalId = extra?['animalId'] as String?;
        return WeightRecordScreen(initialAnimalId: initialAnimalId);
      },
    ),
  ],
);

class AgroUxApp extends StatelessWidget {
  const AgroUxApp({super.key});

  @override
  Widget build(BuildContext context) {
    final uiProvider = context.watch<UiProvider>();
    return MaterialApp.router(
      title: 'Ganadería NIC',
      theme: uiProvider.highContrast ? AppTheme.highContrastTheme : AppTheme.lightTheme,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [
        Locale('es', 'ES'),
        Locale('es', 'NI'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
