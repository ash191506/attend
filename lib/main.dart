import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'config/app_config.dart';
import 'config/app_theme.dart';
import 'services/auth_device_service.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await DefaultFirebaseOptions.initializeFirebase();
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await DefaultFirebaseOptions.initializeFirebase();
  } catch (e) {
    debugPrint('Firebase startup init note: $e');
  }

  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance().timeout(
      const Duration(seconds: 3),
    );
  } catch (e) {
    debugPrint('SharedPreferences startup init note: $e');
  }

  // Defaults to pitch-black Dark Mode to match the Attend redesign
  final String? savedTheme = prefs?.getString('app_theme_mode');
  if (savedTheme == 'light') {
    themeModeNotifier.value = ThemeMode.light;
  } else {
    themeModeNotifier.value = ThemeMode.dark;
  }

  Map<String, dynamic>? savedSession;
  try {
    if (prefs != null) {
      final int? rollNo = prefs.getInt(AuthDeviceService.keyLoggedInRollNo);
      final bool? isCr = prefs.getBool(AuthDeviceService.keyIsCrSession);
      final String? batchId =
          prefs.getString(AuthDeviceService.keyActiveBatchId);
      if (rollNo != null && isCr != null) {
        savedSession = {
          'rollNo': rollNo,
          'isCrSession': isCr,
          'batchId': batchId ?? AppConfig.defaultBatchId,
        };
      }
    } else {
      savedSession = await AuthDeviceService()
          .getSavedSession()
          .timeout(const Duration(seconds: 2));
    }
  } catch (e) {
    debugPrint('Saved session local read note: $e');
  }

  runApp(GcopAttendanceApp(savedSession: savedSession));
  _startBackgroundServices();
}

void _startBackgroundServices() {
  unawaited(
    Future(() async {
      try {
        FirebaseMessaging.onBackgroundMessage(
            _firebaseMessagingBackgroundHandler);
        final messaging = FirebaseMessaging.instance;
        await messaging
            .requestPermission(
              alert: true,
              badge: true,
              sound: true,
            )
            .timeout(const Duration(seconds: 3));
        await messaging
            .subscribeToTopic('pharmd_attendance')
            .timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('FCM background setup note: $e');
      }
    }).catchError((_) {}),
  );

  unawaited(
    Future(() async {
      try {
        final authDeviceService = AuthDeviceService();
        await authDeviceService
            .ensureInitialSeedData()
            .timeout(const Duration(seconds: 6));
      } catch (e) {
        debugPrint('Firestore background seed note: $e');
      }
    }).catchError((_) {}),
  );
}

class GcopAttendanceApp extends StatelessWidget {
  final Map<String, dynamic>? savedSession;

  const GcopAttendanceApp({super.key, this.savedSession});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, currentMode, _) {
        return MaterialApp(
          title: 'Attend',
          debugShowCheckedModeBanner: false,
          themeMode: currentMode,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          home: SplashWrapper(savedSession: savedSession),
        );
      },
    );
  }
}

class SplashWrapper extends StatefulWidget {
  final Map<String, dynamic>? savedSession;

  const SplashWrapper({super.key, required this.savedSession});

  @override
  State<SplashWrapper> createState() => _SplashWrapperState();
}

class _SplashWrapperState extends State<SplashWrapper> {
  bool _isChecking = true;
  Widget? _resolvedScreen;

  @override
  void initState() {
    super.initState();
    _checkSavedSession();
  }

