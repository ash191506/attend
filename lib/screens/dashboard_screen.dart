import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../services/attendance_service.dart';
import '../services/auth_device_service.dart';
import '../widgets/expressive_loader.dart';
import 'cr_attendance_screen.dart';
import 'cr_settings_modal.dart';
import 'login_screen.dart';

class DashboardScreen extends StatefulWidget {
  final int loggedInRollNo;
  final bool isCrSession;
  final String batchId;

  const DashboardScreen({
    super.key,
    required this.loggedInRollNo,
    required this.isCrSession,
    this.batchId = AppConfig.defaultBatchId,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AttendanceService _attendanceService = AttendanceService();
  final AuthDeviceService _authService = AuthDeviceService();

  int _selectedBottomTab = 0;
  bool _isMarkingPresent = false;
  late AnimationController _liveDotController;
  String _batchDisplayName = AppConfig.defaultBatchName;
  Timer? _streamFallbackTimer;
  bool _useFallback = false;

  late Stream<DocumentSnapshot> _studentStream;
  late Stream<DocumentSnapshot> _rootStudentStream;
  late Stream<QuerySnapshot> _activePollStream;
  late Stream<QuerySnapshot> _rootActivePollStream;

  @override
  void initState() {
    super.initState();
    _liveDotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
      lowerBound: 0.35,
      upperBound: 1.0,
    )..repeat(reverse: true);

    _initStreams();

    _streamFallbackTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _useFallback = true);
      }
    });

    _loadBatchInfo();
  }

  void _initStreams() {
    _studentStream = _db
        .collection('batches')
        .doc(widget.batchId)
        .collection('students')
        .doc(widget.loggedInRollNo.toString())
        .snapshots();

    _rootStudentStream = _db
        .collection('students')
        .doc(widget.loggedInRollNo.toString())
        .snapshots();

    _activePollStream = _db
        .collection('batches')
        .doc(widget.batchId)
        .collection('polls')
        .where('isActive', isEqualTo: true)
        .limit(1)
        .snapshots();

    _rootActivePollStream = _db
        .collection('polls')
        .where('isActive', isEqualTo: true)
        .limit(1)
        .snapshots();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.batchId != widget.batchId ||
        oldWidget.loggedInRollNo != widget.loggedInRollNo) {
      _initStreams();
      _loadBatchInfo();
    }
  }

  Future<void> _loadBatchInfo() async {
    try {
      final snap = await _db.collection('batches').doc(widget.batchId).get();
      if (snap.exists && mounted) {
        final data = snap.data();
        setState(() {
          _batchDisplayName = (data?['name'] ?? widget.batchId).toString();
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _streamFallbackTimer?.cancel();
    _liveDotController.dispose();
    super.dispose();
  }

  FirestoreMap _fallbackStudentData() {
    final s = AppConfig.initialRoster
        .where((st) => st.rollNo == widget.loggedInRollNo)
        .firstOrNull;
    if (s != null) {
      final map = s.toMap();
      map['batchId'] = widget.batchId;
      return map;
    }
    return {
      'rollNo': widget.loggedInRollNo,
      'fullName': 'STUDENT #${widget.loggedInRollNo}',
      'shortName': 'Student',
      'prn': '',
      'isCR': widget.isCrSession,
      'isAssistCR': false,
      'lecturesAttended': 0,
      'totalLecturesHeld': 0,
      'theoryHeld': 0,
      'theoryAttended': 0,
      'practicalHeld': 0,
      'practicalAttended': 0,
      'batchId': widget.batchId,
    };
  }

  Future<void> _handleMarkPresent(String pollId) async {
    setState(() => _isMarkingPresent = true);
    try {
      await _attendanceService.markPresentInLivePoll(
        pollId: pollId,
        studentRollNo: widget.loggedInRollNo,
        batchId: widget.batchId,
      );
      if (!mounted) return;
      final bool isDark = AppTheme.isDark(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          backgroundColor:
              isDark ? const Color(0xFF10B981) : const Color(0xFF059669),
          content: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Marked Present for this lecture",
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final bool isDark = AppTheme.isDark(context);
      final Color surface =
          isDark ? const Color(0xFF18181B) : const Color(0xFFFFFFFF);
      final Color fg =
          isDark ? const Color(0xFFF4F4F5) : const Color(0xFF09090B);
      final Color muted =
          isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF43F5E).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.gpp_bad_rounded,
                  color: Color(0xFFF43F5E),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  "Attendance Blocked",
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            e.toString().replaceAll('Exception: ', ''),
            style: TextStyle(color: muted, fontSize: 14, height: 1.45),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: fg,
                foregroundColor: surface,
                shape: const StadiumBorder(),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                "Got it",
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _isMarkingPresent = false);
    }
  }

  Future<void> _handleLogout() async {
    await _authService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = AppTheme.isDark(context);
    final Color canvas =
        isDark ? const Color(0xFF0A0A0C) : const Color(0xFFF6F6F8);

    return StreamBuilder<DocumentSnapshot>(
      stream: _studentStream,
      builder: (context, studentSnap) {
        if ((!studentSnap.hasData || !studentSnap.data!.exists) &&
            widget.batchId == AppConfig.defaultBatchId) {
          return StreamBuilder<DocumentSnapshot>(
            stream: _rootStudentStream,
            builder: (context, rootSnap) {
              if (rootSnap.hasData && rootSnap.data!.exists) {
                return _buildDashboardUI(rootSnap.data!, isDark);
              }
              if (rootSnap.hasError || studentSnap.hasError || _useFallback) {
                return _buildDashboardFromMap(_fallbackStudentData(), isDark);
              }
              return Scaffold(
                backgroundColor: canvas,
                body: const Center(child: ExpressiveLoader(size: 56)),
              );
            },
          );
        }

        if (studentSnap.hasData && studentSnap.data!.exists) {
          return _buildDashboardUI(studentSnap.data!, isDark);
        }

        if (studentSnap.hasError || _useFallback) {
          return _buildDashboardFromMap(_fallbackStudentData(), isDark);
        }

        return Scaffold(
          backgroundColor: canvas,
          body: const Center(child: ExpressiveLoader(size: 56)),
        );
      },
    );
  }

  Widget _buildDashboardUI(DocumentSnapshot doc, bool isDark) {
    return _buildDashboardFromMap(
      doc.data() as FirestoreMap? ?? {},
      isDark,
    );
  }

  Widget _buildDashboardFromMap(FirestoreMap studentData, bool isDark) {
    final String fullName = (studentData['fullName'] ?? 'STUDENT').toString();
    final String shortName = (studentData['shortName'] ?? 'Student').toString();
    final String rawPrn = (studentData['prn'] ?? '').toString().trim();
    final String displayPrn = rawPrn.isNotEmpty
        ? rawPrn
        : "20263050${widget.loggedInRollNo.toString().padLeft(2, '0')}";

    final bool isCR = studentData['isCR'] == true;
    final bool isAssistCR = studentData['isAssistCR'] == true;
    final bool isLeader = widget.isCrSession || isCR || isAssistCR;

    final int attended =
        (studentData['lecturesAttended'] as num?)?.toInt() ?? 0;
    final int totalHeld =
        (studentData['totalLecturesHeld'] as num?)?.toInt() ?? 0;
    final int missed = (totalHeld - attended).clamp(0, 9999);
    final double percentage =
        totalHeld == 0 ? 100.0 : (attended / totalHeld) * 100.0;

    final int theoryHeld = (studentData['theoryHeld'] as num?)?.toInt() ?? 0;
    final int theoryAttended =
        (studentData['theoryAttended'] as num?)?.toInt() ?? 0;
    final int practicalHeld =
        (studentData['practicalHeld'] as num?)?.toInt() ?? 0;
    final int practicalAttended =
        (studentData['practicalAttended'] as num?)?.toInt() ?? 0;

    final Color canvas =
        isDark ? const Color(0xFF0A0A0C) : const Color(0xFFF6F6F8);
    final Color surface =
        isDark ? const Color(0xFF141417) : const Color(0xFFFFFFFF);
    final Color surfaceHigh =
        isDark ? const Color(0xFF1E1E22) : const Color(0xFFEBEBEF);
    final Color fg = isDark ? const Color(0xFFF7F7F8) : const Color(0xFF09090B);
    final Color muted =
        isDark ? const Color(0xFF9A9AA3) : const Color(0xFF63636E);

    return Scaffold(
      backgroundColor: canvas,
      extendBody: true,
      appBar: AppBar(
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 68,
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  AppConfig.appTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                    letterSpacing: -0.7,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: surfaceHigh,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    _selectedBottomTab == 0
                        ? "Roll ${widget.loggedInRollNo.toString().padLeft(2, '0')}"
                        : "Manager",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: muted,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              "$_batchDisplayName • GCOP",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
          ],
        ),
        actions: [
          _HeaderIconButton(
            tooltip: isDark ? "Light Mode" : "Dark Mode",
            icon: isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            bg: surface,
            fg: fg,
            onTap: toggleAppTheme,
          ),
          if (isLeader) ...[
            const SizedBox(width: 8),
            _HeaderIconButton(
              tooltip: "CR Settings & Roster",
              icon: Icons.tune_rounded,
              bg: surface,
              fg: fg,
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => CrSettingsModal(
                    batchId: widget.batchId,
                    isMainCR: isCR,
                  ),
                );
              },
            ),
          ],
          const SizedBox(width: 8),
          _HeaderIconButton(
            tooltip: "Sign Out",
            icon: Icons.logout_rounded,
            bg: surface,
            fg: const Color(0xFFF43F5E),
            onTap: _handleLogout,
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: _selectedBottomTab == 0
          ? _buildStudentDashboardTab(
              fullName: fullName,
              displayPrn: displayPrn,
              isCR: isCR,
              isAssistCR: isAssistCR,
              isLeader: isLeader,
              attended: attended,
              totalHeld: totalHeld,
              missed: missed,
              percentage: percentage,
              theoryHeld: theoryHeld,
              theoryAttended: theoryAttended,
              practicalHeld: practicalHeld,
              practicalAttended: practicalAttended,
              isDark: isDark,
            )
          : CrAttendanceScreen(
              hostCrRollNo: widget.loggedInRollNo,
              hostCrName: shortName,
              batchId: widget.batchId,
            ),
      bottomNavigationBar: isLeader
          ? _FloatingExpressiveNavBar(
              selectedIndex: _selectedBottomTab,
              isDark: isDark,
              onChanged: (idx) => setState(() => _selectedBottomTab = idx),
            )
          : null,
    );
  }

  Widget _buildStudentDashboardTab({
    required String fullName,
    required String displayPrn,
    required bool isCR,
    required bool isAssistCR,
    required bool isLeader,
    required int attended,
    required int totalHeld,
    required int missed,
    required double percentage,
    required int theoryHeld,
    required int theoryAttended,
    required int practicalHeld,
    required int practicalAttended,
    required bool isDark,
  }) {
    final Color surface =
        isDark ? const Color(0xFF141417) : const Color(0xFFFFFFFF);
    final Color surfaceHigh =
        isDark ? const Color(0xFF1E1E23) : const Color(0xFFF1F1F5);
    final Color hairline = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);
    final Color fg = isDark ? const Color(0xFFF7F7F8) : const Color(0xFF09090B);
    final Color muted =
        isDark ? const Color(0xFF9A9AA3) : const Color(0xFF63636E);

    final Color statusColor = percentage >= 80.0
        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
        : (percentage >= 65.0
            ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706))
            : (isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48)));

    final String statusLabel = percentage >= 80.0
        ? "ON TRACK"
        : (percentage >= 65.0 ? "WATCH" : "AT RISK");

    String insightText;
    IconData insightIcon;
    if (totalHeld == 0) {
      insightText = "No lectures logged yet — clean slate";
      insightIcon = Icons.auto_awesome_rounded;
    } else if (percentage >= 80.0) {
      final int safeBuffer = (5 * attended - 4 * totalHeld) ~/ 4;
      if (safeBuffer > 0) {
        insightText =
            "Safe buffer: can miss $safeBuffer ${safeBuffer == 1 ? 'lecture' : 'lectures'} & stay ≥ 80%";
        insightIcon = Icons.verified_rounded;
      } else {
        insightText = "Right on the 80% line — don't miss the next lecture";
        insightIcon = Icons.bolt_rounded;
      }
    } else {
      final int needed = (4 * totalHeld - 5 * attended).clamp(1, 999);
      insightText =
          "Attend next $needed consecutive ${needed == 1 ? 'lecture' : 'lectures'} to hit 80%";
      insightIcon = Icons.trending_up_rounded;
    }

    final double theoryPct =
        theoryHeld == 0 ? 100.0 : (theoryAttended / theoryHeld) * 100.0;
    final double practicalPct = practicalHeld == 0
        ? 100.0
        : (practicalAttended / practicalHeld) * 100.0;

    final double bottomInset = MediaQuery.of(context).padding.bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        18,
        6,
        18,
        isLeader ? bottomInset + 104 : bottomInset + 32,
      ),
      children: [
        // 1. LIVE ATTENDANCE SECTION
        _buildLiveAttendanceSection(isDark),
        const SizedBox(height: 14),

        // 2. EXPRESSIVE HERO ATTENDANCE CARD
        Container(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: hairline),
          ),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: fg,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          "PRN $displayPrn",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _buildRoleBadge(
                    isCR: isCR,
                    isAssistCR: isAssistCR,
                    isDark: isDark,
                  ),
                ],
              ),
              const SizedBox(height: 22),

              // Material 3 Expressive Segmented Precision Arc
              SizedBox(
                height: 205,
                width: 240,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    begin: 0.0,
                    end: (percentage / 100.0).clamp(0.0, 1.0),
                  ),
                  duration: const Duration(milliseconds: 950),
                  curve: Curves.easeOutExpo,
                  builder: (context, animatedValue, _) {
                    return CustomPaint(
                      painter: _ExpressiveArcPainter(
                        progress: animatedValue,
                        activeColor: statusColor,
                        trackColor: isDark
                            ? Colors.white.withValues(alpha: 0.09)
                            : Colors.black.withValues(alpha: 0.08),
                        thresholdColor: fg.withValues(alpha: 0.55),
                        thresholdValue: 0.80,
                      ),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: statusColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      statusLabel,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                        color: statusColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "${(animatedValue * 100).toStringAsFixed(1)}%",
                                style: TextStyle(
                                  fontSize: 44,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1.8,
                                  height: 1.0,
                                  color: fg,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                "80% target",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),

              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: percentage < 80.0
                      ? statusColor.withValues(alpha: 0.12)
                      : surfaceHigh,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      insightIcon,
                      size: 16,
                      color: percentage < 80.0 ? statusColor : fg,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        insightText,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: percentage < 80.0 ? statusColor : fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. EXPRESSIVE BENTO STAT TILES
        Row(
          children: [
            Expanded(
              child: _ExpressiveStatTile(
                label: "Attended",
                value: "$attended",
                subLabel: "of $totalHeld lectures",
                icon: Icons.check_rounded,
                accent: statusColor,
                surface: surface,
                surfaceHigh: surfaceHigh,
                hairline: hairline,
                fg: fg,
                muted: muted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ExpressiveStatTile(
                label: "Missed",
                value: "$missed",
                subLabel: missed == 0 ? "Perfect streak" : "lectures skipped",
                icon: missed == 0
                    ? Icons.workspace_premium_rounded
                    : Icons.close_rounded,
                accent: missed == 0
                    ? (isDark
                        ? const Color(0xFF34D399)
                        : const Color(0xFF059669))
                    : (isDark
                        ? const Color(0xFFFB7185)
                        : const Color(0xFFE11D48)),
                surface: surface,
                surfaceHigh: surfaceHigh,
                hairline: hairline,
                fg: fg,
                muted: muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 4. BREAKDOWN CARD
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "BREAKDOWN",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                  color: muted,
                ),
              ),
              const SizedBox(height: 16),
              _ExpressiveBreakdownRow(
                title: "Theory",
                attended: theoryAttended,
                held: theoryHeld,
                percentage: theoryPct,
                barColor: theoryPct < 80.0
                    ? (isDark
                        ? const Color(0xFFFB7185)
                        : const Color(0xFFE11D48))
                    : fg,
                trackColor: isDark
                    ? Colors.white.withValues(alpha: 0.09)
                    : Colors.black.withValues(alpha: 0.08),
                fg: fg,
                muted: muted,
              ),
              const SizedBox(height: 18),
              _ExpressiveBreakdownRow(
                title: "Practical",
                attended: practicalAttended,
                held: practicalHeld,
                percentage: practicalPct,
                barColor: practicalPct < 80.0
                    ? (isDark
                        ? const Color(0xFFFB7185)
                        : const Color(0xFFE11D48))
                    : fg,
                trackColor: isDark
                    ? Colors.white.withValues(alpha: 0.09)
                    : Colors.black.withValues(alpha: 0.08),
                fg: fg,
                muted: muted,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Q&A ACCORDION
        Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: hairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              leading: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: surfaceHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.help_outline_rounded, size: 18, color: fg),
              ),
              title: Text(
                "How to increase attendance?",
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  color: fg,
                ),
              ),
              iconColor: muted,
              collapsedIconColor: muted,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    "Come to College! 🤬",
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoleBadge({
    required bool isCR,
    required bool isAssistCR,
    required bool isDark,
  }) {
    final Color fg = isDark ? const Color(0xFFF7F7F8) : const Color(0xFF09090B);
    final Color surface =
        isDark ? const Color(0xFF141417) : const Color(0xFFFFFFFF);
    final Color surfaceHigh =
        isDark ? const Color(0xFF232329) : const Color(0xFFEEEEF2);

    if (isCR) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: fg,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_rounded, size: 14, color: surface),
            const SizedBox(width: 5),
            Text(
              "CR",
              style: TextStyle(
                color: surface,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      );
    } else if (isAssistCR) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: surfaceHigh,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: fg.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, size: 14, color: fg),
            const SizedBox(width: 5),
            Text(
              "Dept. CR",
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      );
    } else {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: surfaceHigh,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          "Student",
          style: TextStyle(
            color: fg.withValues(alpha: 0.78),
            fontWeight: FontWeight.w700,
            fontSize: 11.5,
          ),
        ),
      );
    }
  }

  Widget _buildLiveAttendanceSection(bool isDark) {
    return StreamBuilder<QuerySnapshot>(
      stream: _activePollStream,
      builder: (context, snapshot) {
        QueryDocumentSnapshot? pollDoc;
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          pollDoc = snapshot.data!.docs.first;
        }

        if (pollDoc == null && widget.batchId == AppConfig.defaultBatchId) {
          return StreamBuilder<QuerySnapshot>(
            stream: _rootActivePollStream,
            builder: (context, rootSnap) {
              if (rootSnap.hasData && rootSnap.data!.docs.isNotEmpty) {
                return _renderActivePoll(rootSnap.data!.docs.first, isDark);
              }
              return _renderEmptyPollState(isDark);
            },
          );
        }

        if (pollDoc == null) {
          return _renderEmptyPollState(isDark);
        }

        return _renderActivePoll(pollDoc, isDark);
      },
    );
  }

  Widget _renderEmptyPollState(bool isDark) {
    final Color surface =
        isDark ? const Color(0xFF141417) : const Color(0xFFFFFFFF);
    final Color surfaceHigh =
        isDark ? const Color(0xFF1E1E23) : const Color(0xFFF1F1F5);
    final Color hairline = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);
    final Color fg = isDark ? const Color(0xFFF7F7F8) : const Color(0xFF09090B);
    final Color muted =
        isDark ? const Color(0xFF9A9AA3) : const Color(0xFF63636E);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: surfaceHigh,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.sensors_off_rounded, color: muted, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "No live attendance poll right now.",
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  "When CR or Dept. CR will start the poll, button will appear here",
                  style: TextStyle(fontSize: 12, color: muted, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _renderActivePoll(QueryDocumentSnapshot doc, bool isDark) {
    final pollData = doc.data() as FirestoreMap;
    final String pollId = doc.id;
    final String lectureName =
        (pollData['lectureName'] ?? 'Lecture').toString();
    final String lectureType = (pollData['lectureType'] ?? 'Theory').toString();
    final bool geofenceEnabled = (pollData['geofenceEnabled'] ?? true) == true;
    final int hostCrRollNo = (pollData['hostCrRollNo'] as num?)?.toInt() ?? -1;
    final Timestamp? expiresAtTs = pollData['expiresAt'] as Timestamp?;
    final DateTime expiresAt = expiresAtTs?.toDate() ?? DateTime.now();

    final FirestoreMap attendanceMap =
        FirestoreMap.from(pollData['attendanceMap'] ?? {});
    final bool isAlreadyPresent =
        attendanceMap[widget.loggedInRollNo.toString()] == true;
    final bool isHostCr = (widget.loggedInRollNo == hostCrRollNo);

    final Color cardBg =
        isDark ? const Color(0xFFF5F5F7) : const Color(0xFF111114);
    final Color cardFg =
        isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final Color cardMuted = isDark
        ? const Color(0xFF09090B).withValues(alpha: 0.62)
        : Colors.white.withValues(alpha: 0.68);
    final Color liveGreen =
        isDark ? const Color(0xFF059669) : const Color(0xFF34D399);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FadeTransition(
                opacity: _liveDotController,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: liveGreen,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                "LIVE POLL • ${lectureType.toUpperCase()}",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: liveGreen,
                ),
              ),
              const Spacer(),
              _PollCountdownBadge(
                key: ValueKey(pollId),
                expiresAt: expiresAt,
                isHostCr: isHostCr,
                isInvertedDark: !isDark,
                onHostExpired: () => _attendanceService.finalizeLivePoll(
                  pollId,
                  batchId: widget.batchId,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            lectureName,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: cardFg,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                geofenceEnabled
                    ? Icons.my_location_rounded
                    : Icons.location_off_outlined,
                size: 14,
                color: cardMuted,
              ),
              const SizedBox(width: 5),
              Text(
                geofenceEnabled
                    ? "250m College Geofence active"
                    : "Geofence disabled by CR",
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: cardMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (isHostCr)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: liveGreen.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_rounded, size: 18, color: liveGreen),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      "You started this poll — Marked Present",
                      style: TextStyle(
                        color: liveGreen,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (isAlreadyPresent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: liveGreen.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_rounded, size: 18, color: liveGreen),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      "Marked Present for this lecture",
                      style: TextStyle(
                        color: liveGreen,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed:
                    _isMarkingPresent ? null : () => _handleMarkPresent(pollId),
                style: FilledButton.styleFrom(
                  backgroundColor: liveGreen,
                  foregroundColor:
                      isDark ? Colors.white : const Color(0xFF052E16),
                  disabledBackgroundColor: liveGreen.withValues(alpha: 0.6),
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
                icon: _isMarkingPresent
                    ? ExpressiveLoader(
                        size: 22,
                        contained: false,
                        color: isDark ? Colors.white : const Color(0xFF052E16),
                      )
                    : const Icon(Icons.fingerprint_rounded, size: 24),
                label: Text(
                  _isMarkingPresent
                      ? "Verifying GPS & Device..."
                      : "Mark Present Now",
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Android 17 / Material 3 Expressive Floating Pill Navigation Bar
class _FloatingExpressiveNavBar extends StatelessWidget {
  final int selectedIndex;
  final bool isDark;
  final ValueChanged<int> onChanged;

  const _FloatingExpressiveNavBar({
    required this.selectedIndex,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final Color barBg = isDark
        ? const Color(0xFF1A1A1F).withValues(alpha: 0.88)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.92);
    final Color borderCol = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);
    final Color activeBg =
        isDark ? const Color(0xFFF7F7F8) : const Color(0xFF09090B);
    final Color activeFg =
        isDark ? const Color(0xFF09090B) : const Color(0xFFF7F7F8);
    final Color inactiveFg =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF63636E);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.14),
                    blurRadius: 28,
                    spreadRadius: -4,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: barBg,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: borderCol, width: 1.1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _navItem(
                          index: 0,
                          label: "Overview",
                          icon: Icons.donut_large_outlined,
                          activeIcon: Icons.donut_large_rounded,
                          activeBg: activeBg,
                          activeFg: activeFg,
                          inactiveFg: inactiveFg,
                        ),
                        const SizedBox(width: 6),
                        _navItem(
                          index: 1,
                          label: "Attendance",
                          icon: Icons.fact_check_outlined,
                          activeIcon: Icons.fact_check_rounded,
                          activeBg: activeBg,
                          activeFg: activeFg,
                          inactiveFg: inactiveFg,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem({
    required int index,
    required String label,
    required IconData icon,
    required IconData activeIcon,
    required Color activeBg,
    required Color activeFg,
    required Color inactiveFg,
  }) {
    final bool selected = selectedIndex == index;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: selected ? 20 : 16,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 20,
              color: selected ? activeFg : inactiveFg,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                letterSpacing: -0.1,
                color: selected ? activeFg : inactiveFg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact circular tonal header button
class _HeaderIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 19, color: fg),
          ),
        ),
      ),
    );
  }
}

