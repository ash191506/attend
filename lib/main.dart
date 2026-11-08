import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'services/auth_device_service.dart';
import 'screens/login_screen.dart';

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 2. Setup Firebase Cloud Messaging (Push Notifications for Live Polls)
  try {
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    await messaging.subscribeToTopic('pharmd_attendance');
  } catch (e) {
    debugPrint('FCM setup note: $e');
  }

  // 3. Auto-Seed 32 Pharm D Students & Default CR Settings on First Launch
  final authDeviceService = AuthDeviceService();
  try {
    await authDeviceService.ensureInitialSeedData();
  } catch (e) {
    debugPrint('Firestore seed note: $e');
  }

  runApp(const GcopAttendanceApp());
}

class GcopAttendanceApp extends StatelessWidget {
  const GcopAttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GCOP Pharm D Attendance',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark, // Sleek high-contrast dark theme by default
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF6366F1),
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6366F1),
          brightness: Brightness.dark,
          surface: const Color(0xFF1E293B),
        ),
      ),
      home: const LoginScreen(),
    );
  }
}
