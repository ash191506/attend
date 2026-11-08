import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/app_config.dart';
import '../services/attendance_service.dart';
import 'export_card_widget.dart';

class CrAttendanceScreen extends StatefulWidget {
  final int hostCrRollNo;
  final String hostCrName;

  const CrAttendanceScreen({
    super.key,
    required this.hostCrRollNo,
    required this.hostCrName,
  });

  @override
  State<CrAttendanceScreen> createState() => _CrAttendanceScreenState();
}

class _CrAttendanceScreenState extends State<CrAttendanceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _modeTabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AttendanceService _attendanceService = AttendanceService();

  // Mode 1: Automatic Live Poll Controls
  final TextEditingController _pollLectureCtrl =
      TextEditingController(text: "HAP");
  int _selectedDurationSeconds = 120; // Default 2 mins
  bool _geofenceEnabled = true; // ON by default as requested
  bool _isStartingPoll = false;

  // Mode 2: Manual Roll Call Controls
  final TextEditingController _manualLectureCtrl =
      TextEditingController(text: "Pharmaceutics");
  final Map<int, bool> _manualRollCallMap = {
    for (int i = 1; i <= 32; i++) i: true
  };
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
    required DateTime date,
    required Map<String, dynamic> attendanceMap,
  }) {
    showDialog(
      context: context,
      builder: (_) => ExportCardDialog(
        lectureName: lectureName,
        lectureDate: date,
        attendanceMap: attendanceMap,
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
        durationSeconds: _selectedDurationSeconds,
        geofenceEnabled: _geofenceEnabled,
        hostCrRollNo: widget.hostCrRollNo,
        hostCrName: widget.hostCrName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text(
            "📢 Live Poll Started for $subject! You (Roll ${widget.hostCrRollNo}) are auto-marked Present.",
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.redAccent, content: Text("$e")),
      );
    } finally {
      if (mounted) setState(() => _isStartingPoll = false);
    }
  }

  Future<void> _handleSaveManualRollCall() async {
    final String subject = _manualLectureCtrl.text.trim();
    if (subject.isEmpty) return;

    setState(() => _isSavingManual = true);
    try {
      await _attendanceService.saveManualRollCall(
        lectureName: subject,
        rollCallStatus: _manualRollCallMap,
        hostCrRollNo: widget.hostCrRollNo,
        hostCrName: widget.hostCrName,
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
        date: DateTime.now(),
        attendanceMap: exportMap,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.redAccent, content: Text("$e")),
      );
    } finally {
      if (mounted) setState(() => _isSavingManual = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: const Color(0xFF1E293B),
          child: TabBar(
            controller: _modeTabController,
            indicatorColor: const Color(0xFF10B981),
            labelColor: const Color(0xFF10B981),
            unselectedLabelColor: Colors.white60,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            tabs: const [
              Tab(icon: Icon(Icons.podcasts_rounded), text: "1. Live Poll"),
              Tab(
                  icon: Icon(Icons.checklist_rtl_rounded),
                  text: "2. Roll Call"),
              Tab(
                  icon: Icon(Icons.history_edu_rounded),
                  text: "3. History/Edit"),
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Lecture / Subject Name",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _pollLectureCtrl,
                  decoration: InputDecoration(
                    hintText: "Enter Subject Name",
                    prefixIcon: const Icon(Icons.school_rounded),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppConfig.pharmDSubjects.map((subj) {
                    return ActionChip(
                      label: Text(subj, style: const TextStyle(fontSize: 12)),
                      backgroundColor: const Color(0xFF0F172A),
                      onPressed: () {
                        setState(() => _pollLectureCtrl.text = subj);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                const Text(
                  "Poll Countdown Timer",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    _timerChip("1 Min", 60),
                    _timerChip("2 Min", 120),
                    _timerChip("3 Min", 180),
                    _timerChip("5 Min", 300),
                  ],
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: const Color(0xFF10B981),
                  title: const Text(
                    "Enforce 100m College Geofence",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: const Text(
                    "ON by default. Blocks Fake GPS & students outside GCOP campus.",
                    style: TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  value: _geofenceEnabled,
                  onChanged: (val) => setState(() => _geofenceEnabled = val),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isStartingPoll ? null : _handleStartLivePoll,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.rocket_launch_rounded),
                    label: const Text(
                      "START LIVE ATTENDANCE POLL",
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Live Active Poll Monitor (Real-time Counter + Stop & Finalize)
          StreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('polls')
                .where('isActive', isEqualTo: true)
                .limit(1)
                .snapshots(),
            builder: (context, snap) {
              if (!snap.hasData || snap.data!.docs.isEmpty) {
                return const SizedBox.shrink();
              }
              final doc = snap.data!.docs.first;
              final data = doc.data() as Map<String, dynamic>;
              final Map<String, dynamic> attendanceMap =
                  Map<String, dynamic>.from(data['attendanceMap'] ?? {});
              final int presentCount =
                  attendanceMap.values.where((v) => v == true).length;

              return Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF064E3B).withOpacity(0.4),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF10B981), width: 2),
                ),
                child: Column(
                  children: [
                    Text(
                      "🔴 LIVE: ${data['lectureName']}",
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "$presentCount / 32 Present",
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await _attendanceService.finalizeLivePoll(doc.id);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.stop_circle_rounded),
                      label: const Text(
                        "END POLL NOW & FINALIZE ABSENTEES",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              );
            },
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
      selectedColor: const Color(0xFF6366F1),
      onSelected: (_) => setState(() => _selectedDurationSeconds = seconds),
    );
  }

  // ===========================================================================
  // TAB 2: MANUAL ROLL CALL MODE
  // ===========================================================================
  Widget _buildManualRollCallTab() {
    final int presentCount =
        _manualRollCallMap.values.where((v) => v == true).length;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          color: const Color(0xFF1E293B),
          child: Column(
            children: [
              TextField(
                controller: _manualLectureCtrl,
                decoration: InputDecoration(
                  labelText: "Lecture / Subject Name",
                  prefixIcon: const Icon(Icons.edit_note_rounded),
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Present: $presentCount / 32",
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
                            for (int i = 1; i <= 32; i++) {
                              _manualRollCallMap[i] = true;
                            }
                          });
                        },
                        child: const Text(
                          "Mark All Present",
                          style: TextStyle(color: Color(0xFF10B981)),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            for (int i = 1; i <= 32; i++) {
                              _manualRollCallMap[i] = false;
                            }
                          });
                        },
                        child: const Text(
                          "Mark All Absent",
                          style: TextStyle(color: Colors.redAccent),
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
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: AppConfig.initialRoster.length,
            itemBuilder: (context, index) {
              final student = AppConfig.initialRoster[index];
              final bool isPresent =
                  _manualRollCallMap[student.rollNo] ?? false;

              return Card(
                color: isPresent
                    ? const Color(0xFF064E3B).withOpacity(0.45)
                    : const Color(0xFF7F1D1D).withOpacity(0.35),
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isPresent
                        ? const Color(0xFF10B981)
                        : const Color(0xFFEF4444),
                  ),
                ),
                child: ListTile(
                  onTap: () {
                    setState(() {
                      _manualRollCallMap[student.rollNo] = !isPresent;
                    });
                  },
                  leading: CircleAvatar(
                    backgroundColor: isPresent
                        ? const Color(0xFF10B981)
                        : const Color(0xFFEF4444),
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
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: Colors.white,
                    ),
                  ),
                  subtitle: Text(
                    "PRN: ${student.prn}",
                    style: const TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isPresent
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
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
              onPressed: _isSavingManual ? null : _handleSaveManualRollCall,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.save_rounded),
              label: Text(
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
      ],
    );
  }

  // ===========================================================================
  // TAB 3: LECTURE HISTORY, POST-POLL OVERRIDE & 1-PAGER EXPORT
  // ===========================================================================
  Widget _buildHistoryAndOverrideTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('polls')
          .orderBy('createdAt', descending: true)
          .limit(25)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return const Center(
            child: Text(
              "No lectures recorded yet.",
              style: TextStyle(color: Colors.white54),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final doc = docs[index];
            final data = doc.data() as Map<String, dynamic>;
            final String pollId = doc.id;
            final String lectureName =
                (data['lectureName'] ?? 'Lecture').toString();
            final Timestamp? createdTs = data['createdAt'] as Timestamp?;
            final DateTime date = createdTs?.toDate() ?? DateTime.now();
            final Map<String, dynamic> attendanceMap =
                Map<String, dynamic>.from(data['attendanceMap'] ?? {});
            final int presentCount =
                attendanceMap.values.where((v) => v == true).length;

            return Card(
              color: const Color(0xFF1E293B),
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Colors.white12),
              ),
              child: ExpansionTile(
                title: Text(
                  lectureName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: Colors.white,
                  ),
                ),
                subtitle: Text(
                  "${DateFormat('dd MMM yyyy, hh:mm a').format(date)} • Present: $presentCount/32",
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
                trailing: IconButton(
                  tooltip: "Export 1-Pager Image",
                  icon: const Icon(
                    Icons.image_outlined,
                    color: Color(0xFF10B981),
                  ),
                  onPressed: () {
                    _openExportDialog(
                      lectureName: lectureName,
                      date: date,
                      attendanceMap: attendanceMap,
                    );
                  },
                ),
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            _openExportDialog(
                              lectureName: lectureName,
                              date: date,
                              attendanceMap: attendanceMap,
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.share_rounded),
                          label: const Text(
                            "EXPORT 1-PAGER IMAGE FOR WHATSAPP",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          "Post-Poll Override: Tap any student below to toggle Present/Absent (auto-updates their cumulative %):",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.amberAccent,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: AppConfig.initialRoster.map((student) {
                            final bool isPres =
                                attendanceMap[student.rollNo.toString()] ==
                                    true;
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
                                );
                              },
                            );
                          }).toList(),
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
      },
    );
  }
}