/// Material 3 Expressive Bento Stat Tile
class _ExpressiveStatTile extends StatelessWidget {
  final String label;
  final String value;
  final String subLabel;
  final IconData icon;
  final Color accent;
  final Color surface;
  final Color surfaceHigh;
  final Color hairline;
  final Color fg;
  final Color muted;

  const _ExpressiveStatTile({
    required this.label,
    required this.value,
    required this.subLabel,
    required this.icon,
    required this.accent,
    required this.surface,
    required this.surfaceHigh,
    required this.hairline,
    required this.fg,
    required this.muted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: muted,
                ),
              ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 15, color: accent),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.2,
              height: 1.0,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subLabel,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Material 3 Expressive Segmented Linear Progress Row
class _ExpressiveBreakdownRow extends StatelessWidget {
  final String title;
  final int attended;
  final int held;
  final double percentage;
  final Color barColor;
  final Color trackColor;
  final Color fg;
  final Color muted;

  const _ExpressiveBreakdownRow({
    required this.title,
    required this.attended,
    required this.held,
    required this.percentage,
    required this.barColor,
    required this.trackColor,
    required this.fg,
    required this.muted,
  });

  @override
  Widget build(BuildContext context) {
    final double ratio = held == 0 ? 1.0 : (attended / held).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
            const Spacer(),
            Text(
              "$attended/$held",
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              "${percentage.toStringAsFixed(1)}%",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: barColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 10,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: ratio),
            duration: const Duration(milliseconds: 750),
            curve: Curves.easeOutCubic,
            builder: (context, val, _) {
              return CustomPaint(
                painter: _ExpressiveBarPainter(
                  progress: val,
                  activeColor: barColor,
                  trackColor: trackColor,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ExpressiveBarPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;

  _ExpressiveBarPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double h = size.height;
    final double r = h / 2;
    const double gap = 6.0;
    final double p = progress.clamp(0.0, 1.0);
    final double activeW = size.width * p;

    final activePaint = Paint()..color = activeColor;
    final trackPaint = Paint()..color = trackColor;

    if (p > 0.0) {
      final double drawW = math.max(h, activeW);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, drawW.clamp(0, size.width), h),
          Radius.circular(r),
        ),
        activePaint,
      );
    }

    final double trackStart = p > 0.0 ? (math.max(h, activeW) + gap) : 0.0;
    if (trackStart < size.width - h) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackStart, 0, size.width - trackStart, h),
          Radius.circular(r),
        ),
        trackPaint,
      );
      canvas.drawCircle(
        Offset(size.width - r, r),
        2.2,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ExpressiveBarPainter old) {
    return old.progress != progress ||
        old.activeColor != activeColor ||
        old.trackColor != trackColor;
  }
}

