import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/student_model.dart';
import '../services/attendance_service.dart';
import '../services/auth_device_service.dart';
import 'export_card_widget.dart';

class CrAttendanceScreen extends StatefulWidget {
  final int hostCrRollNo;
  final String hostCrName;
  final String batchId;

  const CrAttendanceScreen({
    super.key,
    required this.hostCrRollNo,
    required this.hostCrName,
    this.batchId = AppConfig.defaultBatchId,
  });

  @override
  State<CrAttendanceScreen> createState() => _CrAttendanceScreenState();
}

class _CrAttendanceScreenState extends State<CrAttendanceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _modeTabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AttendanceService _attendanceService = AttendanceService();
  final AuthDeviceService _authService = AuthDeviceService();

  // Mode 1: Automatic Live Poll Controls
  final TextEditingController _pollLectureCtrl =
      TextEditingController(text: "HAP");
  String _selectedLectureType = 'Theory'; // 'Theory' or 'Practical'
  int _selectedDurationSeconds = 300; // Default 5 Mins (300s)
  bool _geofenceEnabled = true; // ON by default
  bool _isStartingPoll = false;

  // Mode 2: Manual Roll Call Controls
  final TextEditingController _manualLectureCtrl =
      TextEditingController(text: "Pharmaceutics");
  String _manualLectureType = 'Theory'; // 'Theory' or 'Practical'
  DateTime _manualLectureDate = DateTime.now();
  final Map<int, bool> _manualRollCallMap = {};
  bool _isSavingManual = false;

  @override
  void initState() {
    super.initState();
    _modeTabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _modeTabController.dispose();
    _pollLectureCtrl.dispose();
    _manualLectureCtrl.dispose();
    super.dispose();
  }

  void _openExportDialog({
    required String lectureName,
    required String lectureType,
    required DateTime date,
    required Map<String, dynamic> attendanceMap,
    List<StudentModel>? roster,
  }) {
    showDialog(
      context: context,
      builder: (_) => ExportCardDialog(
        lectureName: lectureName,
        lectureType: lectureType,
        lectureDate: date,
        attendanceMap: attendanceMap,
        roster: roster,
      ),
    );
  }

  Future<void> _handleStartLivePoll() async {
    final String subject = _pollLectureCtrl.text.trim();
    if (subject.isEmpty) return;

    setState(() => _isStartingPoll = true);
    try {
      await _attendanceService.startLivePoll(
        lectureName: subject,
        lectureType: _selectedLectureType,
        durationSeconds: _selectedDurationSeconds,
        geofenceEnabled: _geofenceEnabled,
        hostCrRollNo: widget.hostCrRollNo,
        hostCrName: widget.hostCrName,
        batchId: widget.batchId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text(
            "📢 Live Poll Started for $subject [$_selectedLectureType]! You (Roll ${widget.hostCrRollNo}) are auto-marked Present.",
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFEF4444),
          content: Text("$e"),
        ),
      );
    } finally {
      if (mounted) setState(() => _isStartingPoll = false);
    }
  }

  Future<void> _handleSaveManualRollCall(List<StudentModel> students) async {
    final String subject = _manualLectureCtrl.text.trim();
    if (subject.isEmpty) return;

    // Ensure all students have a key in map
    for (final s in students) {
      _manualRollCallMap.putIfAbsent(s.rollNo, () => true);
    }

    setState(() => _isSavingManual = true);
    try {
      await _attendanceService.saveManualRollCall(
        lectureName: subject,
        lectureType: _manualLectureType,
        rollCallStatus: _manualRollCallMap,
        hostCrRollNo: widget.hostCrRollNo,
        hostCrName: widget.hostCrName,
        lectureDate: _manualLectureDate,
        batchId: widget.batchId,
      );

      if (!mounted) return;
      final Map<String, dynamic> exportMap = {
        for (final entry in _manualRollCallMap.entries)
          entry.key.toString(): entry.value
      };

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF10B981),
          content: Text("✅ Manual Roll Call Saved & Finalized!"),
        ),
      );

      _openExportDialog(
        lectureName: subject,
        lectureType: _manualLectureType,
        date: _manualLectureDate,
        attendanceMap: exportMap,
        roster: students,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFEF4444),
          content: Text("$e"),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSavingManual = false);
    }
  }

  Future<void> _confirmDeletePoll(String pollId, String lectureName) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardBg(ctx),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppTheme.borderColor(ctx)),
        ),
        title: Row(
          children: [
            const Icon(Icons.delete_forever_rounded, color: Color(0xFFEF4444)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                "Delete Attendance Record?",
                style: TextStyle(
                  color: AppTheme.textPrimary(ctx),
                  fontWeight: FontWeight.bold,
                  fontSize: 16.5,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          "Delete this attendance record? Student total and Theory/Practical counts will be rolled back automatically.",
          style: TextStyle(
            color: AppTheme.textSecondary(ctx),
            fontSize: 13.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              "Cancel",
              style: TextStyle(color: AppTheme.textSecondary(ctx)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text(
              "Delete Record",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _attendanceService.deletePollRecord(
          pollId,
          batchId: widget.batchId,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF10B981),
            content: Text(
              "✅ Attendance record deleted and student stats rolled back successfully.",
            ),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            content: Text("Error deleting record: $e"),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppTheme.cardBg(context),
          child: TabBar(
            controller: _modeTabController,
            indicatorColor: const Color(0xFF2563EB),
            indicatorWeight: 3,
            labelColor: const Color(0xFF2563EB),
            unselectedLabelColor: AppTheme.textSecondary(context),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            tabs: const [
              Tab(icon: Icon(Icons.podcasts_rounded), text: "1. Live Poll"),
              Tab(icon: Icon(Icons.checklist_rtl_rounded), text: "2. Roll Call"),
              Tab(icon: Icon(Icons.history_edu_rounded), text: "3. History/Edit"),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _modeTabController,
            children: [
              _buildAutoLivePollTab(),
              _buildManualRollCallTab(),
              _buildHistoryAndOverrideTab(),
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 1: AUTOMATIC LIVE POLL MODE
  // ===========================================================================
  Widget _buildAutoLivePollTab() {
    final bool isDark = AppTheme.isDark(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.cardBg(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.borderColor(context)),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 2-SEGMENT TOGGLE: [ Theory Lecture | Practical Lab ] (Requirement 2)
                Text(
                  "Lecture Type",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: AppTheme.innerBg(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedLectureType = 'Theory'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _selectedLectureType == 'Theory'
                                  ? const Color(0xFF2563EB)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.menu_book_rounded,
                                  size: 16,
                                  color: _selectedLectureType == 'Theory'
                                      ? Colors.white
                                      : AppTheme.textSecondary(context),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "Theory Lecture",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: _selectedLectureType == 'Theory'
                                        ? Colors.white
                                        : AppTheme.textSecondary(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedLectureType = 'Practical'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _selectedLectureType == 'Practical'
                                  ? const Color(0xFF8B5CF6)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.science_rounded,
                                  size: 16,
                                  color: _selectedLectureType == 'Practical'
                                      ? Colors.white
                                      : AppTheme.textSecondary(context),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "Practical Lab",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: _selectedLectureType == 'Practical'
                                        ? Colors.white
                                        : AppTheme.textSecondary(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Text(
                  "Lecture / Subject Name",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _pollLectureCtrl,
                  style: TextStyle(color: AppTheme.textPrimary(context)),
                  decoration: InputDecoration(
                    hintText: "Enter Subject Name",
                    hintStyle: TextStyle(
                      color: AppTheme.textSecondary(context).withValues(alpha: 0.6),
                    ),
                    prefixIcon: Icon(
                      Icons.school_rounded,
                      color: AppTheme.textSecondary(context),
                    ),
                    filled: true,
                    fillColor: AppTheme.innerBg(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.borderColor(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.borderColor(context)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Color(0xFF2563EB),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppConfig.pharmDSubjects.map((subj) {
                    return ActionChip(
                      label: Text(
                        subj,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textPrimary(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: AppTheme.innerBg(context),
                      side: BorderSide(color: AppTheme.borderColor(context)),
                      onPressed: () {
                        setState(() => _pollLectureCtrl.text = subj);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                Text(
                  "Poll Countdown Timer",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _timerChip("5 Mins", 300),
                    _timerChip("10 Mins", 600),
                    _timerChip("15 Mins", 900),
                    _timerChip("30 Mins", 1800),
                  ],
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: const Color(0xFF2563EB),
                  title: Text(
                    "Enforce 250m College Geofence",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                  subtitle: Text(
                    "ON by default. Covers all wings and labs within 250m radius.",
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                  value: _geofenceEnabled,
                  onChanged: (val) => setState(() => _geofenceEnabled = val),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    gradient: AppTheme.primaryGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ElevatedButton.icon(
                    onPressed: _isStartingPoll ? null : _handleStartLivePoll,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.rocket_launch_rounded),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _isStartingPoll
                            ? "STARTING POLL..."
                            : "START LIVE ATTENDANCE POLL",
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Live Active Poll Monitor
          StreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('batches')
                .doc(widget.batchId)
                .collection('polls')
                .where('isActive', isEqualTo: true)
                .limit(1)
                .snapshots(),
            builder: (context, snap) {
              QueryDocumentSnapshot? activeDoc;
              if (snap.hasData && snap.data!.docs.isNotEmpty) {
                activeDoc = snap.data!.docs.first;
              }

              if (activeDoc == null && widget.batchId == AppConfig.defaultBatchId) {
                return StreamBuilder<QuerySnapshot>(
                  stream: _db
                      .collection('polls')
                      .where('isActive', isEqualTo: true)
                      .limit(1)
                      .snapshots(),
                  builder: (context, rootSnap) {
                    if (rootSnap.hasData && rootSnap.data!.docs.isNotEmpty) {
                      return _renderActivePollCard(rootSnap.data!.docs.first, isDark);
                    }
                    return const SizedBox.shrink();
                  },
                );
              }

              if (activeDoc == null) {
                return const SizedBox.shrink();
              }

              return _renderActivePollCard(activeDoc, isDark);
            },
          ),
        ],
      ),
    );
  }

  Widget _renderActivePollCard(QueryDocumentSnapshot doc, bool isDark) {
    final data = doc.data() as Map<String, dynamic>;
    final String pollType = (data['lectureType'] ?? 'Theory').toString();
    final bool isPractical = (pollType == 'Practical');
    final Map<String, dynamic> attendanceMap =
        Map<String, dynamic>.from(data['attendanceMap'] ?? {});
    final int presentCount =
        attendanceMap.values.where((v) => v == true).length;
    final int totalCount = attendanceMap.length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.4) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF10B981), width: 1.8),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                "🔴 LIVE: ${data['lectureName']}",
                style: TextStyle(
                  fontSize: 16.5,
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
                  pollType.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "$presentCount / $totalCount Present",
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: Color(0xFF10B981),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () async {
              await _attendanceService.finalizeLivePoll(
                doc.id,
                batchId: widget.batchId,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 16,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.stop_circle_rounded),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                "END POLL NOW & FINALIZE ABSENTEES",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timerChip(String label, int seconds) {
    final bool selected = _selectedDurationSeconds == seconds;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: const Color(0xFF2563EB),
      backgroundColor: AppTheme.innerBg(context),
      side: BorderSide(
        color: selected ? const Color(0xFF2563EB) : AppTheme.borderColor(context),
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppTheme.textPrimary(context),
        fontWeight: FontWeight.bold,
      ),
      onSelected: (_) => setState(() => _selectedDurationSeconds = seconds),
    );
  }

  // ===========================================================================
  // TAB 2: MANUAL ROLL CALL MODE (WITH DYNAMIC STUDENTS & LECTURE TYPE TOGGLE)
  // ===========================================================================
  Widget _buildManualRollCallTab() {
    final bool isDark = AppTheme.isDark(context);

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _authService.getStudentsStream(batchId: widget.batchId),
      builder: (context, snapshot) {
        List<StudentModel> students = [];
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          students = snapshot.data!.docs
              .map((d) => StudentModel.fromMap(d.data(), d.id))
              .toList();
        } else if (widget.batchId == AppConfig.defaultBatchId) {
          students = AppConfig.initialRoster
              .map((s) => StudentModel(
                    rollNo: s.rollNo,
                    prn: s.prn,
                    fullName: s.fullName,
                    shortName: s.shortName,
                    isCR: s.isCR,
                  ))
              .toList();
        }

        for (final s in students) {
          _manualRollCallMap.putIfAbsent(s.rollNo, () => true);
        }

        final int presentCount =
            _manualRollCallMap.values.where((v) => v == true).length;
        final int totalCount = students.length;

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              color: AppTheme.cardBg(context),
              child: Column(
                children: [
                  // 2-SEGMENT TOGGLE: [ Theory Lecture | Practical Lab ] (Requirement 2)
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.innerBg(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _manualLectureType = 'Theory'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: _manualLectureType == 'Theory'
                                    ? const Color(0xFF2563EB)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.menu_book_rounded,
                                    size: 15,
                                    color: _manualLectureType == 'Theory'
                                        ? Colors.white
                                        : AppTheme.textSecondary(context),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    "Theory Lecture",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: _manualLectureType == 'Theory'
                                          ? Colors.white
                                          : AppTheme.textSecondary(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _manualLectureType = 'Practical'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: _manualLectureType == 'Practical'
                                    ? const Color(0xFF8B5CF6)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.science_rounded,
                                    size: 15,
                                    color: _manualLectureType == 'Practical'
                                        ? Colors.white
                                        : AppTheme.textSecondary(context),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    "Practical Lab",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: _manualLectureType == 'Practical'
                                          ? Colors.white
                                          : AppTheme.textSecondary(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  TextField(
                    controller: _manualLectureCtrl,
                    style: TextStyle(color: AppTheme.textPrimary(context)),
                    decoration: InputDecoration(
                      labelText: "Lecture / Subject Name",
                      labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                      prefixIcon: Icon(
                        Icons.edit_note_rounded,
                        color: AppTheme.textSecondary(context),
                      ),
                      filled: true,
                      fillColor: AppTheme.innerBg(context),
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: AppTheme.borderColor(context)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: AppTheme.borderColor(context)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF2563EB),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Lecture Date Picker Row
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.innerBg(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          size: 18,
                          color: Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "Date: ${DateFormat('dd MMM yyyy (EEEE)').format(_manualLectureDate)}",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.edit_calendar_rounded, size: 16),
                          label: const Text(
                            "Change Date",
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _manualLectureDate,
                              firstDate: DateTime(2025, 1, 1),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setState(() => _manualLectureDate = picked);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Present: $presentCount / $totalCount",
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF10B981),
                          fontSize: 15,
                        ),
                      ),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () {
                              setState(() {
                                for (final s in students) {
                                  _manualRollCallMap[s.rollNo] = true;
                                }
                              });
                            },
                            child: const Text(
                              "Mark All Present",
                              style: TextStyle(
                                color: Color(0xFF10B981),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                for (final s in students) {
                                  _manualRollCallMap[s.rollNo] = false;
                                }
                              });
                            },
                            child: const Text(
                              "Mark All Absent",
                              style: TextStyle(
                                color: Color(0xFFEF4444),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: students.isEmpty
                  ? Center(
                      child: Text(
                        "No students in this batch.",
                        style: TextStyle(color: AppTheme.textSecondary(context)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: students.length,
                      itemBuilder: (context, index) {
                        final student = students[index];
                        final bool isPresent =
                            _manualRollCallMap[student.rollNo] ?? true;

                        final Color cardBg = isPresent
                            ? (isDark
                                ? const Color(0xFF064E3B).withValues(alpha: 0.35)
                                : const Color(0xFFECFDF5))
                            : (isDark
                                ? const Color(0xFF7F1D1D).withValues(alpha: 0.3)
                                : const Color(0xFFFEF2F2));

                        final Color accentColor = isPresent
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444);

                        return Card(
                          color: cardBg,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: accentColor.withValues(alpha: 0.6)),
                          ),
                          child: ListTile(
                            onTap: () {
                              setState(() {
                                _manualRollCallMap[student.rollNo] = !isPresent;
                              });
                            },
                            leading: CircleAvatar(
                              backgroundColor: accentColor,
                              child: Text(
                                student.rollNo.toString().padLeft(2, '0'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            title: Text(
                              student.fullName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                            subtitle: Text(
                              "PRN: ${student.prn}",
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary(context),
                              ),
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: accentColor,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                isPresent ? "PRESENT" : "ABSENT",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isSavingManual
                      ? null
                      : () => _handleSaveManualRollCall(students),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.save_rounded),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _isSavingManual
                          ? "SAVING ATTENDANCE..."
                          : "SAVE & FINALIZE ATTENDANCE",
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ===========================================================================
  // TAB 3: LECTURE HISTORY, OVERRIDE, DELETE RECORD & EXPORT (WITH TYPE BADGES)
  // ===========================================================================
  Widget _buildHistoryAndOverrideTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('batches')
          .doc(widget.batchId)
          .collection('polls')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots(),
      builder: (context, snapshot) {
        List<QueryDocumentSnapshot> docs = [];
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          docs = snapshot.data!.docs;
        }

        if (docs.isEmpty && widget.batchId == AppConfig.defaultBatchId) {
          return StreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('polls')
                .orderBy('createdAt', descending: true)
                .limit(30)
                .snapshots(),
            builder: (context, rootSnap) {
              if (rootSnap.hasData && rootSnap.data!.docs.isNotEmpty) {
                return _renderHistoryList(rootSnap.data!.docs);
              }
              return Center(
                child: Text(
                  "No lectures recorded yet.",
                  style: TextStyle(color: AppTheme.textSecondary(context)),
                ),
              );
            },
          );
        }

        if (docs.isEmpty) {
          return Center(
            child: Text(
              "No lectures recorded yet.",
              style: TextStyle(color: AppTheme.textSecondary(context)),
            ),
          );
        }

        return _renderHistoryList(docs);
      },
    );
  }

  Widget _renderHistoryList(List<QueryDocumentSnapshot> docs) {
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: docs.length,
      itemBuilder: (context, index) {
        final doc = docs[index];
        final data = doc.data() as Map<String, dynamic>;
        final String pollId = doc.id;
        final String lectureName =
            (data['lectureName'] ?? 'Lecture').toString();
        final String lectureType =
            (data['lectureType'] ?? 'Theory').toString();
        final bool isPractical = (lectureType == 'Practical');

        final Timestamp? createdTs = data['createdAt'] as Timestamp?;
        final DateTime date = createdTs?.toDate() ?? DateTime.now();
        final Map<String, dynamic> attendanceMap =
            Map<String, dynamic>.from(data['attendanceMap'] ?? {});
        final int presentCount =
            attendanceMap.values.where((v) => v == true).length;
        final int totalCount = attendanceMap.length;

        return Card(
          color: AppTheme.cardBg(context),
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.borderColor(context)),
          ),
          child: ExpansionTile(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    lectureName,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
                // [Theory] or [Practical] Badge (Requirement 2)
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
            subtitle: Text(
              "${DateFormat('dd MMM yyyy, hh:mm a').format(date)} • Present: $presentCount/$totalCount",
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary(context),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: "Export 1-Pager Image",
                  icon: const Icon(
                    Icons.image_outlined,
                    color: Color(0xFF10B981),
                  ),
                  onPressed: () {
                    _openExportDialog(
                      lectureName: lectureName,
                      lectureType: lectureType,
                      date: date,
                      attendanceMap: attendanceMap,
                    );
                  },
                ),
                IconButton(
                  tooltip: "Delete Poll Record",
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFEF4444),
                  ),
                  onPressed: () {
                    _confirmDeletePoll(pollId, lectureName);
                  },
                ),
              ],
            ),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {
                        _openExportDialog(
                          lectureName: lectureName,
                          lectureType: lectureType,
                          date: date,
                          attendanceMap: attendanceMap,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.share_rounded),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          "EXPORT 1-PAGER IMAGE FOR WHATSAPP",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "Post-Poll Override: Tap any student below to toggle Present/Absent (auto-updates cumulative & $lectureType stats):",
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.isDark(context)
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFD97706),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _authService.getStudentsStream(batchId: widget.batchId),
                      builder: (context, sSnap) {
                        List<StudentModel> students = [];
                        if (sSnap.hasData && sSnap.data!.docs.isNotEmpty) {
                          students = sSnap.data!.docs
                              .map((d) => StudentModel.fromMap(d.data(), d.id))
                              .toList();
                        } else {
                          // Build from attendanceMap keys if student docs not found
                          for (final key in attendanceMap.keys) {
                            final roll = int.tryParse(key);
                            if (roll != null) {
                              students.add(StudentModel(
                                rollNo: roll,
                                prn: "",
                                fullName: "Roll $roll",
                                shortName: "Roll $roll",
                              ));
                            }
                          }
                          students.sort((a, b) => a.rollNo.compareTo(b.rollNo));
                        }

                        return Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: students.map((student) {
                            final bool isPres =
                                attendanceMap[student.rollNo.toString()] == true;
                            return ActionChip(
                              backgroundColor: isPres
                                  ? const Color(0xFF065F46)
                                  : const Color(0xFF991B1B),
                              side: BorderSide(
                                color: isPres
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFFF87171),
                              ),
                              label: Text(
                                "${student.rollNo.toString().padLeft(2, '0')}. ${student.shortName}",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              onPressed: () async {
                                await _attendanceService
                                    .toggleStudentAttendanceOverride(
                                  pollId: pollId,
                                  rollNo: student.rollNo,
                                  newPresentStatus: !isPres,
                                  batchId: widget.batchId,
                                );
                              },
                            );
                          }).toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