  Future<void> _checkSavedSession() async {
    final session = widget.savedSession;

    // 1. No locally saved session -> show LoginScreen
    if (session == null) {
      if (mounted) {
        setState(() {
          _resolvedScreen = const LoginScreen();
          _isChecking = false;
        });
      }
      return;
    }

    final int rollNo = (session['rollNo'] ?? 1) as int;
    final bool isCrSession = (session['isCrSession'] ?? false) as bool;
    final String batchId =
        (session['batchId'] ?? AppConfig.defaultBatchId) as String;

    final fallbackDashboard = DashboardScreen(
      loggedInRollNo: rollNo,
      isCrSession: isCrSession,
      batchId: batchId,
    );

    // 2. Ensure Firebase is initialized
    try {
      if (Firebase.apps.isEmpty) {
        await DefaultFirebaseOptions.initializeFirebase();
      }
    } catch (e) {
      debugPrint('Firebase re-init note during splash: $e');
      if (mounted) {
        setState(() {
          _resolvedScreen = fallbackDashboard;
          _isChecking = false;
        });
      }
      return;
    }

    // 3. Wait specifically for a NON-NULL Firebase user (prevents cold-start
    // initial null emission from clearing SharedPreferences)
    User? firebaseUser = FirebaseAuth.instance.currentUser;
    if (firebaseUser == null) {
      try {
        firebaseUser = await FirebaseAuth.instance
            .authStateChanges()
            .where((user) => user != null)
            .first
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        firebaseUser = FirebaseAuth.instance.currentUser;
      }
    }

    // 4. Silent Google re-auth fallback if Firebase user wasn't hydrated yet
    if (firebaseUser == null) {
      try {
        final GoogleSignInAccount? googleUser = await GoogleSignIn()
            .signInSilently()
            .timeout(const Duration(seconds: 4));
        if (googleUser != null) {
          final googleAuth = await googleUser.authentication;
          final cred = GoogleAuthProvider.credential(
            accessToken: googleAuth.accessToken,
            idToken: googleAuth.idToken,
          );
          final userCred = await FirebaseAuth.instance
              .signInWithCredential(cred)
              .timeout(const Duration(seconds: 4));
          firebaseUser = userCred.user;
        }
      } catch (e) {
        debugPrint('Silent Google re-auth note: $e');
      }
    }

    // 5. Never wipe saved session if cold-start auth refresh fails/is offline
    if (firebaseUser == null) {
      if (mounted) {
        setState(() {
          _resolvedScreen = fallbackDashboard;
          _isChecking = false;
        });
      }
      return;
    }

    // 6. Sync latest CR / Dept. CR role & honor explicit server-side CR unlink
    try {
      final docSnap = await FirebaseFirestore.instance
          .collection('batches')
          .doc(batchId)
          .collection('students')
          .doc(rollNo.toString())
          .get(const GetOptions(source: Source.serverAndCache))
          .timeout(const Duration(seconds: 4));

      if (mounted && docSnap.exists) {
        final data = docSnap.data();
        final String? linkedUid = data?['googleUid'] as String?;

        // Only log out if fresh SERVER snapshot confirms CR unlinked/reassigned it
        if (!docSnap.metadata.isFromCache &&
            (linkedUid == null || linkedUid != firebaseUser.uid)) {
          await AuthDeviceService().logout();
          if (mounted) {
            setState(() {
              _resolvedScreen = const LoginScreen();
              _isChecking = false;
            });
          }
          return;
        }

        final bool isCr = (data?['isCR'] ?? false) as bool;
        final bool isAssistCr = (data?['isAssistCR'] ?? false) as bool;
        final bool effectiveCr = isCr || isAssistCr;

        await AuthDeviceService().saveSession(
          rollNo: rollNo,
          isCrSession: effectiveCr,
          batchId: batchId,
        );

        if (mounted) {
          setState(() {
            _resolvedScreen = DashboardScreen(
              loggedInRollNo: rollNo,
              isCrSession: effectiveCr,
              batchId: batchId,
            );
            _isChecking = false;
          });
        }
        return;
      }
    } catch (e) {
      debugPrint('Firestore session check note (using cached session): $e');
    }

    if (mounted) {
      setState(() {
        _resolvedScreen = fallbackDashboard;
        _isChecking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isChecking && _resolvedScreen != null) {
      return _resolvedScreen!;
    }

    if (widget.savedSession == null) {
      return const LoginScreen();
    }

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg = isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    final Color fg = isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Attend',
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                color: fg,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                valueColor: AlwaysStoppedAnimation<Color>(fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