/// Custom Material 3 Expressive 240° Precision Arc
class _ExpressiveArcPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;
  final Color thresholdColor;
  final double thresholdValue;

  _ExpressiveArcPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.thresholdColor,
    required this.thresholdValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeWidth = 15.0;
    const double startDeg = 150.0;
    const double totalSweepDeg = 240.0;

    final double radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final Offset center = Offset(size.width / 2, size.height / 2 + 10);
    final Rect arcRect = Rect.fromCircle(center: center, radius: radius);

    const double startRad = startDeg * math.pi / 180.0;
    const double totalSweepRad = totalSweepDeg * math.pi / 180.0;
    final double p = progress.clamp(0.0, 1.0);
    final double activeSweepRad = totalSweepRad * p;
    final double gapRad = (strokeWidth + 6.0) / radius;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    if (p > 0.005) {
      canvas.drawArc(arcRect, startRad, activeSweepRad, false, activePaint);
    }

    final double trackStart =
        p > 0.005 ? startRad + activeSweepRad + gapRad : startRad;
    const double trackEnd = startRad + totalSweepRad;
    if (trackEnd - trackStart > 0.04) {
      canvas.drawArc(
        arcRect,
        trackStart,
        trackEnd - trackStart,
        false,
        trackPaint,
      );

      final Offset endDot = Offset(
        center.dx + radius * math.cos(trackEnd),
        center.dy + radius * math.sin(trackEnd),
      );
      canvas.drawCircle(endDot, 2.6, Paint()..color = activeColor);
    }

    final double threshAngle = startRad + totalSweepRad * thresholdValue;
    final Offset innerTick = Offset(
      center.dx + (radius + strokeWidth / 2 + 4) * math.cos(threshAngle),
      center.dy + (radius + strokeWidth / 2 + 4) * math.sin(threshAngle),
    );
    final Offset outerTick = Offset(
      center.dx + (radius + strokeWidth / 2 + 10) * math.cos(threshAngle),
      center.dy + (radius + strokeWidth / 2 + 10) * math.sin(threshAngle),
    );
    canvas.drawLine(
      innerTick,
      outerTick,
      Paint()
        ..color = thresholdColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ExpressiveArcPainter old) {
    return old.progress != progress ||
        old.activeColor != activeColor ||
        old.trackColor != trackColor;
  }
}

