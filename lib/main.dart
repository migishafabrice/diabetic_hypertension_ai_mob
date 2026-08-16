import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:diacare/auth/login.dart';
import 'package:diacare/auth/register.dart';
import 'package:diacare/splashScreen.dart';
import 'package:diacare/uis/dashboard.dart';
import 'package:diacare/uis/dataEntry.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:diacare/uis/report.dart';
import 'package:diacare/uis/health_analysis.dart';
import 'package:diacare/uis/ai_recommendations.dart';
import 'models/local_user.dart';
import 'provider/authProvider.dart';
import 'provider/syncProvider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("dotenv load warning: $e");
  }
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  ProviderSubscription<LocalUser?>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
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
    _authSub?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.green, useMaterial3: true),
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
