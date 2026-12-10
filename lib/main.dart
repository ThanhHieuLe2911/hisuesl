import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/core/theme/app_theme.dart';
import 'package:hisuesl/features/auth/screens/login_screen.dart';
import 'package:hisuesl/features/auth/screens/onboarding_screen.dart';
import 'package:hisuesl/features/home/screens/home_screen.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/core/services/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await dotenv.load(fileName: ".env");
  } catch (_) {}

  await Future.wait([
    Firebase.initializeApp(),
    NotificationService().init(),
    ApiService.initializeConnection(),
  ]);

  runApp(const MyApp());
}

enum _StartupDestination { login, onboarding, home }

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  _StartupDestination? _destination;

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    try {
      final user = AuthService().currentUser;
      if (user == null) {
        if (mounted) setState(() => _destination = _StartupDestination.login);
        return;
      }

      var next = _StartupDestination.home;
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get()
            .timeout(const Duration(seconds: 6));
        final parsedLevel = CefrLevel.parse(doc.data()?['level']);
        if (parsedLevel == null) {
          next = _StartupDestination.onboarding;
        }
      } catch (_) {
        // Offline / transient error: keep signed-in user moving to HomeScreen;
        // LevelTopicsView also shows an action button if level is still unset.
      }

      if (mounted) setState(() => _destination = next);
    } catch (_) {
      if (mounted) setState(() => _destination = _StartupDestination.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    switch (_destination) {
      case null:
        home = const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      case _StartupDestination.login:
        home = const LoginScreen();
      case _StartupDestination.onboarding:
        home = const OnboardingScreen();
      case _StartupDestination.home:
        home = const HomeScreen();
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HisuESL',
      theme: AppTheme.light,
      home: home,
    );
  }
}