/// Isolated 1-second timer badge so DashboardScreen streams never reconnect
class _PollCountdownBadge extends StatefulWidget {
  final DateTime expiresAt;
  final bool isHostCr;
  final bool isInvertedDark;
  final VoidCallback onHostExpired;

  const _PollCountdownBadge({
    super.key,
    required this.expiresAt,
    required this.isHostCr,
    required this.isInvertedDark,
    required this.onHostExpired,
  });

  @override
  State<_PollCountdownBadge> createState() => _PollCountdownBadgeState();
}

class _PollCountdownBadgeState extends State<_PollCountdownBadge> {
  Timer? _timer;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _checkHostExpiration();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _checkHostExpiration();
      setState(() {});
    });
  }

  void _checkHostExpiration() {
    final rem = widget.expiresAt.difference(DateTime.now()).inSeconds;
    if (rem <= 0 && widget.isHostCr && !_fired) {
      _fired = true;
      Future.microtask(widget.onHostExpired);
    }
  }

  @override
  void didUpdateWidget(covariant _PollCountdownBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt) {
      _fired = false;
      _checkHostExpiration();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rem =
        widget.expiresAt.difference(DateTime.now()).inSeconds.clamp(0, 86400);
    final mm = (rem ~/ 60).toString().padLeft(2, '0');
    final ss = (rem % 60).toString().padLeft(2, '0');

    final Color pillBg = widget.isInvertedDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);
    final Color pillFg =
        widget.isInvertedDark ? Colors.white : const Color(0xFF09090B);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        rem == 0 ? "Closing..." : "$mm:$ss",
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: pillFg,
          fontSize: 12.5,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
