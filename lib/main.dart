import 'package:diacare/auth/login.dart';
import 'package:diacare/auth/register.dart';
import 'package:diacare/splash_screen.dart';
import 'package:diacare/uis/ai_recommendations.dart';
import 'package:diacare/uis/dashboard.dart';
import 'package:diacare/uis/data_entry.dart';
import 'package:diacare/uis/health_analysis.dart';
import 'package:diacare/uis/report.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/local_user.dart';
import 'provider/auth_provider.dart';
import 'provider/sync_provider.dart';
import 'services/api_service.dart';
import 'services/token_storage.dart';
import 'widgets/connection_banner.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

const Duration kSessionBackgroundGracePeriod = Duration(minutes: 15);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Without a server address a release build would quietly use the emulator's address
  // and look permanently offline, so stop with a clear message instead.
  if (kReleaseMode && !ApiService.isBackendConfigured) {
    runApp(const _MissingBackendApp());
    return;
  }
  runApp(const ProviderScope(child: MyApp()));
}

class _MissingBackendApp extends StatelessWidget {
  const _MissingBackendApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This build has no server address. Rebuild it with\n'
              '--dart-define=BACKEND_API_URL=https://your-server',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  ProviderSubscription<LocalUser?>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref.read(syncProvider.notifier).setCurrentUser(user!.id);
      }
      _authSub = ref.listenManual<LocalUser?>(authProvider, (prev, next) {
        ref.read(syncProvider.notifier).setCurrentUser(next?.id);
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.resumed) {
      ref.read(syncProvider.notifier).setForeground(state == AppLifecycleState.resumed);
    }
    if (state == AppLifecycleState.paused) {
      if (ref.read(authProvider) != null) {
        TokenStorage.instance.savePausedAt(DateTime.now());
      }
    } else if (state == AppLifecycleState.resumed) {
      _handleResumeGraceCheck();
    }
  }

  Future<void> _handleResumeGraceCheck() async {
    final user = ref.read(authProvider);
    if (user == null) {
      await TokenStorage.instance.clearPausedAt();
      return;
    }
    final pausedAt = await TokenStorage.instance.getPausedAt();
    await TokenStorage.instance.clearPausedAt();
    if (pausedAt == null) return;

    final elapsed = DateTime.now().difference(pausedAt);
    if (elapsed >= kSessionBackgroundGracePeriod) {
      await ref.read(authProvider.notifier).logout();
      navigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/Login',
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DiaCare',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => WithConnectionBanner(child: child!),
      theme: ThemeData(
        primarySwatch: Colors.green,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
        useMaterial3: true,
      ),
      routes: {
        '/Login': (context) => const Login(),
        '/Register': (context) => const Register(),
        '/Dashboard': (context) => const Dashboard(userData: {}),
        '/BloodPressureEntry': (context) => const BloodPressureEntry(),
        '/BloodSugarEntry': (context) => const BloodSugarEntry(),
        '/ActivityEntry': (context) => const PhysicalExerciseEntry(),
        '/FoodIntakeEntry': (context) => const FoodIntakeEntry(),
        '/BodyMeasurementEntry': (context) => const BodyMeasurementEntry(),
        '/Splashscreen': (context) => const Splashscreen(),
        '/MedicationEntry': (context) => const MedicationEntry(),
        '/SymptomsEntry': (context) => const SymptomsEntry(),
        '/Report': (context) => const BuildReport(),
        '/HealthAnalysis': (context) => const HealthAnalysis(),
        '/AIRecommendations': (context) => const AIRecommendationsScreen(),
      },
      home: const Splashscreen(),
    );
  }
}
