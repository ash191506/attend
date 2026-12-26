import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/batch_model.dart';
import '../models/student_model.dart';
import '../services/attendance_service.dart';
import '../services/auth_device_service.dart';

class CrSettingsModal extends StatefulWidget {
  final String batchId;
  final bool isMainCR;

  const CrSettingsModal({
    super.key,
    this.batchId = AppConfig.defaultBatchId,
    this.isMainCR = true,
  });

  @override
  State<CrSettingsModal> createState() => _CrSettingsModalState();
}

class _CrSettingsModalState extends State<CrSettingsModal>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AuthDeviceService _authService = AuthDeviceService();
  final AttendanceService _attendanceService = AttendanceService();

  late String _activeBatchId;

  // Tab: CR Access & Whitelist (All 6 Leadership Fields - Requirement 4)
  final TextEditingController _cr1EmailCtrl = TextEditingController();
  final TextEditingController _cr2EmailCtrl = TextEditingController();
  int _cr1RollNo = AppConfig.defaultCr1RollNo;
  int _cr2RollNo = AppConfig.defaultCr2RollNo;
  int _assistCr1RollNo = AppConfig.defaultAssistCr1RollNo;
  int _assistCr2RollNo = AppConfig.defaultAssistCr2RollNo;
  bool _isSavingCr = false;

  // Tab: Batches
  final TextEditingController _newBatchIdCtrl = TextEditingController();
  final TextEditingController _newBatchNameCtrl = TextEditingController();
  bool _isCreatingBatch = false;

  // Tab: Backfill Past Attendance & Lecture Totals
  final TextEditingController _totalHeldCtrl =
      TextEditingController(text: "0");
  final TextEditingController _theoryHeldCtrl =
      TextEditingController(text: "0");
  final TextEditingController _practicalHeldCtrl =
      TextEditingController(text: "0");
  final Map<int, TextEditingController> _attendedControllers = {};
  bool _isSavingBackfill = false;
  bool _isUpdatingTotals = false;

  @override
  void initState() {
    super.initState();
    _activeBatchId = widget.batchId;
    _tabController = TabController(length: 5, vsync: this);
    _loadCurrentSettings();
  }

  Future<void> _loadCurrentSettings() async {
    try {
      DocumentSnapshot snap = await _authService.configRef(_activeBatchId).get();
      if (!snap.exists) {
        snap = await _db.collection('config').doc('cr_settings').get();
      }

      final data = (snap.data() as Map<String, dynamic>?) ?? {};
      if (mounted) {
        setState(() {
          _cr1EmailCtrl.text =
              (data['cr1Email'] ?? AppConfig.defaultCr1Email).toString();
          _cr1RollNo = (data['cr1RollNo'] ?? AppConfig.defaultCr1RollNo) as int;
          _cr2EmailCtrl.text =
              (data['cr2Email'] ?? AppConfig.defaultCr2Email).toString();
          _cr2RollNo = (data['cr2RollNo'] ?? AppConfig.defaultCr2RollNo) as int;
          _assistCr1RollNo =
              (data['assistCr1RollNo'] ?? AppConfig.defaultAssistCr1RollNo) as int;
          _assistCr2RollNo =
              (data['assistCr2RollNo'] ?? AppConfig.defaultAssistCr2RollNo) as int;
        });
      }

      // Preload student current attendance counts & lecture held totals for backfill tab
      final studentsSnap = await _authService.studentsRef(_activeBatchId).get();
      int highestHeld = (data['totalLecturesHeld'] ?? 0) as int;
      int highestTheory = (data['theoryHeld'] ?? 0) as int;
      int highestPractical = (data['practicalHeld'] ?? 0) as int;

      for (final doc in studentsSnap.docs) {
        final sData = doc.data();
        final int rNo = (sData['rollNo'] ?? 0) as int;
        final int attended = (sData['lecturesAttended'] ?? 0) as int;
        final int held = (sData['totalLecturesHeld'] ?? 0) as int;
        final int tHeld = (sData['theoryHeld'] ?? 0) as int;
        final int pHeld = (sData['practicalHeld'] ?? 0) as int;
        if (held > highestHeld) highestHeld = held;
        if (tHeld > highestTheory) highestTheory = tHeld;
        if (pHeld > highestPractical) highestPractical = pHeld;
        _attendedControllers[rNo] = TextEditingController(text: attended.toString());
      }
      if (mounted) {
        _totalHeldCtrl.text = highestHeld.toString();
        _theoryHeldCtrl.text = highestTheory.toString();
        _practicalHeldCtrl.text = highestPractical.toString();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    _cr1EmailCtrl.dispose();
    _cr2EmailCtrl.dispose();
    _newBatchIdCtrl.dispose();
    _newBatchNameCtrl.dispose();
    _totalHeldCtrl.dispose();
    _theoryHeldCtrl.dispose();
    _practicalHeldCtrl.dispose();
    for (final ctrl in _attendedControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  // 1. SAVE CR & DEPT. CR LEADERSHIP CONFIGURATION (Requirement 4)
  Future<void> _saveCrSettings() async {
    if (!widget.isMainCR) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFEF4444),
          content: Text("Only Main CRs can modify CR & Dept. CR roles"),
        ),
      );
      return;
    }

    setState(() => _isSavingCr = true);
    try {
      await _authService.updateCrLeadershipSettings(
        batchId: _activeBatchId,
        newCr1Email: _cr1EmailCtrl.text,
        newCr1RollNo: _cr1RollNo,
        newCr2Email: _cr2EmailCtrl.text,
        newCr2RollNo: _cr2RollNo,
        newAssistCr1RollNo: _assistCr1RollNo,
        newAssistCr2RollNo: _assistCr2RollNo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF10B981),
          content: Text("✅ CR & Dept. CR Whitelist & Badges Updated Live!"),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: const Color(0xFFEF4444), content: Text("Error: $e")),
      );
    } finally {
      if (mounted) setState(() => _isSavingCr = false);
    }
  }

  // SAVE CUSTOM LECTURE TOTALS (THEORY & PRACTICAL)
  Future<void> _handleSaveLectureTotals() async {
    final int? theoryHeld = int.tryParse(_theoryHeldCtrl.text.trim());
    final int? practicalHeld = int.tryParse(_practicalHeldCtrl.text.trim());
    final int? totalHeld = int.tryParse(_totalHeldCtrl.text.trim());

    if (theoryHeld == null || theoryHeld < 0 ||
        practicalHeld == null || practicalHeld < 0 ||
        totalHeld == null || totalHeld < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFEF4444),
          content: Text("Please enter non-negative counts for Theory, Practical, and Total."),
        ),
      );
      return;
    }

    setState(() => _isUpdatingTotals = true);
    try {
      await _attendanceService.updateLectureTotals(
        theoryHeld: theoryHeld,
        practicalHeld: practicalHeld,
        totalLecturesHeld: totalHeld,
        batchId: _activeBatchId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text("✅ Lecture Totals updated (Theory: $theoryHeld, Practical: $practicalHeld, Total: $totalHeld)!"),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: const Color(0xFFEF4444), content: Text("Error: $e")),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingTotals = false);
    }
  }

  // 2. ADD STUDENT DIALOG (Requirement 3)
  void _openAddStudentDialog() {
    final rollCtrl = TextEditingController();
    final fullCtrl = TextEditingController();
    final shortCtrl = TextEditingController();
    final prnCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardBg(ctx),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppTheme.borderColor(ctx)),
        ),
        title: Row(
          children: [
            const Icon(Icons.person_add_rounded, color: Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Text(
              "Add New Student",
              style: TextStyle(
                color: AppTheme.textPrimary(ctx),
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: rollCtrl,
                keyboardType: TextInputType.number,
                style: TextStyle(color: AppTheme.textPrimary(ctx)),
                decoration: InputDecoration(
                  labelText: "Roll Number",
                  hintText: "e.g. 33",
                  filled: true,
                  fillColor: AppTheme.innerBg(ctx),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: fullCtrl,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(color: AppTheme.textPrimary(ctx)),
                decoration: InputDecoration(
                  labelText: "Full Name (Official)",
                  hintText: "e.g. SHARMA ROHIT VIJAY",
                  filled: true,
                  fillColor: AppTheme.innerBg(ctx),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: shortCtrl,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(color: AppTheme.textPrimary(ctx)),
                decoration: InputDecoration(
                  labelText: "Short Name (Dashboard Display)",
                  hintText: "e.g. Rohit Sharma",
                  filled: true,
                  fillColor: AppTheme.innerBg(ctx),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: prnCtrl,
                keyboardType: TextInputType.number,
                maxLength: 10,
                style: TextStyle(color: AppTheme.textPrimary(ctx)),
                decoration: InputDecoration(
                  labelText: "10-Digit College PRN",
                  hintText: "e.g. 2026305033",
                  counterText: "",
                  filled: true,
                  fillColor: AppTheme.innerBg(ctx),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppTheme.textSecondary(ctx))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final roll = int.tryParse(rollCtrl.text.trim());
              final full = fullCtrl.text.trim();
              final short = shortCtrl.text.trim();
              final prn = prnCtrl.text.trim();

              if (roll == null || roll <= 0 || full.isEmpty || short.isEmpty || prn.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    backgroundColor: Color(0xFFEF4444),
                    content: Text("Please fill all student details correctly."),
                  ),
                );
                return;
              }

              try {
                await _authService.addStudent(
                  batchId: _activeBatchId,
                  rollNo: roll,
                  fullName: full,
                  shortName: short,
                  prn: prn,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: const Color(0xFF10B981),
                    content: Text("✅ Student Roll No $roll ($short) added!"),
                  ),
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: const Color(0xFFEF4444),
                    content: Text("Error: $e"),
                  ),
                );
              }
            },
            child: const Text("Add Student", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // 3. REMOVE STUDENT DIALOG (Requirement 3)
  Future<void> _confirmRemoveStudent(int rollNo, String fullName) async {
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
                "Remove Student?",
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
          "Are you sure you want to remove $fullName (Roll No $rollNo) from this batch?\n\nThis will delete their student record from Firestore and release their device lock.",
          style: TextStyle(color: AppTheme.textSecondary(ctx), fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text("Cancel", style: TextStyle(color: AppTheme.textSecondary(ctx))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text("Delete Record", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _authService.removeStudent(
          batchId: _activeBatchId,
          rollNo: rollNo,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text("✅ Student Roll No $rollNo deleted and device unbound."),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: const Color(0xFFEF4444), content: Text("Error: $e")),
        );
      }
    }
  }

  // 4. CREATE BATCH (Requirement 1)
  Future<void> _handleCreateBatch() async {
    final id = _newBatchIdCtrl.text.trim();
    final name = _newBatchNameCtrl.text.trim();
    if (id.isEmpty || name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFEF4444),
          content: Text("Please enter both Batch ID and Batch Name."),
        ),
      );
      return;
    }

    setState(() => _isCreatingBatch = true);
    try {
      await _authService.createBatch(batchId: id, batchName: name);
      _newBatchIdCtrl.clear();
      _newBatchNameCtrl.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text("✅ Batch '$name' created successfully!"),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: const Color(0xFFEF4444), content: Text("Error: $e")),
      );
    } finally {
      if (mounted) setState(() => _isCreatingBatch = false);
    }
  }

  // 5. BULK BACKFILL
  Future<void> _saveBulkBackfill(List<StudentModel> students) async {
    final int? totalHeld = int.tryParse(_totalHeldCtrl.text.trim());
    if (totalHeld == null || totalHeld < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFEF4444),
          content: Text("Please enter a valid Total Lectures count (>= 0)."),
        ),
      );
      return;
    }

    final int? theoryHeld = int.tryParse(_theoryHeldCtrl.text.trim());
    final int? practicalHeld = int.tryParse(_practicalHeldCtrl.text.trim());

    final Map<int, int> studentAttendedMap = {};
    for (final s in students) {
      final ctrl = _attendedControllers[s.rollNo];
      final int attended = int.tryParse(ctrl?.text.trim() ?? "0") ?? 0;
      studentAttendedMap[s.rollNo] = attended.clamp(0, totalHeld);
    }

    setState(() => _isSavingBackfill = true);
    try {
      await _attendanceService.bulkBackfillAttendance(
        totalLecturesHeld: totalHeld,
        studentAttendedMap: studentAttendedMap,
        theoryHeld: theoryHeld,
        practicalHeld: practicalHeld,
        batchId: _activeBatchId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text("✅ Backfill saved for ${students.length} students ($totalHeld Total Held)!"),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: const Color(0xFFEF4444), content: Text("Error: $e")),
      );
    } finally {
      if (mounted) setState(() => _isSavingBackfill = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: AppTheme.borderColor(context),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            "CR Admin & Roster Manager",
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w900,
              color: AppTheme.textPrimary(context),
            ),
          ),
          const SizedBox(height: 10),
          TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFF2563EB),
            indicatorWeight: 3,
            labelColor: const Color(0xFF2563EB),
            unselectedLabelColor: AppTheme.textSecondary(context),
            isScrollable: true,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
            tabs: const [
              Tab(icon: Icon(Icons.people_alt_rounded, size: 20), text: "Roster"),
              Tab(icon: Icon(Icons.admin_panel_settings_rounded, size: 20), text: "CR Access"),
              Tab(icon: Icon(Icons.phonelink_erase_rounded, size: 20), text: "Device Locks"),
              Tab(icon: Icon(Icons.class_rounded, size: 20), text: "Batches"),
              Tab(icon: Icon(Icons.history_toggle_off_rounded, size: 20), text: "Backfill"),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildRosterTab(),
                _buildCrAccessTab(),
                _buildDeviceLocksTab(),
                _buildBatchesTab(),
                _buildBackfillTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 1: ROSTER (ADD, VIEW, REMOVE STUDENTS - Requirement 3)
  // ===========================================================================
  Widget _buildRosterTab() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _authService.getStudentsStream(batchId: _activeBatchId),
      builder: (context, snapshot) {
        List<StudentModel> students = [];
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          students = snapshot.data!.docs
              .map((d) => StudentModel.fromMap(d.data(), d.id))
              .toList();
        } else if (_activeBatchId == AppConfig.defaultBatchId) {
          students = AppConfig.initialRoster
              .map((s) => StudentModel(
                    rollNo: s.rollNo,
                    prn: s.prn,
                    fullName: s.fullName,
                    shortName: s.shortName,
                    isCR: s.isCR,
                    isAssistCR: s.isAssistCR,
                  ))
              .toList();
        }

        return Column(
          children: [
            // Top Action Header with "+ Add Student"
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.innerBg(context),
                border: Border(bottom: BorderSide(color: AppTheme.borderColor(context))),
              ),
              child: Row(
                children: [
                  Text(
                    "Total Enrolled: ${students.length}",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    onPressed: _openAddStudentDialog,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.person_add_rounded, size: 17),
                    label: const Text(
                      "Add Student",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: students.isEmpty
                  ? Center(
                      child: Text(
                        "No students enrolled yet.\nTap 'Add Student' above to start.",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.textSecondary(context)),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: students.length,
                      separatorBuilder: (_, __) =>
                          Divider(color: AppTheme.borderColor(context), height: 1),
                      itemBuilder: (context, index) {
                        final student = students[index];
                        final bool isCr = student.isCR;
                        final bool isAssistCr = student.isAssistCR;

                        return ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: isCr
                                ? const Color(0xFF2563EB)
                                : isAssistCr
                                    ? const Color(0xFF8B5CF6)
                                    : AppTheme.innerBg(context),
                            child: Text(
                              student.rollNo.toString().padLeft(2, '0'),
                              style: TextStyle(
                                color: (isCr || isAssistCr)
                                    ? Colors.white
                                    : AppTheme.textPrimary(context),
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  student.fullName,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.textPrimary(context),
                                  ),
                                ),
                              ),
                              if (isCr)
                                Container(
                                  margin: const EdgeInsets.only(left: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2563EB),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    "CR",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                )
                              else if (isAssistCr)
                                Container(
                                  margin: const EdgeInsets.only(left: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF8B5CF6),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    "Dept. CR",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            "PRN: ${student.prn} • ${student.shortName}",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textSecondary(context),
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: "Remove Student",
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: Color(0xFFEF4444),
                            ),
                            onPressed: () => _confirmRemoveStudent(
                              student.rollNo,
                              student.fullName,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  // ===========================================================================
  // TAB 2: CR ACCESS & WHITELIST (ALL 6 LEADERSHIP FIELDS - Requirement 4)
  // ===========================================================================
  Widget _buildCrAccessTab() {
    if (!widget.isMainCR) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.innerBg(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_person_rounded,
                    color: Color(0xFFF59E0B),
                    size: 40,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "CR Role Management Locked",
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "Only Main CRs can modify CR & Dept. CR roles",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  "As a Dept. CR, you can manage attendance polls, view student rosters, manage device locks, and adjust lecture totals.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary(context),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _authService.getStudentsStream(batchId: _activeBatchId),
      builder: (context, snapshot) {
        List<StudentModel> students = [];
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          students = snapshot.data!.docs
              .map((d) => StudentModel.fromMap(d.data(), d.id))
              .toList();
        } else if (_activeBatchId == AppConfig.defaultBatchId) {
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

        // Ensure roll numbers exist in student list
        final studentRolls = students.map((s) => s.rollNo).toSet();
        if (students.isNotEmpty) {
          if (!studentRolls.contains(_cr1RollNo)) _cr1RollNo = students.first.rollNo;
          if (!studentRolls.contains(_cr2RollNo)) _cr2RollNo = students.last.rollNo;
          if (!studentRolls.contains(_assistCr1RollNo)) _assistCr1RollNo = students.first.rollNo;
          if (!studentRolls.contains(_assistCr2RollNo)) _assistCr2RollNo = students.last.rollNo;
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // SECTION A: CR 1
              const Text(
                "CR 1 Configuration (Primary CR)",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2563EB),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _cr1EmailCtrl,
                style: TextStyle(color: AppTheme.textPrimary(context)),
                decoration: InputDecoration(
                  labelText: "CR 1 Whitelisted Gmail",
                  labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                  prefixIcon: Icon(Icons.email_outlined, color: AppTheme.textSecondary(context)),
                  filled: true,
                  fillColor: AppTheme.innerBg(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                key: ValueKey('cr1_$_cr1RollNo'),
                initialValue: _cr1RollNo,
                dropdownColor: AppTheme.cardBg(context),
                style: TextStyle(color: AppTheme.textPrimary(context)),
                decoration: InputDecoration(
                  labelText: "CR 1 Roll Number",
                  labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                  filled: true,
                  fillColor: AppTheme.innerBg(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: students.map((s) {
                  return DropdownMenuItem<int>(
                    value: s.rollNo,
                    child: Text(
                      "${s.rollNo}. ${s.shortName}",
                      style: TextStyle(color: AppTheme.textPrimary(context)),
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _cr1RollNo = v);
                },
              ),
              const SizedBox(height: 22),

              // SECTION B: CR 2
              const Text(
                "CR 2 Configuration (Secondary CR)",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2563EB),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _cr2EmailCtrl,
                style: TextStyle(color: AppTheme.textPrimary(context)),
                decoration: InputDecoration(
                  labelText: "CR 2 Whitelisted Gmail",
                  labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                  prefixIcon: Icon(Icons.email_outlined, color: AppTheme.textSecondary(context)),
                  filled: true,
                  fillColor: AppTheme.innerBg(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                key: ValueKey('cr2_$_cr2RollNo'),
                initialValue: _cr2RollNo,
                dropdownColor: AppTheme.cardBg(context),
                style: TextStyle(color: AppTheme.textPrimary(context)),
                decoration: InputDecoration(
                  labelText: "CR 2 Roll Number",
                  labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                  filled: true,
                  fillColor: AppTheme.innerBg(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: students.map((s) {
                  return DropdownMenuItem<int>(
                    value: s.rollNo,
                    child: Text(
                      "${s.rollNo}. ${s.shortName}",
                      style: TextStyle(color: AppTheme.textPrimary(context)),
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _cr2RollNo = v);
                },
              ),
              const SizedBox(height: 22),

              // SECTION C: DEPT. CRs
              const Text(
                "Dept. CRs (Department Leadership Support)",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8B5CF6),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                key: ValueKey('assist1_$_assistCr1RollNo'),
                initialValue: _assistCr1RollNo,
                dropdownColor: AppTheme.cardBg(context),
                style: TextStyle(color: AppTheme.textPrimary(context)),
                decoration: InputDecoration(
                  labelText: "Dept. CR 1 Roll Number",
                  labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                  filled: true,
                  fillColor: AppTheme.innerBg(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: students.map((s) {
                  return DropdownMenuItem<int>(
                    value: s.rollNo,
                    child: Text(
                      "${s.rollNo}. ${s.shortName}",
                      style: TextStyle(color: AppTheme.textPrimary(context)),
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _assistCr1RollNo = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                key: ValueKey('assist2_$_assistCr2RollNo'),
                initialValue: _assistCr2RollNo,
                dropdownColor: AppTheme.cardBg(context),
                style: TextStyle(color: AppTheme.textPrimary(context)),
                decoration: InputDecoration(
                  labelText: "Dept. CR 2 Roll Number",
                  labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                  filled: true,
                  fillColor: AppTheme.innerBg(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: students.map((s) {
                  return DropdownMenuItem<int>(
                    value: s.rollNo,
                    child: Text(
                      "${s.rollNo}. ${s.shortName}",
                      style: TextStyle(color: AppTheme.textPrimary(context)),
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _assistCr2RollNo = v);
                },
              ),
              const SizedBox(height: 24),

              Container(
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ElevatedButton.icon(
                  onPressed: _isSavingCr ? null : _saveCrSettings,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.save_rounded),
                  label: Text(
                    _isSavingCr ? "UPDATING ROLES..." : "SAVE LEADERSHIP ROLES & WHITELIST",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===========================================================================
  // TAB 3: RESET STUDENT DEVICE LOCKS
  // ===========================================================================
  Widget _buildDeviceLocksTab() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _authService.getStudentsStream(batchId: _activeBatchId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return Center(
            child: Text(
              "No students enrolled in this batch.",
              style: TextStyle(color: AppTheme.textSecondary(context)),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, __) =>
              Divider(color: AppTheme.borderColor(context), height: 1),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final int rollNo = (data['rollNo'] ?? 0) as int;
            final String fullName = (data['fullName'] ?? '').toString();
            final String? boundDevice = data['boundDeviceId'] as String?;
            final bool isLocked = boundDevice != null && boundDevice.isNotEmpty;

            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              leading: CircleAvatar(
                backgroundColor: isLocked ? const Color(0xFF2563EB) : AppTheme.innerBg(context),
                child: Text(
                  rollNo.toString().padLeft(2, '0'),
                  style: TextStyle(
                    color: isLocked ? Colors.white : AppTheme.textSecondary(context),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              title: Text(
                fullName,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary(context),
                ),
              ),
              subtitle: Text(
                isLocked ? "🔒 Bound: $boundDevice" : "🔓 Unbound (Locks on login)",
                style: TextStyle(
                  fontSize: 11.5,
                  color: isLocked ? const Color(0xFF2563EB) : AppTheme.textSecondary(context),
                ),
              ),
              trailing: IconButton(
                tooltip: "Reset Device Lock",
                icon: Icon(
                  Icons.lock_reset_rounded,
                  color: isLocked
                      ? const Color(0xFFEF4444)
                      : AppTheme.textSecondary(context).withValues(alpha: 0.3),
                ),
                onPressed: !isLocked
                    ? null
                    : () async {
                        await _authService.resetStudentDeviceLock(
                          rollNo,
                          batchId: _activeBatchId,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text("Device lock cleared for Roll No $rollNo"),
                          ),
                        );
                      },
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // TAB 4: BATCHES (SWITCH & CREATE BATCHES - Requirement 1)
  // ===========================================================================
  Widget _buildBatchesTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Create New Batch Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.innerBg(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF2563EB)),
                    const SizedBox(width: 8),
                    Text(
                      "Create New Batch / Class",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newBatchIdCtrl,
                  style: TextStyle(color: AppTheme.textPrimary(context)),
                  decoration: InputDecoration(
                    labelText: "Batch ID (Namespace)",
                    hintText: "e.g. pharmd_sy_2026",
                    filled: true,
                    fillColor: AppTheme.cardBg(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _newBatchNameCtrl,
                  style: TextStyle(color: AppTheme.textPrimary(context)),
                  decoration: InputDecoration(
                    labelText: "Batch / Class Name",
                    hintText: "e.g. Second Year Pharm D",
                    filled: true,
                    fillColor: AppTheme.cardBg(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isCreatingBatch ? null : _handleCreateBatch,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      _isCreatingBatch ? "CREATING BATCH..." : "CREATE BATCH",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Text(
            "Registered Batches at GCOP",
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.textSecondary(context),
            ),
          ),
          const SizedBox(height: 8),

          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _authService.getBatchesStream(),
            builder: (context, snapshot) {
              List<BatchModel> batches = [
                BatchModel(
                  id: AppConfig.defaultBatchId,
                  name: AppConfig.defaultBatchName,
                  createdAt: DateTime.now(),
                ),
              ];

              if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                final loaded = snapshot.data!.docs
                    .map((d) => BatchModel.fromMap(d.data(), d.id))
                    .toList();
                if (!loaded.any((b) => b.id == AppConfig.defaultBatchId)) {
                  loaded.insert(0, batches.first);
                }
                batches = loaded;
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: batches.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final b = batches[index];
                  final bool isActive = (b.id == _activeBatchId);

                  return Container(
                    decoration: BoxDecoration(
                      color: isActive
                          ? const Color(0xFF2563EB).withValues(alpha: 0.1)
                          : AppTheme.innerBg(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isActive ? const Color(0xFF2563EB) : AppTheme.borderColor(context),
                        width: isActive ? 1.5 : 1.0,
                      ),
                    ),
                    child: ListTile(
                      leading: Icon(
                        isActive ? Icons.check_circle_rounded : Icons.school_rounded,
                        color: isActive ? const Color(0xFF2563EB) : AppTheme.textSecondary(context),
                      ),
                      title: Text(
                        b.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      subtitle: Text(
                        "ID: ${b.id}",
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                      trailing: isActive
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF2563EB),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                "ACTIVE",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            )
                          : TextButton(
                              onPressed: () {
                                setState(() => _activeBatchId = b.id);
                                _authService.setActiveBatchId(b.id);
                                _loadCurrentSettings();
                              },
                              child: const Text("Switch to this Batch"),
                            ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 5: BACKFILL PAST ATTENDANCE
  // ===========================================================================
  Widget _buildBackfillTab() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _authService.getStudentsStream(batchId: _activeBatchId),
      builder: (context, snapshot) {
        List<StudentModel> students = [];
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          students = snapshot.data!.docs
              .map((d) => StudentModel.fromMap(d.data(), d.id))
              .toList();
        } else if (_activeBatchId == AppConfig.defaultBatchId) {
          students = AppConfig.initialRoster
              .map((s) => StudentModel(
                    rollNo: s.rollNo,
                    prn: s.prn,
                    fullName: s.fullName,
                    shortName: s.shortName,
                  ))
              .toList();
        }

        for (final s in students) {
          _attendedControllers.putIfAbsent(
            s.rollNo,
            () => TextEditingController(text: s.lecturesAttended.toString()),
          );
        }

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.innerBg(context),
                border: Border(bottom: BorderSide(color: AppTheme.borderColor(context))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Lecture Totals & Backfill",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () {
                          final t = int.tryParse(_theoryHeldCtrl.text.trim()) ?? 0;
                          final p = int.tryParse(_practicalHeldCtrl.text.trim()) ?? 0;
                          setState(() {
                            _totalHeldCtrl.text = (t + p).toString();
                          });
                        },
                        icon: const Icon(Icons.calculate_rounded, size: 16, color: Color(0xFF2563EB)),
                        label: const Text(
                          "Auto-Sum",
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Customize total theory lectures and practical labs held. Values default to 0 and sync to config/cr_settings.",
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary(context)),
                  ),
                  const SizedBox(height: 12),

                  // 2 Inputs Row: Theory Held + Practical Held
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _theoryHeldCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(
                            color: AppTheme.textPrimary(context),
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            labelText: "Theory Held",
                            labelStyle: TextStyle(
                              color: AppTheme.textSecondary(context),
                              fontSize: 11.5,
                            ),
                            prefixIcon: const Icon(
                              Icons.menu_book_rounded,
                              size: 18,
                              color: Color(0xFF2563EB),
                            ),
                            filled: true,
                            fillColor: AppTheme.cardBg(context),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _practicalHeldCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(
                            color: AppTheme.textPrimary(context),
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            labelText: "Practical Held",
                            labelStyle: TextStyle(
                              color: AppTheme.textSecondary(context),
                              fontSize: 11.5,
                            ),
                            prefixIcon: const Icon(
                              Icons.science_rounded,
                              size: 18,
                              color: Color(0xFF8B5CF6),
                            ),
                            filled: true,
                            fillColor: AppTheme.cardBg(context),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Total Held + Set All Max row
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _totalHeldCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(
                            color: AppTheme.textPrimary(context),
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            labelText: "Total Past Lectures Held",
                            labelStyle: TextStyle(
                              color: AppTheme.textSecondary(context),
                              fontSize: 11.5,
                            ),
                            prefixIcon: Icon(
                              Icons.format_list_numbered_rounded,
                              color: AppTheme.textSecondary(context),
                              size: 18,
                            ),
                            filled: true,
                            fillColor: AppTheme.cardBg(context),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppTheme.borderColor(context)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () {
                            final totalText = _totalHeldCtrl.text.trim();
                            setState(() {
                              for (final s in students) {
                                _attendedControllers[s.rollNo]?.text = totalText;
                              }
                            });
                          },
                          child: const Text(
                            "Set All Max",
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Dedicated quick action: Update Held Totals Only
                  OutlinedButton.icon(
                    onPressed: _isUpdatingTotals ? null : _handleSaveLectureTotals,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF2563EB),
                      side: const BorderSide(color: Color(0xFF2563EB)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _isUpdatingTotals
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 16),
                    label: Text(
                      _isUpdatingTotals
                          ? "UPDATING LECTURE TOTALS..."
                          : "SAVE LECTURE TOTALS (CONFIG & BATCH)",
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: students.length,
                separatorBuilder: (_, __) =>
                    Divider(color: AppTheme.borderColor(context), height: 1),
                itemBuilder: (context, index) {
                  final student = students[index];
                  final ctrl = _attendedControllers[student.rollNo]!;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: AppTheme.innerBg(context),
                          child: Text(
                            student.rollNo.toString().padLeft(2, '0'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textPrimary(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                student.fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                              Text(
                                "PRN: ${student.prn}",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 85,
                          child: TextField(
                            controller: ctrl,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppTheme.textPrimary(context),
                            ),
                            decoration: InputDecoration(
                              labelText: "Attended",
                              labelStyle: TextStyle(
                                fontSize: 10,
                                color: AppTheme.textSecondary(context),
                              ),
                              filled: true,
                              fillColor: AppTheme.innerBg(context),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ElevatedButton.icon(
                  onPressed: _isSavingBackfill ? null : () => _saveBulkBackfill(students),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.check_circle_rounded),
                  label: Text(
                    _isSavingBackfill ? "SAVING BASELINE..." : "SAVE BACKFILL FOR BATCH",
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
