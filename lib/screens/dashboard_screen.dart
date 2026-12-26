import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_gauges/gauges.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../services/attendance_service.dart';
import '../services/auth_device_service.dart';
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
  Timer? _countdownTimer;
  DateTime _now = DateTime.now();
  late AnimationController _pulseController;
  String _batchDisplayName = AppConfig.defaultBatchName;
  Timer? _streamFallbackTimer;
  bool _useFallback = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
      lowerBound: 0.96,
      upperBound: 1.04,
    )..repeat(reverse: true);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });

    _streamFallbackTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _useFallback = true);
      }
    });

    _loadBatchInfo();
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
    _countdownTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _fallbackStudentData() {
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF10B981),
          content: Text(
            "✅ Attendance Marked Present Successfully!",
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.cardBg(ctx),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.borderColor(ctx)),
          ),
          title: Row(
            children: [
              const Icon(Icons.gpp_bad_rounded, color: Color(0xFFEF4444)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Attendance Blocked",
                  style: TextStyle(
                    color: AppTheme.textPrimary(ctx),
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            e.toString().replaceAll('Exception: ', ''),
            style: TextStyle(color: AppTheme.textSecondary(ctx)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                "OK",
                style: TextStyle(
                  color: Color(0xFF2563EB),
                  fontWeight: FontWeight.bold,
                ),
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

    return StreamBuilder<DocumentSnapshot>(
      stream: _db
          .collection('batches')
          .doc(widget.batchId)
          .collection('students')
          .doc(widget.loggedInRollNo.toString())
          .snapshots(),
      builder: (context, studentSnap) {
        // Fallback to root students if default batch and scoped doc not found
        if ((!studentSnap.hasData || !studentSnap.data!.exists) &&
            widget.batchId == AppConfig.defaultBatchId) {
          return StreamBuilder<DocumentSnapshot>(
            stream: _db
                .collection('students')
                .doc(widget.loggedInRollNo.toString())
                .snapshots(),
            builder: (context, rootSnap) {
              if (rootSnap.hasData && rootSnap.data!.exists) {
                return _buildDashboardUI(rootSnap.data!, isDark);
              }
              if (rootSnap.hasError || studentSnap.hasError || _useFallback) {
                return _buildDashboardFromMap(_fallbackStudentData(), isDark);
              }
              return Scaffold(
                backgroundColor: AppTheme.scaffoldBg(context),
                body: const Center(child: CircularProgressIndicator()),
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
          backgroundColor: AppTheme.scaffoldBg(context),
          body: const Center(child: CircularProgressIndicator()),
        );
      },
    );
  }

  Widget _buildDashboardUI(DocumentSnapshot doc, bool isDark) {
    return _buildDashboardFromMap(
      doc.data() as Map<String, dynamic>? ?? {},
      isDark,
    );
  }

  Widget _buildDashboardFromMap(Map<String, dynamic> studentData, bool isDark) {
    final String fullName =
        (studentData['fullName'] ?? 'STUDENT').toString();
    final String shortName =
        (studentData['shortName'] ?? 'Student').toString();
    final bool isCR = (studentData['isCR'] ?? false) as bool;
    final bool isAssistCR = (studentData['isAssistCR'] ?? false) as bool;
    final bool isLeader = widget.isCrSession || isCR || isAssistCR;

    final int attended = (studentData['lecturesAttended'] ?? 0) as int;
    final int totalHeld = (studentData['totalLecturesHeld'] ?? 0) as int;
    final int missed = (totalHeld - attended).clamp(0, 9999);
    final double percentage =
        totalHeld == 0 ? 100.0 : (attended / totalHeld) * 100.0;

    final int theoryHeld = (studentData['theoryHeld'] ?? 0) as int;
    final int theoryAttended = (studentData['theoryAttended'] ?? 0) as int;
    final int practicalHeld = (studentData['practicalHeld'] ?? 0) as int;
    final int practicalAttended = (studentData['practicalAttended'] ?? 0) as int;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.cardBg(context),
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  AppConfig.appTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: 0.4,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _selectedBottomTab == 0
                      ? (isLeader ? "• Leadership" : "• Dashboard")
                      : "• CR Manager",
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ],
            ),
            Text(
              "Roll No ${widget.loggedInRollNo.toString().padLeft(2, '0')} • $_batchDisplayName • GCOP",
              style: TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: isDark ? "Switch to Light Mode" : "Switch to Dark Mode",
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: isDark ? Colors.amberAccent : const Color(0xFF0F172A),
            ),
            onPressed: toggleAppTheme,
          ),
          if (isLeader)
            IconButton(
              tooltip: "CR Access, Roster & Batch Settings",
              icon: const Icon(
                Icons.tune_rounded,
                color: Color(0xFF2563EB),
              ),
              onPressed: () {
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
          IconButton(
            tooltip: "Logout",
            icon: const Icon(Icons.logout_rounded, color: Color(0xFFEF4444)),
            onPressed: _handleLogout,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _selectedBottomTab == 0
          ? _buildStudentDashboardTab(
              fullName: fullName,
              isCR: isCR,
              isAssistCR: isAssistCR,
              attended: attended,
              totalHeld: totalHeld,
              missed: missed,
              percentage: percentage,
              theoryHeld: theoryHeld,
              theoryAttended: theoryAttended,
              practicalHeld: practicalHeld,
              practicalAttended: practicalAttended,
            )
          : CrAttendanceScreen(
              hostCrRollNo: widget.loggedInRollNo,
              hostCrName: shortName,
              batchId: widget.batchId,
            ),
      bottomNavigationBar: isLeader
          ? NavigationBar(
              backgroundColor: AppTheme.cardBg(context),
              selectedIndex: _selectedBottomTab,
              onDestinationSelected: (idx) {
                setState(() => _selectedBottomTab = idx);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.speed_rounded),
                  label: 'My Dashboard',
                ),
                NavigationDestination(
                  icon: Icon(Icons.fact_check_rounded),
                  label: 'Attendance Manager',
                ),
              ],
            )
          : null,
    );
  }

  Widget _buildStudentDashboardTab({
    required String fullName,
    required bool isCR,
    required bool isAssistCR,
    required int attended,
    required int totalHeld,
    required int missed,
    required double percentage,
    required int theoryHeld,
    required int theoryAttended,
    required int practicalHeld,
    required int practicalAttended,
  }) {
    final bool isBelow80 = percentage < 80.0;
    final bool isDark = AppTheme.isDark(context);

    // Natural 3-tier colors (Requirement 3): >=80% emerald, 65-79% warm amber, <65% soft coral-red
    final Color statusColor = percentage >= 80.0
        ? const Color(0xFF10B981)
        : (percentage >= 65.0
            ? const Color(0xFFF59E0B)
            : const Color(0xFFF43F5E));

    final double theoryPct =
        theoryHeld == 0 ? 100.0 : (theoryAttended / theoryHeld) * 100.0;
    final double practicalPct =
        practicalHeld == 0 ? 100.0 : (practicalAttended / practicalHeld) * 100.0;

    final double theoryProgress =
        theoryHeld == 0 ? 1.0 : (theoryAttended / theoryHeld).clamp(0.0, 1.0);
    final double practicalProgress = practicalHeld == 0
        ? 1.0
        : (practicalAttended / practicalHeld).clamp(0.0, 1.0);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. SPEEDOMETER ATTENDANCE CARD (TOP HERO CARD)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.cardBg(context),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isBelow80
                    ? statusColor.withValues(alpha: 0.5)
                    : AppTheme.borderColor(context),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.3)
                      : const Color(0xFF64748B).withValues(alpha: 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                // Card Header: Full Name + Stylized Role Badge Pill (Requirement 4)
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
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.textPrimary(context),
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "PRN: 20263050${widget.loggedInRollNo.toString().padLeft(2, '0')}",
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildRoleBadge(isCR: isCR, isAssistCR: isAssistCR, isDark: isDark),
                  ],
                ),
                const SizedBox(height: 12),

                // Radial Speedometer Gauge (Natural, Executive Instrument Aesthetic)
                SizedBox(
                  height: 215,
                  child: SfRadialGauge(
                    axes: <RadialAxis>[
                      RadialAxis(
                        minimum: 0,
                        maximum: 100,
                        startAngle: 150,
                        endAngle: 30,
                        showLabels: true,
                        showTicks: true,
                        axisLabelStyle: GaugeTextStyle(
                          color: AppTheme.textSecondary(context),
                          fontSize: 11,
                        ),
                        majorTickStyle: MajorTickStyle(
                          color: AppTheme.borderColor(context),
                        ),
                        minorTickStyle: MinorTickStyle(
                          color: AppTheme.borderColor(context),
                        ),
                        axisLineStyle: AxisLineStyle(
                          thickness: 16,
                          thicknessUnit: GaugeSizeUnit.logicalPixel,
                          cornerStyle: CornerStyle.bothCurve,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.07),
                        ),
                        ranges: <GaugeRange>[
                          // Soft, natural 3-tier muted background zones
                          GaugeRange(
                            startValue: 0,
                            endValue: 65,
                            color: const Color(0xFFE11D48).withValues(alpha: isDark ? 0.16 : 0.12),
                            startWidth: 16,
                            endWidth: 16,
                            sizeUnit: GaugeSizeUnit.logicalPixel,
                          ),
                          GaugeRange(
                            startValue: 65,
                            endValue: 80,
                            color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.18 : 0.14),
                            startWidth: 16,
                            endWidth: 16,
                            sizeUnit: GaugeSizeUnit.logicalPixel,
                          ),
                          GaugeRange(
                            startValue: 80,
                            endValue: 100,
                            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.20 : 0.16),
                            startWidth: 16,
                            endWidth: 16,
                            sizeUnit: GaugeSizeUnit.logicalPixel,
                          ),
                        ],
                        pointers: <GaugePointer>[
                          // Single smooth RangePointer with bothCurve and SweepGradient progress arc
                          RangePointer(
                            value: percentage.clamp(0.0, 100.0),
                            width: 16,
                            sizeUnit: GaugeSizeUnit.logicalPixel,
                            cornerStyle: CornerStyle.bothCurve,
                            enableAnimation: true,
                            animationDuration: 900,
                            gradient: const SweepGradient(
                              colors: <Color>[
                                Color(0xFFE11D48),
                                Color(0xFFF59E0B),
                                Color(0xFF10B981),
                              ],
                              stops: <double>[0.35, 0.72, 0.95],
                            ),
                          ),
                          // Clean MarkerPointer at 80 to indicate 80% threshold naturally
                          MarkerPointer(
                            value: 80,
                            markerType: MarkerType.invertedTriangle,
                            markerHeight: 9,
                            markerWidth: 9,
                            markerOffset: 5,
                            color: isDark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B),
                            elevation: 2,
                          ),
                          // Sleek metallic/slate needle & knob style
                          NeedlePointer(
                            value: percentage.clamp(0.0, 100.0),
                            enableAnimation: true,
                            animationDuration: 900,
                            needleLength: 0.68,
                            needleStartWidth: 1.2,
                            needleEndWidth: 4.5,
                            needleColor: isDark
                                ? const Color(0xFFF8FAFC)
                                : const Color(0xFF1E293B),
                            knobStyle: KnobStyle(
                              knobRadius: 0.08,
                              sizeUnit: GaugeSizeUnit.factor,
                              color: isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFF1E293B),
                              borderColor: isDark
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFF94A3B8),
                              borderWidth: 0.025,
                            ),
                          ),
                        ],
                        annotations: <GaugeAnnotation>[
                          GaugeAnnotation(
                            angle: 90,
                            positionFactor: 0.75,
                            widget: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  "${percentage.toStringAsFixed(1)}%",
                                  style: TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    color: statusColor,
                                  ),
                                ),
                                Text(
                                  "80% Min Required",
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Clean summary line below speedometer
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.innerBg(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    child: Text(
                      "Theory: $theoryAttended/$theoryHeld • Practical: $practicalAttended/$practicalHeld",
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                  ),
                ),

                // Warning Banner if < 80%
                if (isBelow80) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: statusColor),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            percentage < 65.0
                                ? "⚠️ CRITICAL: Attendance below 65%! Attend upcoming lectures."
                                : "⚠️ WARNING: Attendance below 80%! Attend upcoming lectures.",
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // THEORY VS PRACTICAL BREAKDOWN BARS (Requirement 2)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.innerBg(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Column(
                    children: [
                      // Theory Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFF2563EB),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                "Theory:",
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            "$theoryAttended/$theoryHeld (${theoryPct.toStringAsFixed(1)}%)",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: theoryPct < 80.0
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: theoryProgress,
                          minHeight: 8,
                          backgroundColor: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            theoryPct < 80.0
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF2563EB),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Practical Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFF8B5CF6),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                "Practical:",
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            "$practicalAttended/$practicalHeld (${practicalPct.toStringAsFixed(1)}%)",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: practicalPct < 80.0
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: practicalProgress,
                          minHeight: 8,
                          backgroundColor: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            practicalPct < 80.0
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF8B5CF6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 2 Square Stat Pills Row (Overall Missed / Attended)
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.innerBg(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: (missed == 0
                                    ? const Color(0xFF10B981)
                                    : statusColor)
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              "Lectures Missed",
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              "$missed",
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: missed == 0
                                    ? const Color(0xFF10B981)
                                    : statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.innerBg(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: statusColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              "Attended",
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              "$attended / $totalHeld",
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 2. LIVE ATTENDANCE SECTION (MIDDLE SECTION)
          _buildLiveAttendanceSection(),
          const SizedBox(height: 20),

          // 3. FUN Q&A ACCORDION SECTION (BOTTOM OF DASHBOARD)
          Text(
            "Q&A",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.textSecondary(context),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.cardBg(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: const Icon(
                  Icons.help_outline_rounded,
                  color: Color(0xFF2563EB),
                ),
                title: Text(
                  "How to increase attendance?",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                childrenPadding: const EdgeInsets.only(
                    left: 20, right: 20, bottom: 20, top: 4),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Come to College! 🤬",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildRoleBadge({
    required bool isCR,
    required bool isAssistCR,
    required bool isDark,
  }) {
    if (isCR) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF2563EB).withValues(alpha: 0.35),
              blurRadius: 8,
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.workspace_premium_rounded, size: 15, color: Colors.white),
            SizedBox(width: 4),
            Text(
              "CR",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    } else if (isAssistCR) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
          ),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
              blurRadius: 8,
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_user_rounded, size: 14, color: Colors.white),
            SizedBox(width: 4),
            Text(
              "Dept. CR",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      );
    } else {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF27272A) : const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.person_rounded,
              size: 15,
              color: isDark ? Colors.white70 : const Color(0xFF0F172A),
            ),
            const SizedBox(width: 4),
            Text(
              "Student",
              style: TextStyle(
                color: isDark ? Colors.white70 : const Color(0xFF0F172A),
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }
  }

  Widget _buildLiveAttendanceSection() {
    final bool isDark = AppTheme.isDark(context);

    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('batches')
          .doc(widget.batchId)
          .collection('polls')
          .where('isActive', isEqualTo: true)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        QueryDocumentSnapshot? pollDoc;
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          pollDoc = snapshot.data!.docs.first;
        }

        // Fallback to root polls if default batch
        if (pollDoc == null && widget.batchId == AppConfig.defaultBatchId) {
          return StreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('polls')
                .where('isActive', isEqualTo: true)
                .limit(1)
                .snapshots(),
            builder: (context, rootSnap) {
              if (rootSnap.hasData && rootSnap.data!.docs.isNotEmpty) {
                return _renderActivePoll(rootSnap.data!.docs.first, isDark);
              }
              return _renderEmptyPollState();
            },
          );
        }

        if (pollDoc == null) {
          return _renderEmptyPollState();
        }

        return _renderActivePoll(pollDoc, isDark);
      },
    );
  }

  // EXACT EMPTY STATE TEXT (Requirement 5)
  Widget _renderEmptyPollState() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.sensors_off_rounded,
            color: AppTheme.textSecondary(context),
            size: 32,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "No live attendance poll right now.",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "When CR or Dept. CR will start the poll, button will appear here",
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _renderActivePoll(QueryDocumentSnapshot doc, bool isDark) {
    final pollData = doc.data() as Map<String, dynamic>;
    final String pollId = doc.id;
    final String lectureName =
        (pollData['lectureName'] ?? 'Lecture').toString();
    final String lectureType =
        (pollData['lectureType'] ?? 'Theory').toString();
    final bool isPractical = (lectureType == 'Practical');
    final bool geofenceEnabled =
        (pollData['geofenceEnabled'] ?? true) as bool;
    final int hostCrRollNo = (pollData['hostCrRollNo'] ?? -1) as int;
    final Timestamp expiresAtTs = pollData['expiresAt'] as Timestamp;
    final DateTime expiresAt = expiresAtTs.toDate();

    final int remainingSecs = expiresAt.difference(_now).inSeconds;

    // Auto-Finalize Poll when countdown hits 00:00
    if (remainingSecs <= 0) {
      Future.microtask(() => _attendanceService.finalizeLivePoll(
            pollId,
            batchId: widget.batchId,
          ));
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.cardBg(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.borderColor(context)),
        ),
        child: const Center(
          child: Text(
            "Poll time expired! Finalizing attendance records...",
            style: TextStyle(
              color: Color(0xFFD97706),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }

    final String mm = (remainingSecs ~/ 60).toString().padLeft(2, '0');
    final String ss = (remainingSecs % 60).toString().padLeft(2, '0');

    final Map<String, dynamic> attendanceMap =
        Map<String, dynamic>.from(pollData['attendanceMap'] ?? {});
    final bool isAlreadyPresent =
        attendanceMap[widget.loggedInRollNo.toString()] == true;
    final bool isHostCr = (widget.loggedInRollNo == hostCrRollNo);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF091E13) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF10B981),
          width: 1.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.podcasts_rounded, color: Color(0xFF10B981)),
                  const SizedBox(width: 8),
                  Text(
                    lectureName,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: isPractical ? const Color(0xFF8B5CF6) : const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      lectureType.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFEF4444)),
                ),
                child: Text(
                  "⏱ $mm:$ss",
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFEF4444),
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                geofenceEnabled
                    ? Icons.location_on_rounded
                    : Icons.location_off_rounded,
                size: 15,
                color: geofenceEnabled
                    ? const Color(0xFF10B981)
                    : AppTheme.textSecondary(context),
              ),
              const SizedBox(width: 4),
              Text(
                geofenceEnabled
                    ? "250m College Geofence Active"
                    : "Geofence Disabled by CR",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: geofenceEnabled
                    ? const Color(0xFF10B981)
                    : AppTheme.textSecondary(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (isHostCr)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: const Text(
                "You started this poll — Marked Present Automatically ✅",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF10B981),
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            )
          else if (isAlreadyPresent)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF10B981)),
                  SizedBox(width: 8),
                  Text(
                    "You are Marked PRESENT for this lecture! ✅",
                    style: TextStyle(
                      color: Color(0xFF10B981),
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            )
          else
            ScaleTransition(
              scale: _pulseController,
              child: ElevatedButton.icon(
                onPressed: _isMarkingPresent
                    ? null
                    : () => _handleMarkPresent(pollId),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 6,
                ),
                icon: _isMarkingPresent
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.fingerprint_rounded, size: 28),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _isMarkingPresent
                        ? "VERIFYING GPS & DEVICE..."
                        : "MARK PRESENT NOW",
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
