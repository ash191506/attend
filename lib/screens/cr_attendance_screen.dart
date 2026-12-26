import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/student_model.dart';
import '../services/attendance_service.dart';
import '../services/auth_device_service.dart';
import '../widgets/expressive_loader.dart';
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

  late Stream<QuerySnapshot> _activePollStream;
  late Stream<QuerySnapshot> _rootActivePollStream;
  late Stream<QuerySnapshot> _historyStream;
  late Stream<QuerySnapshot> _rootHistoryStream;

  // Shared live roster across Roll Call & History tabs
  StreamSubscription<QuerySnapshot<FirestoreMap>>? _studentsSub;
  List<StudentModel> _students = [];

  // Mode 1: Automatic Live Poll Controls
  final TextEditingController _pollLectureCtrl =
      TextEditingController(text: "HAP");
  String _selectedLectureType = 'Theory';
  int _selectedDurationSeconds = 300;
  bool _geofenceEnabled = true;
  bool _isStartingPoll = false;

  // Mode 2: Manual Roll Call Controls
  final TextEditingController _manualLectureCtrl =
      TextEditingController(text: "Pharmaceutics");
  String _manualLectureType = 'Theory';
  DateTime _manualLectureDate = DateTime.now();
  final Map<int, bool> _manualRollCallMap = {};
  bool _isSavingManual = false;

  @override
  void initState() {
    super.initState();
    _modeTabController = TabController(length: 3, vsync: this);
    _initStreams();
  }

  void _initStreams() {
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

    _historyStream = _db
        .collection('batches')
        .doc(widget.batchId)
        .collection('polls')
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots();

    _rootHistoryStream = _db
        .collection('polls')
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots();

    _studentsSub?.cancel();
    _studentsSub =
        _authService.getStudentsStream(batchId: widget.batchId).listen(
      (snap) {
        List<StudentModel> loaded = [];
        if (snap.docs.isNotEmpty) {
          loaded = snap.docs
              .map((d) => StudentModel.fromMap(d.data(), d.id))
              .toList();
        } else if (widget.batchId == AppConfig.defaultBatchId) {
          loaded = AppConfig.initialRoster
              .map((s) => StudentModel(
                    rollNo: s.rollNo,
                    prn: s.prn,
                    fullName: s.fullName,
                    shortName: s.shortName,
                    isCR: s.isCR,
                  ))
              .toList();
        }
        for (final s in loaded) {
          _manualRollCallMap.putIfAbsent(s.rollNo, () => true);
        }
        if (mounted) {
          setState(() => _students = loaded);
        }
      },
      onError: (_) {},
    );
  }

  @override
  void didUpdateWidget(covariant CrAttendanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.batchId != widget.batchId) {
      _initStreams();
    }
  }

  @override
  void dispose() {
    _studentsSub?.cancel();
    _modeTabController.dispose();
    _pollLectureCtrl.dispose();
    _manualLectureCtrl.dispose();
    super.dispose();
  }

  void _openExportDialog({
    required String lectureName,
    required String lectureType,
    required DateTime date,
    required FirestoreMap attendanceMap,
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
          backgroundColor: AppTheme.green(context),
          content: Text(
            "Live Poll started for $subject ($_selectedLectureType). Roll ${widget.hostCrRollNo} auto-marked Present.",
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.red(context),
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
      final FirestoreMap exportMap = {
        for (final entry in _manualRollCallMap.entries)
          entry.key.toString(): entry.value
      };

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.green(context),
          content: const Text(
            "Manual Roll Call saved and finalized.",
            style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
          ),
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
          backgroundColor: AppTheme.red(context),
          content: Text("$e"),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSavingManual = false);
    }
  }

  Future<void> _confirmDeletePoll(String pollId, String lectureName) async {
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);
    final Color red = AppTheme.red(context);

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: red.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.delete_outline_rounded, color: red, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "Delete Record?",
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
          "Delete \"$lectureName\"? Student total and Theory/Practical counts will roll back automatically.",
          style: TextStyle(color: muted, fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text("Cancel", style: TextStyle(color: muted)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: red,
              foregroundColor: Colors.white,
            ),
            child: const Text("Delete"),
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
          SnackBar(
            backgroundColor: AppTheme.green(context),
            content: const Text(
              "Record deleted and attendance stats rolled back.",
              style:
                  TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.red(context),
            content: Text("Error deleting record: $e"),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color surface = AppTheme.cardBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
          child: Container(
            height: 48,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: AppTheme.hairline(context)),
            ),
            child: TabBar(
              controller: _modeTabController,
              dividerColor: Colors.transparent,
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: BoxDecoration(
                color: fg,
                borderRadius: BorderRadius.circular(99),
              ),
              labelColor: surface,
              unselectedLabelColor: muted,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                letterSpacing: -0.1,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
              tabs: const [
                Tab(text: "Live Poll"),
                Tab(text: "Roll Call"),
                Tab(text: "History"),
              ],
            ),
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

  Widget _buildLectureTypeToggle({
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    final Color inner = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color card = AppTheme.cardBg(context);
    final Color muted = AppTheme.textSecondary(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: inner,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        children: ['Theory', 'Practical'].map((type) {
          final bool selected = value == type;
          final bool isTheory = type == 'Theory';
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(type),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? fg : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isTheory
                          ? Icons.menu_book_rounded
                          : Icons.science_rounded,
                      size: 15,
                      color: selected ? card : muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isTheory ? "Theory" : "Practical",
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: selected ? card : muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ===========================================================================
  // TAB 1: AUTOMATIC LIVE POLL MODE
  // ===========================================================================
  Widget _buildAutoLivePollTab() {
    final bool isDark = AppTheme.isDark(context);
    final Color surface = AppTheme.cardBg(context);
    final Color inner = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);
    final double bottomInset = MediaQuery.of(context).padding.bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(18, 4, 18, bottomInset + 104),
      children: [
        StreamBuilder<QuerySnapshot>(
          stream: _activePollStream,
          builder: (context, snap) {
            QueryDocumentSnapshot? activeDoc;
            if (snap.hasData && snap.data!.docs.isNotEmpty) {
              activeDoc = snap.data!.docs.first;
            }

            if (activeDoc == null &&
                widget.batchId == AppConfig.defaultBatchId) {
              return StreamBuilder<QuerySnapshot>(
                stream: _rootActivePollStream,
                builder: (context, rootSnap) {
                  if (rootSnap.hasData && rootSnap.data!.docs.isNotEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _renderActivePollCard(
                          rootSnap.data!.docs.first, isDark),
                    );
                  }
                  return const SizedBox.shrink();
                },
              );
            }

            if (activeDoc == null) {
              return const SizedBox.shrink();
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _renderActivePollCard(activeDoc, isDark),
            );
          },
        ),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppTheme.hairline(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "LECTURE TYPE",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: muted,
                ),
              ),
              const SizedBox(height: 10),
              _buildLectureTypeToggle(
                value: _selectedLectureType,
                onChanged: (v) => setState(() => _selectedLectureType = v),
              ),
              const SizedBox(height: 20),
              Text(
                "SUBJECT",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: muted,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _pollLectureCtrl,
                style: TextStyle(color: fg, fontWeight: FontWeight.w700),
                decoration: const InputDecoration(
                  hintText: "Enter Subject Name",
                  prefixIcon: Icon(Icons.school_outlined, size: 20),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppConfig.pharmDSubjects.map((subj) {
                  final bool isSelected = _pollLectureCtrl.text.trim() == subj;
                  return GestureDetector(
                    onTap: () => setState(() => _pollLectureCtrl.text = subj),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: isSelected ? fg : inner,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        subj,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? surface : fg,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text(
                "DURATION",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: muted,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _timerPill("5m", 300),
                  const SizedBox(width: 8),
                  _timerPill("10m", 600),
                  const SizedBox(width: 8),
                  _timerPill("15m", 900),
                  const SizedBox(width: 8),
                  _timerPill("30m", 1800),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: inner,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: surface,
                  activeTrackColor: AppTheme.green(context),
                  title: Text(
                    "250m College Geofence",
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: fg,
                    ),
                  ),
                  subtitle: Text(
                    "Verifies GPS within campus wings & labs",
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  value: _geofenceEnabled,
                  onChanged: (val) => setState(() => _geofenceEnabled = val),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  onPressed: _isStartingPoll ? null : _handleStartLivePoll,
                  icon: _isStartingPoll
                      ? ExpressiveLoader(
                          size: 20,
                          contained: false,
                          color: surface,
                        )
                      : const Icon(Icons.sensors_rounded, size: 22),
                  label: Text(
                    _isStartingPoll
                        ? "Starting Live Poll..."
                        : "Start Live Poll",
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _renderActivePollCard(QueryDocumentSnapshot doc, bool isDark) {
    final data = doc.data() as FirestoreMap;
    final String pollType = (data['lectureType'] ?? 'Theory').toString();
    final FirestoreMap attendanceMap =
        FirestoreMap.from(data['attendanceMap'] ?? {});
    final int presentCount =
        attendanceMap.values.where((v) => v == true).length;
    final int totalCount = attendanceMap.length;

    final Color cardBg =
        isDark ? const Color(0xFFF5F5F7) : const Color(0xFF111114);
    final Color cardFg =
        isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final Color green =
        isDark ? const Color(0xFF059669) : const Color(0xFF34D399);
    final Color red =
        isDark ? const Color(0xFFE11D48) : const Color(0xFFFB7185);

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
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: green, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                "LIVE NOW • ${pollType.toUpperCase()}",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: green,
                ),
              ),
              const Spacer(),
              Text(
                "$presentCount / $totalCount",
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                  color: cardFg,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            (data['lectureName'] ?? 'Lecture').toString(),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
              color: cardFg,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: () async {
                await _attendanceService.finalizeLivePoll(
                  doc.id,
                  batchId: widget.batchId,
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: red,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.stop_circle_outlined, size: 20),
              label: const Text("End Poll & Finalize"),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timerPill(String label, int seconds) {
    final bool selected = _selectedDurationSeconds == seconds;
    final Color fg = AppTheme.textPrimary(context);
    final Color surface = AppTheme.cardBg(context);
    final Color inner = AppTheme.innerBg(context);

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedDurationSeconds = seconds),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? fg : inner,
            borderRadius: BorderRadius.circular(16),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? surface : fg,
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 2: MANUAL ROLL CALL MODE
  // ===========================================================================
  Widget _buildManualRollCallTab() {
    final Color surface = AppTheme.cardBg(context);
    final Color inner = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);
    final Color green = AppTheme.green(context);
    final Color red = AppTheme.red(context);
    final double bottomInset = MediaQuery.of(context).padding.bottom;

    final int presentCount =
        _students.where((s) => _manualRollCallMap[s.rollNo] == true).length;
    final int totalCount = _students.length;

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(18, 4, 18, 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppTheme.hairline(context)),
          ),
          child: Column(
            children: [
              _buildLectureTypeToggle(
                value: _manualLectureType,
                onChanged: (v) => setState(() => _manualLectureType = v),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manualLectureCtrl,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                      decoration: const InputDecoration(
                        hintText: "Subject Name",
                        prefixIcon: Icon(Icons.edit_note_rounded, size: 20),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () async {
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
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 13),
                      decoration: BoxDecoration(
                        color: inner,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.calendar_today_rounded,
                              size: 15, color: fg),
                          const SizedBox(width: 6),
                          Text(
                            DateFormat('dd MMM').format(_manualLectureDate),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              color: fg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: green.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      "$presentCount / $totalCount Present",
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: green,
                        fontSize: 12.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      setState(() {
                        for (final s in _students) {
                          _manualRollCallMap[s.rollNo] = true;
                        }
                      });
                    },
                    child: Text(
                      "All P",
                      style:
                          TextStyle(color: green, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      setState(() {
                        for (final s in _students) {
                          _manualRollCallMap[s.rollNo] = false;
                        }
                      });
                    },
                    child: Text(
                      "All A",
                      style: TextStyle(color: red, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _students.isEmpty
              ? Center(
                  child: Text(
                    "No students in this batch.",
                    style: TextStyle(color: muted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
                  itemCount: _students.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final student = _students[index];
                    final bool isPresent =
                        _manualRollCallMap[student.rollNo] ?? true;
                    final Color tone = isPresent ? green : red;

                    return Material(
                      color: surface,
                      borderRadius: BorderRadius.circular(20),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _manualRollCallMap[student.rollNo] = !isPresent;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isPresent
                                  ? AppTheme.hairline(context)
                                  : red.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: tone.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  student.rollNo.toString().padLeft(2, '0'),
                                  style: TextStyle(
                                    color: tone,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13.5,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      student.fullName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: fg,
                                      ),
                                    ),
                                    Text(
                                      "PRN ${student.prn}",
                                      style: TextStyle(
                                          fontSize: 11.5, color: muted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isPresent
                                      ? green
                                      : red.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  isPresent ? "PRESENT" : "ABSENT",
                                  style: TextStyle(
                                    color: isPresent ? Colors.white : red,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    letterSpacing: 0.4,
                                  ),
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
        Padding(
          padding: EdgeInsets.fromLTRB(18, 6, 18, bottomInset + 90),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed: _isSavingManual
                  ? null
                  : () => _handleSaveManualRollCall(_students),
              icon: _isSavingManual
                  ? ExpressiveLoader(
                      size: 20,
                      contained: false,
                      color: surface,
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(
                _isSavingManual
                    ? "Saving Attendance..."
                    : "Save & Finalize ($presentCount/$totalCount)",
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 3: LECTURE HISTORY, OVERRIDE, DELETE & EXPORT
  // ===========================================================================
  Widget _buildHistoryAndOverrideTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _historyStream,
      builder: (context, snapshot) {
        List<QueryDocumentSnapshot> docs = [];
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          docs = snapshot.data!.docs;
        }

        if (docs.isEmpty && widget.batchId == AppConfig.defaultBatchId) {
          return StreamBuilder<QuerySnapshot>(
            stream: _rootHistoryStream,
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
    final Color surface = AppTheme.cardBg(context);
    final Color inner = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);
    final Color green = AppTheme.green(context);
    final Color red = AppTheme.red(context);
    final double bottomInset = MediaQuery.of(context).padding.bottom;

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(18, 4, 18, bottomInset + 104),
      itemCount: docs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final doc = docs[index];
        final data = doc.data() as FirestoreMap;
        final String pollId = doc.id;
        final String lectureName =
            (data['lectureName'] ?? 'Lecture').toString();
        final String lectureType = (data['lectureType'] ?? 'Theory').toString();

        final Timestamp? createdTs = data['createdAt'] as Timestamp?;
        final DateTime date = createdTs?.toDate() ?? DateTime.now();
        final FirestoreMap attendanceMap =
            FirestoreMap.from(data['attendanceMap'] ?? {});
        final int presentCount =
            attendanceMap.values.where((v) => v == true).length;
        final int totalCount = attendanceMap.length;

        final List<StudentModel> students = _students.isNotEmpty
            ? _students
            : (attendanceMap.keys
                .map(int.tryParse)
                .whereType<int>()
                .map((r) => StudentModel(
                      rollNo: r,
                      prn: "",
                      fullName: "Roll $r",
                      shortName: "Roll $r",
                    ))
                .toList()
              ..sort((a, b) => a.rollNo.compareTo(b.rollNo)));

        return Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppTheme.hairline(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      lectureName,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        letterSpacing: -0.2,
                        color: fg,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: inner,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      lectureType.toUpperCase(),
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  "${DateFormat('dd MMM yyyy · hh:mm a').format(date)}  •  $presentCount/$totalCount",
                  style: TextStyle(
                    fontSize: 12,
                    color: muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: "Share 1-Pager Image",
                    icon: Icon(Icons.ios_share_rounded, color: fg, size: 20),
                    onPressed: () {
                      _openExportDialog(
                        lectureName: lectureName,
                        lectureType: lectureType,
                        date: date,
                        attendanceMap: attendanceMap,
                        roster: students,
                      );
                    },
                  ),
                  IconButton(
                    tooltip: "Delete Record",
                    icon: Icon(Icons.delete_outline_rounded,
                        color: red, size: 20),
                    onPressed: () => _confirmDeletePoll(pollId, lectureName),
                  ),
                ],
              ),
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () {
                      _openExportDialog(
                        lectureName: lectureName,
                        lectureType: lectureType,
                        date: date,
                        attendanceMap: attendanceMap,
                        roster: students,
                      );
                    },
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text("Export Image for WhatsApp"),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    "TAP TO OVERRIDE ($lectureType stats auto-sync)",
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: muted,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: students.map((student) {
                      final bool isPres =
                          attendanceMap[student.rollNo.toString()] == true;
                      return GestureDetector(
                        onTap: () async {
                          await _attendanceService
                              .toggleStudentAttendanceOverride(
                            pollId: pollId,
                            rollNo: student.rollNo,
                            newPresentStatus: !isPres,
                            batchId: widget.batchId,
                          );
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 7),
                          decoration: BoxDecoration(
                            color: isPres
                                ? green.withValues(alpha: 0.16)
                                : red.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: isPres
                                  ? green.withValues(alpha: 0.5)
                                  : red.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            "${student.rollNo.toString().padLeft(2, '0')} · ${student.shortName}",
                            style: TextStyle(
                              color: isPres ? green : red,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
