import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_gauges/gauges.dart';
import '../services/attendance_service.dart';
import '../services/auth_device_service.dart';
import 'cr_attendance_screen.dart';
import 'cr_settings_modal.dart';
import 'login_screen.dart';

class DashboardScreen extends StatefulWidget {
  final int loggedInRollNo;
  final bool isCrSession;

  const DashboardScreen({
    super.key,
    required this.loggedInRollNo,
    required this.isCrSession,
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

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
      lowerBound: 0.96,
      upperBound: 1.04,
    )..repeat(reverse: true);

    // Tick every second to update live poll countdown & auto-finalize on timeout
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _handleMarkPresent(String pollId) async {
    setState(() => _isMarkingPresent = true);
    try {
      await _attendanceService.markPresentInLivePoll(
        pollId: pollId,
        studentRollNo: widget.loggedInRollNo,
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
          backgroundColor: const Color(0xFF1E293B),
          title: const Row(
            children: [
              Icon(Icons.gpp_bad_rounded, color: Colors.redAccent),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Attendance Blocked",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            e.toString().replaceAll('Exception: ', ''),
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("OK"),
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
    return StreamBuilder<DocumentSnapshot>(
      stream: _db
          .collection('students')
          .doc(widget.loggedInRollNo.toString())
          .snapshots(),
      builder: (context, studentSnap) {
        if (!studentSnap.hasData || !studentSnap.data!.exists) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final studentData =
            studentSnap.data!.data() as Map<String, dynamic>? ?? {};
        final String fullName =
            (studentData['fullName'] ?? 'STUDENT').toString();
        final String shortName =
            (studentData['shortName'] ?? 'Student').toString();
        final bool isCR =
            widget.isCrSession || ((studentData['isCR'] ?? false) as bool);
        final int attended = (studentData['lecturesAttended'] ?? 0) as int;
        final int totalHeld = (studentData['totalLecturesHeld'] ?? 0) as int;
        final int missed = (totalHeld - attended).clamp(0, 9999);
        final double percentage =
            totalHeld == 0 ? 100.0 : (attended / totalHeld) * 100.0;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF1E293B),
            elevation: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _selectedBottomTab == 0
                      ? "Student & CR Dashboard"
                      : "CR Attendance Manager",
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                Text(
                  "Roll No ${widget.loggedInRollNo.toString().padLeft(2, '0')} • First Year Pharm D",
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ],
            ),
            actions: [
              if (isCR)
                IconButton(
                  tooltip: "CR Access, Device Lock & Geofence Settings",
                  icon:
                      const Icon(Icons.tune_rounded, color: Colors.amberAccent),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => const CrSettingsModal(),
                    );
                  },
                ),
              IconButton(
                tooltip: "Logout",
                icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                onPressed: _handleLogout,
              ),
            ],
          ),
          body: _selectedBottomTab == 0
              ? _buildStudentDashboardTab(
                  fullName: fullName,
                  isCR: isCR,
                  attended: attended,
                  totalHeld: totalHeld,
                  missed: missed,
                  percentage: percentage,
                )
              : CrAttendanceScreen(
                  hostCrRollNo: widget.loggedInRollNo,
                  hostCrName: shortName,
                ),
          bottomNavigationBar: isCR
              ? NavigationBar(
                  backgroundColor: const Color(0xFF1E293B),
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
      },
    );
  }

  Widget _buildStudentDashboardTab({
    required String fullName,
    required bool isCR,
    required int attended,
    required int totalHeld,
    required int missed,
    required double percentage,
  }) {
    final bool isBelow80 = percentage < 80.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. SPEEDOMETER ATTENDANCE CARD (TOP HERO CARD)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isBelow80
                    ? Colors.redAccent.withOpacity(0.5)
                    : Colors.white12,
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                // Card Header: Full Name + Stylized Role Badge Pill
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fullName,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "PRN: 20263050${widget.loggedInRollNo.toString().padLeft(2, '0')}",
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isCR
                              ? [
                                  const Color(0xFFF59E0B),
                                  const Color(0xFF8B5CF6)
                                ]
                              : [
                                  const Color(0xFF3B82F6),
                                  const Color(0xFF1D4ED8)
                                ],
                        ),
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: (isCR ? Colors.amber : Colors.blue)
                                .withOpacity(0.3),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isCR
                                ? Icons.workspace_premium_rounded
                                : Icons.person_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isCR ? "CR" : "Student",
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Radial Speedometer Gauge (0% to 100% with 80% Threshold)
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
                        axisLineStyle: const AxisLineStyle(
                          thickness: 0.18,
                          thicknessUnit: GaugeSizeUnit.factor,
                          color: Colors.white10,
                        ),
                        ranges: <GaugeRange>[
                          GaugeRange(
                            startValue: 0,
                            endValue: 80,
                            color: const Color(0xFFEF4444),
                            startWidth: 0.18,
                            endWidth: 0.18,
                            sizeUnit: GaugeSizeUnit.factor,
                          ),
                          GaugeRange(
                            startValue: 80,
                            endValue: 100,
                            color: const Color(0xFF10B981),
                            startWidth: 0.18,
                            endWidth: 0.18,
                            sizeUnit: GaugeSizeUnit.factor,
                          ),
                        ],
                        pointers: <GaugePointer>[
                          NeedlePointer(
                            value: percentage,
                            enableAnimation: true,
                            animationDuration: 900,
                            needleLength: 0.68,
                            needleStartWidth: 1,
                            needleEndWidth: 5,
                            needleColor: Colors.white,
                            knobStyle: const KnobStyle(
                              knobRadius: 0.08,
                              color: Color(0xFF6366F1),
                              borderColor: Colors.white,
                              borderWidth: 0.02,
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
                                    color: isBelow80
                                        ? const Color(0xFFEF4444)
                                        : const Color(0xFF10B981),
                                  ),
                                ),
                                const Text(
                                  "80% Min Required",
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white54,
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

                // Warning Banner if < 80%
                if (isBelow80) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.redAccent),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            color: Colors.redAccent),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "⚠️ WARNING: Attendance below 80%! Attend upcoming lectures.",
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 2 Square Stat Pills Row
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.redAccent.withOpacity(0.3),
                          ),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              "Lectures Missed",
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white60,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              "$missed",
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: Colors.redAccent,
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
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFF10B981).withOpacity(0.3),
                          ),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              "Attended",
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white60,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              "$attended / $totalHeld",
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF10B981),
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
          const Text(
            "Q&A",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: const ExpansionTile(
                leading: Icon(
                  Icons.help_outline_rounded,
                  color: Colors.amberAccent,
                ),
                title: Text(
                  "How to increase attendance?",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Colors.white,
                  ),
                ),
                childrenPadding:
                    EdgeInsets.only(left: 20, right: 20, bottom: 20, top: 4),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Come to College! 🤬",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: Colors.amberAccent,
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

  Widget _buildLiveAttendanceSection() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('polls')
          .where('isActive', isEqualTo: true)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: const Row(
              children: [
                Icon(Icons.sensors_off_rounded,
                    color: Colors.white38, size: 32),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "No live attendance poll right now.",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        "When CR Yash or Samiksha starts a poll, the button will appear here.",
                        style: TextStyle(fontSize: 12, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        final pollDoc = snapshot.data!.docs.first;
        final pollData = pollDoc.data() as Map<String, dynamic>;
        final String pollId = pollDoc.id;
        final String lectureName =
            (pollData['lectureName'] ?? 'Lecture').toString();
        final bool geofenceEnabled =
            (pollData['geofenceEnabled'] ?? true) as bool;
        final int hostCrRollNo = (pollData['hostCrRollNo'] ?? -1) as int;
        final Timestamp expiresAtTs = pollData['expiresAt'] as Timestamp;
        final DateTime expiresAt = expiresAtTs.toDate();

        final int remainingSecs = expiresAt.difference(_now).inSeconds;

        // Auto-Finalize Poll when countdown hits 00:00 (marks remaining students Absent)
        if (remainingSecs <= 0) {
          Future.microtask(() => _attendanceService.finalizeLivePoll(pollId));
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Center(
              child: Text(
                "Poll time expired! Finalizing attendance records...",
                style: TextStyle(color: Colors.amberAccent),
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
            gradient: const LinearGradient(
              colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF10B981),
              width: 2,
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
                      const Icon(Icons.podcasts_rounded,
                          color: Color(0xFF10B981)),
                      const SizedBox(width: 8),
                      Text(
                        lectureName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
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
                      color: Colors.redAccent.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.redAccent),
                    ),
                    child: Text(
                      "⏱ $mm:$ss",
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Colors.redAccent,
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
                    color:
                        geofenceEnabled ? Colors.amberAccent : Colors.white54,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    geofenceEnabled
                        ? "100m College Geofence Active"
                        : "Geofence Disabled by CR",
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          geofenceEnabled ? Colors.amberAccent : Colors.white54,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (isHostCr)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.15),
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
                    color: const Color(0xFF10B981).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF10B981)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_rounded,
                          color: Color(0xFF10B981)),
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
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 8,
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
                        : const Icon(Icons.fingerprint_rounded, size: 30),
                    label: Text(
                      _isMarkingPresent
                          ? "VERIFYING GPS & DEVICE..."
                          : "MARK PRESENT NOW",
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
