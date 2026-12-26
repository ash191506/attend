import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'config/app_config.dart';
import 'config/app_theme.dart';
import 'services/auth_device_service.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';
import 'widgets/expressive_loader.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await DefaultFirebaseOptions.initializeFirebase();
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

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

  final String? savedTheme = prefs?.getString('app_theme_mode');
  if (savedTheme == 'light') {
    themeModeNotifier.value = ThemeMode.light;
  } else {
    themeModeNotifier.value = ThemeMode.dark;
  }

  FirestoreMap? savedSession;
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
  final FirestoreMap? savedSession;

  const GcopAttendanceApp({super.key, this.savedSession});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, currentMode, _) {
        final bool isDark = currentMode == ThemeMode.dark;
        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
          ),
        );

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
  final FirestoreMap? savedSession;

  const SplashWrapper({super.key, required this.savedSession});

  @override
  State<SplashWrapper> createState() => _SplashWrapperState();
}

class _SplashWrapperState extends State<SplashWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _subtitleSlide;
  late final Animation<double> _subtitleFade;
  late final Animation<Offset> _loaderSlide;
  late final Animation<double> _loaderFade;

  bool _isChecking = true;
  Widget? _resolvedScreen;

  @override
  void initState() {
    super.initState();

    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );

    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 1.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.0, 0.58, curve: Curves.easeOutExpo),
      ),
    );
    _titleFade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.0, 0.42, curve: Curves.easeOut),
    );

    _subtitleSlide = Tween<Offset>(
      begin: const Offset(0, 0.9),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.22, 0.72, curve: Curves.easeOutCubic),
      ),
    );
    _subtitleFade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.22, 0.65, curve: Curves.easeOut),
    );

    _loaderSlide = Tween<Offset>(
      begin: const Offset(0, 0.65),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.42, 0.92, curve: Curves.easeOutBack),
      ),
    );
    _loaderFade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.42, 0.85, curve: Curves.easeOut),
    );

    _introCtrl.forward();
    _bootstrap();
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    // Run the session check and minimum splash beat in parallel
    final results = await Future.wait<dynamic>([
      _resolveDestination(),
      Future.delayed(const Duration(milliseconds: 1150)),
    ]);

    if (!mounted) return;
    setState(() {
      _resolvedScreen = results[0] as Widget;
      _isChecking = false;
    });
  }

  Future<Widget> _resolveDestination() async {
    final session = widget.savedSession;
    if (session == null) {
      return const LoginScreen();
    }

    final int rollNo = (session['rollNo'] as num?)?.toInt() ?? 1;
    final bool isCrSession = session['isCrSession'] == true;
    final String batchId =
        (session['batchId'] ?? AppConfig.defaultBatchId).toString();

    final fallbackDashboard = DashboardScreen(
      loggedInRollNo: rollNo,
      isCrSession: isCrSession,
      batchId: batchId,
    );

    try {
      if (Firebase.apps.isEmpty) {
        await DefaultFirebaseOptions.initializeFirebase();
      }
    } catch (e) {
      debugPrint('Firebase re-init note during splash: $e');
      return fallbackDashboard;
    }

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

    if (firebaseUser == null) {
      return fallbackDashboard;
    }

    try {
      final docSnap = await FirebaseFirestore.instance
          .collection('batches')
          .doc(batchId)
          .collection('students')
          .doc(rollNo.toString())
          .get(const GetOptions(source: Source.serverAndCache))
          .timeout(const Duration(seconds: 4));

      if (docSnap.exists) {
        final data = docSnap.data();
        final String? linkedUid = data?['googleUid'] as String?;

        if (!docSnap.metadata.isFromCache &&
            (linkedUid == null || linkedUid != firebaseUser.uid)) {
          await AuthDeviceService().logout();
          return const LoginScreen();
        }

        final bool isCr = data?['isCR'] == true;
        final bool isAssistCr = data?['isAssistCR'] == true;
        final bool effectiveCr = isCr || isAssistCr;

        await AuthDeviceService().saveSession(
          rollNo: rollNo,
          isCrSession: effectiveCr,
          batchId: batchId,
        );

        return DashboardScreen(
          loggedInRollNo: rollNo,
          isCrSession: effectiveCr,
          batchId: batchId,
        );
      }
    } catch (e) {
      debugPrint('Firestore session check note (using cached session): $e');
    }

    return fallbackDashboard;
  }

  Widget _buildSplashCanvas(BuildContext context) {
    final Color bg = AppTheme.scaffoldBg(context);
    final Color surfaceHigh = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);

    return Scaffold(
      key: const ValueKey('splash'),
      backgroundColor: bg,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Masked slide-in wordmark
                ClipRect(
                  child: FadeTransition(
                    opacity: _titleFade,
                    child: SlideTransition(
                      position: _titleSlide,
                      child: Text(
                        'Attend',
                        style: TextStyle(
                          fontSize: 54,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -2.0,
                          height: 1.05,
                          color: fg,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Staggered slide-in pill subtitle
                ClipRect(
                  child: FadeTransition(
                    opacity: _subtitleFade,
                    child: SlideTransition(
                      position: _subtitleSlide,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: surfaceHigh,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          AppConfig.appSubtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 36),

                // Staggered slide-in morphing M3 Expressive loader
                FadeTransition(
                  opacity: _loaderFade,
                  child: SlideTransition(
                    position: _loaderSlide,
                    child: const ExpressiveLoader(size: 56),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget activeChild = (!_isChecking && _resolvedScreen != null)
        ? KeyedSubtree(
            key: const ValueKey('app'),
            child: _resolvedScreen!,
          )
        : _buildSplashCanvas(context);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 520),
      switchInCurve: Curves.easeOutExpo,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final bool isIncomingApp = child.key == const ValueKey('app');
        final Offset beginOffset =
            isIncomingApp ? const Offset(0, 0.08) : const Offset(0, -0.05);

        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: beginOffset,
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: activeChild,
    );
  }
}
