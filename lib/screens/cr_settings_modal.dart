import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/batch_model.dart';
import '../models/student_model.dart';
import '../services/attendance_service.dart';
import '../services/auth_device_service.dart';
import '../widgets/expressive_loader.dart';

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

  // Single shared live listener across all tabs (fixes Accounts tab buffering!)
  StreamSubscription<QuerySnapshot<FirestoreMap>>? _studentsSub;
  StreamSubscription<QuerySnapshot<FirestoreMap>>? _batchesSub;
  List<FirestoreMap> _rawStudents = [];
  List<StudentModel> _students = [];
  List<BatchModel> _batches = [];
  bool _studentsLoaded = false;

  // Tab: CR Access & Whitelist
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
  final TextEditingController _totalHeldCtrl = TextEditingController(text: "0");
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
    _subscribeToStudents();
    _subscribeToBatches();
    _loadCurrentSettings();
  }

  void _subscribeToStudents() {
    _studentsSub?.cancel();
    if (mounted) {
      setState(() => _studentsLoaded = false);
    }

    _studentsSub =
        _authService.getStudentsStream(batchId: _activeBatchId).listen(
      (snap) async {
        List<FirestoreMap> raw = [];
        List<StudentModel> models = [];

        if (snap.docs.isNotEmpty) {
          for (final d in snap.docs) {
            final data = FirestoreMap.from(d.data());
            data['rollNo'] =
                (data['rollNo'] as num?)?.toInt() ?? int.tryParse(d.id) ?? 0;
            raw.add(data);
            models.add(StudentModel.fromMap(data, d.id));
          }
        } else if (_activeBatchId == AppConfig.defaultBatchId) {
          // Fallback to root students if scoped collection isn't populated yet
          try {
            final rootSnap =
                await _db.collection('students').orderBy('rollNo').get();
            if (rootSnap.docs.isNotEmpty) {
              for (final d in rootSnap.docs) {
                final data = FirestoreMap.from(d.data());
                data['rollNo'] = (data['rollNo'] as num?)?.toInt() ??
                    int.tryParse(d.id) ??
                    0;
                raw.add(data);
                models.add(StudentModel.fromMap(data, d.id));
              }
            }
          } catch (_) {}

          if (models.isEmpty) {
            models = AppConfig.initialRoster
                .map((s) => StudentModel(
                      rollNo: s.rollNo,
                      prn: s.prn,
                      fullName: s.fullName,
                      shortName: s.shortName,
                      isCR: s.isCR,
                      isAssistCR: s.isAssistCR,
                    ))
                .toList();
            raw = models.map((s) => s.toMap()).toList();
          }
        }

        for (final s in models) {
          _attendedControllers.putIfAbsent(
            s.rollNo,
            () => TextEditingController(text: s.lecturesAttended.toString()),
          );
        }

        if (mounted) {
          setState(() {
            _rawStudents = raw;
            _students = models;
            _studentsLoaded = true;
          });
        }
      },
      onError: (_) {
        if (mounted) {
          setState(() => _studentsLoaded = true);
        }
      },
    );
  }

  void _subscribeToBatches() {
    _batchesSub?.cancel();
    _batchesSub = _authService.getBatchesStream().listen(
      (snap) {
        final List<BatchModel> loaded =
            snap.docs.map((d) => BatchModel.fromMap(d.data(), d.id)).toList();
        if (!loaded.any((b) => b.id == AppConfig.defaultBatchId)) {
          loaded.insert(
            0,
            BatchModel(
              id: AppConfig.defaultBatchId,
              name: AppConfig.defaultBatchName,
              createdAt: DateTime.now(),
            ),
          );
        }
        if (mounted) {
          setState(() => _batches = loaded);
        }
      },
      onError: (_) {},
    );
  }

  Future<void> _loadCurrentSettings() async {
    try {
      DocumentSnapshot snap =
          await _authService.configRef(_activeBatchId).get();
      if (!snap.exists) {
        snap = await _db.collection('config').doc('cr_settings').get();
      }

      final data = (snap.data() as FirestoreMap?) ?? {};
      if (mounted) {
        setState(() {
          _cr1EmailCtrl.text =
              (data['cr1Email'] ?? AppConfig.defaultCr1Email).toString();
          _cr1RollNo =
              ((data['cr1RollNo'] ?? AppConfig.defaultCr1RollNo) as num)
                  .toInt();
          _cr2EmailCtrl.text =
              (data['cr2Email'] ?? AppConfig.defaultCr2Email).toString();
          _cr2RollNo =
              ((data['cr2RollNo'] ?? AppConfig.defaultCr2RollNo) as num)
                  .toInt();
          _assistCr1RollNo = ((data['assistCr1RollNo'] ??
                  AppConfig.defaultAssistCr1RollNo) as num)
              .toInt();
          _assistCr2RollNo = ((data['assistCr2RollNo'] ??
                  AppConfig.defaultAssistCr2RollNo) as num)
              .toInt();
        });
      }

      final studentsSnap = await _authService.studentsRef(_activeBatchId).get();
      int highestHeld = (data['totalLecturesHeld'] as num?)?.toInt() ?? 0;
      int highestTheory = (data['theoryHeld'] as num?)?.toInt() ?? 0;
      int highestPractical = (data['practicalHeld'] as num?)?.toInt() ?? 0;

      for (final doc in studentsSnap.docs) {
        final sData = doc.data();
        final int rNo =
            (sData['rollNo'] as num?)?.toInt() ?? int.tryParse(doc.id) ?? 0;
        if (rNo <= 0) continue;
        final int attended = (sData['lecturesAttended'] as num?)?.toInt() ?? 0;
        final int held = (sData['totalLecturesHeld'] as num?)?.toInt() ?? 0;
        final int tHeld = (sData['theoryHeld'] as num?)?.toInt() ?? 0;
        final int pHeld = (sData['practicalHeld'] as num?)?.toInt() ?? 0;
        if (held > highestHeld) highestHeld = held;
        if (tHeld > highestTheory) highestTheory = tHeld;
        if (pHeld > highestPractical) highestPractical = pHeld;
        if (_attendedControllers.containsKey(rNo)) {
          _attendedControllers[rNo]!.text = attended.toString();
        } else {
          _attendedControllers[rNo] =
              TextEditingController(text: attended.toString());
        }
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
    _studentsSub?.cancel();
    _batchesSub?.cancel();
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

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor:
            isError ? AppTheme.red(context) : AppTheme.green(context),
        content: Text(
          msg,
          style:
              const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
        ),
      ),
    );
  }

  Future<void> _saveCrSettings() async {
    if (!widget.isMainCR) {
      _snack("Only Main CRs can modify CR & Dept. CR roles.", isError: true);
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
      _snack("CR & Dept. CR roles updated live.");
    } catch (e) {
      _snack("Error: $e", isError: true);
    } finally {
      if (mounted) setState(() => _isSavingCr = false);
    }
  }

  Future<void> _handleSaveLectureTotals() async {
    final int? theoryHeld = int.tryParse(_theoryHeldCtrl.text.trim());
    final int? practicalHeld = int.tryParse(_practicalHeldCtrl.text.trim());
    final int? totalHeld = int.tryParse(_totalHeldCtrl.text.trim());

    if (theoryHeld == null ||
        theoryHeld < 0 ||
        practicalHeld == null ||
        practicalHeld < 0 ||
        totalHeld == null ||
        totalHeld < 0) {
      _snack("Enter valid non-negative numbers for Theory, Practical & Total.",
          isError: true);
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
      _snack(
          "Totals synced (Theory: $theoryHeld, Practical: $practicalHeld, Total: $totalHeld).");
    } catch (e) {
      _snack("Error: $e", isError: true);
    } finally {
      if (mounted) setState(() => _isUpdatingTotals = false);
    }
  }

  void _openAddStudentDialog() {
    final rollCtrl = TextEditingController();
    final fullCtrl = TextEditingController();
    final shortCtrl = TextEditingController();
    final prnCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          "Add Student",
          style: TextStyle(
            color: AppTheme.textPrimary(ctx),
            fontWeight: FontWeight.w800,
            fontSize: 19,
            letterSpacing: -0.3,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: rollCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "Roll Number",
                  hintText: "e.g. 33",
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: fullCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: "Full Name (Official)",
                  hintText: "e.g. SHARMA ROHIT VIJAY",
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: shortCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: "Short Name",
                  hintText: "e.g. Rohit Sharma",
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: prnCtrl,
                keyboardType: TextInputType.text,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: "College PRN",
                  hintText: "e.g. 2026305033",
                  counterText: "",
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Cancel",
              style: TextStyle(color: AppTheme.textSecondary(ctx)),
            ),
          ),
          FilledButton(
            onPressed: () async {
              final roll = int.tryParse(rollCtrl.text.trim());
              final full = fullCtrl.text.trim();
              final short = shortCtrl.text.trim();
              final prn = prnCtrl.text.trim();

              if (roll == null ||
                  roll <= 0 ||
                  full.isEmpty ||
                  short.isEmpty ||
                  prn.isEmpty) {
                _snack("Please fill all student details.", isError: true);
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
                _snack("Added Roll $roll ($short).");
              } catch (e) {
                _snack("Error: $e", isError: true);
              }
            },
            child: const Text("Add"),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRemoveStudent(int rollNo, String fullName) async {
    final Color red = AppTheme.red(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          "Remove Student?",
          style: TextStyle(
            color: AppTheme.textPrimary(ctx),
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          "Remove $fullName (Roll $rollNo) from this batch? Their record and linked account will be removed.",
          style: TextStyle(
            color: AppTheme.textSecondary(ctx),
            fontSize: 13.5,
            height: 1.45,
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
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: red,
              foregroundColor: Colors.white,
            ),
            child: const Text("Remove"),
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
        _snack("Removed Roll $rollNo.");
      } catch (e) {
        _snack("Error: $e", isError: true);
      }
    }
  }

  Future<void> _handleCreateBatch() async {
    final id = _newBatchIdCtrl.text.trim();
    final name = _newBatchNameCtrl.text.trim();
    if (id.isEmpty || name.isEmpty) {
      _snack("Enter both Batch ID and Batch Name.", isError: true);
      return;
    }

    setState(() => _isCreatingBatch = true);
    try {
      await _authService.createBatch(batchId: id, batchName: name);
      _newBatchIdCtrl.clear();
      _newBatchNameCtrl.clear();
      _snack("Created batch \"$name\".");
    } catch (e) {
      _snack("Error: $e", isError: true);
    } finally {
      if (mounted) setState(() => _isCreatingBatch = false);
    }
  }

  Future<void> _saveBulkBackfill() async {
    final int? totalHeld = int.tryParse(_totalHeldCtrl.text.trim());
    if (totalHeld == null || totalHeld < 0) {
      _snack("Enter a valid Total Lectures count.", isError: true);
      return;
    }

    final int? theoryHeld = int.tryParse(_theoryHeldCtrl.text.trim());
    final int? practicalHeld = int.tryParse(_practicalHeldCtrl.text.trim());

    final Map<int, int> studentAttendedMap = {};
    for (final s in _students) {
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
      _snack("Backfill saved for ${_students.length} students.");
    } catch (e) {
      _snack("Error: $e", isError: true);
    } finally {
      if (mounted) setState(() => _isSavingBackfill = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color bg = AppTheme.scaffoldBg(context);
    final Color surface = AppTheme.cardBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: muted.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text(
                  "CR Settings",
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: fg,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 44,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: AppTheme.hairline(context)),
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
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
                ),
                tabs: const [
                  Tab(text: "Roster"),
                  Tab(text: "CR Access"),
                  Tab(text: "Accounts"),
                  Tab(text: "Batches"),
                  Tab(text: "Backfill"),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildRosterTab(),
                _buildCrAccessTab(),
                _buildAccountLocksTab(),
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
  // TAB 1: ROSTER
  // ===========================================================================
  Widget _buildRosterTab() {
    final Color surface = AppTheme.cardBg(context);
    final Color inner = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);
    final Color red = AppTheme.red(context);

    if (!_studentsLoaded) {
      return const Center(child: ExpressiveLoader(size: 52));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
          child: Row(
            children: [
              Text(
                "${_students.length} ENROLLED",
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  letterSpacing: 1.1,
                  color: muted,
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _openAddStudentDialog,
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                icon: const Icon(Icons.person_add_rounded, size: 17),
                label: const Text("Add Student"),
              ),
            ],
          ),
        ),
        Expanded(
          child: _students.isEmpty
              ? Center(
                  child: Text(
                    "No students enrolled yet.",
                    style: TextStyle(color: muted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                  itemCount: _students.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final student = _students[index];
                    final bool isCr = student.isCR;
                    final bool isAssistCr = student.isAssistCR;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.hairline(context)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isCr ? fg : inner,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              student.rollNo.toString().padLeft(2, '0'),
                              style: TextStyle(
                                color: isCr ? surface : fg,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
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
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        student.fullName,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: fg,
                                        ),
                                      ),
                                    ),
                                    if (isCr || isAssistCr) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: isCr ? fg : inner,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          isCr ? "CR" : "DEPT CR",
                                          style: TextStyle(
                                            color: isCr ? surface : fg,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  "PRN ${student.prn} · ${student.shortName}",
                                  style:
                                      TextStyle(fontSize: 11.5, color: muted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: "Remove Student",
                            icon: Icon(Icons.delete_outline_rounded,
                                color: red, size: 20),
                            onPressed: () => _confirmRemoveStudent(
                              student.rollNo,
                              student.fullName,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 2: CR ACCESS & LEADERSHIP
  // ===========================================================================
  Widget _buildCrAccessTab() {
    final Color surface = AppTheme.cardBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);
    final Color amber = AppTheme.amber(context);

    if (!widget.isMainCR) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppTheme.hairline(context)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: amber.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child:
                      Icon(Icons.lock_person_rounded, color: amber, size: 34),
                ),
                const SizedBox(height: 16),
                Text(
                  "Main CR Only",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Only Main CRs can reassign CR & Dept. CR roles. As a Dept. CR, you can still run polls, manage the roster, unlink accounts, and backfill totals.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: muted, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_studentsLoaded) {
      return const Center(child: ExpressiveLoader(size: 52));
    }

    final studentRolls = _students.map((s) => s.rollNo).toSet();
    if (_students.isNotEmpty) {
      if (!studentRolls.contains(_cr1RollNo)) {
        _cr1RollNo = _students.first.rollNo;
      }
      if (!studentRolls.contains(_cr2RollNo)) {
        _cr2RollNo = _students.last.rollNo;
      }
      if (!studentRolls.contains(_assistCr1RollNo)) {
        _assistCr1RollNo = _students.first.rollNo;
      }
      if (!studentRolls.contains(_assistCr2RollNo)) {
        _assistCr2RollNo = _students.last.rollNo;
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
      children: [
        _sectionCard(
          title: "PRIMARY CR (CR 1)",
          child: Column(
            children: [
              TextField(
                controller: _cr1EmailCtrl,
                decoration: const InputDecoration(
                  labelText: "CR 1 Gmail",
                  prefixIcon: Icon(Icons.email_outlined, size: 19),
                ),
              ),
              const SizedBox(height: 10),
              _rollDropdown(
                keyId: 'cr1_$_cr1RollNo',
                label: "CR 1 Roll Number",
                value: _cr1RollNo,
                students: _students,
                onChanged: (v) => setState(() => _cr1RollNo = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _sectionCard(
          title: "SECONDARY CR (CR 2)",
          child: Column(
            children: [
              TextField(
                controller: _cr2EmailCtrl,
                decoration: const InputDecoration(
                  labelText: "CR 2 Gmail",
                  prefixIcon: Icon(Icons.email_outlined, size: 19),
                ),
              ),
              const SizedBox(height: 10),
              _rollDropdown(
                keyId: 'cr2_$_cr2RollNo',
                label: "CR 2 Roll Number",
                value: _cr2RollNo,
                students: _students,
                onChanged: (v) => setState(() => _cr2RollNo = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _sectionCard(
          title: "DEPT. CRs",
          child: Column(
            children: [
              _rollDropdown(
                keyId: 'assist1_$_assistCr1RollNo',
                label: "Dept. CR 1 Roll Number",
                value: _assistCr1RollNo,
                students: _students,
                onChanged: (v) => setState(() => _assistCr1RollNo = v),
              ),
              const SizedBox(height: 10),
              _rollDropdown(
                keyId: 'assist2_$_assistCr2RollNo',
                label: "Dept. CR 2 Roll Number",
                value: _assistCr2RollNo,
                students: _students,
                onChanged: (v) => setState(() => _assistCr2RollNo = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: _isSavingCr ? null : _saveCrSettings,
            icon: _isSavingCr
                ? ExpressiveLoader(
                    size: 20,
                    contained: false,
                    color: surface,
                  )
                : const Icon(Icons.save_rounded, size: 20),
            label:
                Text(_isSavingCr ? "Saving Roles..." : "Save Leadership Roles"),
          ),
        ),
      ],
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppTheme.hairline(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: AppTheme.textSecondary(context),
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _rollDropdown({
    required String keyId,
    required String label,
    required int value,
    required List<StudentModel> students,
    required ValueChanged<int> onChanged,
  }) {
    return DropdownButtonFormField<int>(
      key: ValueKey(keyId),
      initialValue: students.isEmpty ? null : value,
      dropdownColor: AppTheme.cardBg(context),
      style: TextStyle(
        color: AppTheme.textPrimary(context),
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      decoration: InputDecoration(labelText: label),
      items: students.map((s) {
        return DropdownMenuItem<int>(
          value: s.rollNo,
          child: Text(
            "${s.rollNo.toString().padLeft(2, '0')} · ${s.shortName}",
            style: TextStyle(color: AppTheme.textPrimary(context)),
          ),
        );
      }).toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }

  // ===========================================================================
  // TAB 3: LINKED GOOGLE ACCOUNTS (Instant — zero buffering!)
  // ===========================================================================
  Widget _buildAccountLocksTab() {
    final Color surface = AppTheme.cardBg(context);
    final Color inner = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);
    final Color green = AppTheme.green(context);
    final Color red = AppTheme.red(context);

    if (!_studentsLoaded) {
      return const Center(child: ExpressiveLoader(size: 52));
    }

    if (_rawStudents.isEmpty) {
      return Center(
        child: Text(
          "No students in this batch.",
          style: TextStyle(color: muted),
        ),
      );
    }

    final int linkedCount = _rawStudents.where((d) {
      final uid = d['googleUid']?.toString() ?? '';
      final dev = d['boundDeviceId']?.toString() ?? '';
      return uid.isNotEmpty || dev.isNotEmpty;
    }).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
          child: Row(
            children: [
              Text(
                "$linkedCount OF ${_rawStudents.length} ACCOUNTS LINKED",
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  letterSpacing: 1.1,
                  color: muted,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: green.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  "Tap unlink to reset",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: green,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            itemCount: _rawStudents.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final data = _rawStudents[index];
              final int rollNo = (data['rollNo'] as num?)?.toInt() ?? 0;
              final String fullName = (data['fullName'] ?? '').toString();
              final String? googleEmail = data['googleEmail'] as String?;
              final String? googleUid = data['googleUid'] as String?;
              final String? boundDevice = data['boundDeviceId'] as String?;

              final bool isLinked =
                  (googleUid != null && googleUid.isNotEmpty) ||
                      (boundDevice != null && boundDevice.isNotEmpty);

              final String statusSub =
                  (googleEmail != null && googleEmail.isNotEmpty)
                      ? googleEmail
                      : (boundDevice != null && boundDevice.isNotEmpty
                          ? "Legacy device: $boundDevice"
                          : "Not linked yet");

              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.hairline(context)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: isLinked ? green.withValues(alpha: 0.14) : inner,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        rollNo.toString().padLeft(2, '0'),
                        style: TextStyle(
                          color: isLinked ? green : muted,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: fg,
                            ),
                          ),
                          Text(
                            statusSub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isLinked ? green : muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: "Unlink Google Account",
                      icon: Icon(
                        Icons.link_off_rounded,
                        color: isLinked ? red : muted.withValues(alpha: 0.25),
                        size: 20,
                      ),
                      onPressed: !isLinked
                          ? null
                          : () async {
                              await _authService.resetStudentDeviceLock(
                                rollNo,
                                batchId: _activeBatchId,
                              );
                              _snack("Account unlinked for Roll $rollNo.");
                            },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 4: BATCHES
  // ===========================================================================
  Widget _buildBatchesTab() {
    final Color surface = AppTheme.cardBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);

    final List<BatchModel> displayBatches = _batches.isNotEmpty
        ? _batches
        : [
            BatchModel(
              id: AppConfig.defaultBatchId,
              name: AppConfig.defaultBatchName,
              createdAt: DateTime.now(),
            ),
          ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
      children: [
        _sectionCard(
          title: "CREATE NEW BATCH",
          child: Column(
            children: [
              TextField(
                controller: _newBatchIdCtrl,
                decoration: const InputDecoration(
                  labelText: "Batch ID",
                  hintText: "e.g. pharmd_sy_2026",
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _newBatchNameCtrl,
                decoration: const InputDecoration(
                  labelText: "Batch Name",
                  hintText: "e.g. Second Year Pharm D",
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _isCreatingBatch ? null : _handleCreateBatch,
                  icon: _isCreatingBatch
                      ? ExpressiveLoader(
                          size: 18,
                          contained: false,
                          color: surface,
                        )
                      : const Icon(Icons.add_rounded, size: 19),
                  label:
                      Text(_isCreatingBatch ? "Creating..." : "Create Batch"),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          "REGISTERED BATCHES",
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: muted,
          ),
        ),
        const SizedBox(height: 10),
        ...displayBatches.map((b) {
          final bool isActive = (b.id == _activeBatchId);
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isActive ? fg : AppTheme.hairline(context),
                width: isActive ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isActive ? Icons.check_circle_rounded : Icons.school_outlined,
                  color: isActive ? fg : muted,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      Text(
                        b.id,
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ],
                  ),
                ),
                if (isActive)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: fg,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      "ACTIVE",
                      style: TextStyle(
                        color: surface,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                      ),
                    ),
                  )
                else
                  TextButton(
                    onPressed: () {
                      setState(() => _activeBatchId = b.id);
                      _authService.setActiveBatchId(b.id);
                      _subscribeToStudents();
                      _loadCurrentSettings();
                    },
                    child: Text(
                      "Switch",
                      style: TextStyle(color: fg, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ===========================================================================
  // TAB 5: BACKFILL PAST ATTENDANCE
  // ===========================================================================
  Widget _buildBackfillTab() {
    final Color surface = AppTheme.cardBg(context);
    final Color inner = AppTheme.innerBg(context);
    final Color fg = AppTheme.textPrimary(context);
    final Color muted = AppTheme.textSecondary(context);

    if (!_studentsLoaded) {
      return const Center(child: ExpressiveLoader(size: 52));
    }

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(18, 4, 18, 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppTheme.hairline(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    "PAST LECTURE TOTALS",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: muted,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      final t = int.tryParse(_theoryHeldCtrl.text.trim()) ?? 0;
                      final p =
                          int.tryParse(_practicalHeldCtrl.text.trim()) ?? 0;
                      setState(() {
                        _totalHeldCtrl.text = (t + p).toString();
                      });
                    },
                    child: Text(
                      "Auto-Sum",
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _theoryHeldCtrl,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w800),
                      decoration:
                          const InputDecoration(labelText: "Theory Held"),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _practicalHeldCtrl,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w800),
                      decoration:
                          const InputDecoration(labelText: "Practical Held"),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _totalHeldCtrl,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w800),
                      decoration:
                          const InputDecoration(labelText: "Total Past Held"),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: () {
                        final totalText = _totalHeldCtrl.text.trim();
                        setState(() {
                          for (final s in _students) {
                            _attendedControllers[s.rollNo]?.text = totalText;
                          }
                        });
                      },
                      child: const Text("All Max"),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _isUpdatingTotals ? null : _handleSaveLectureTotals,
                icon: _isUpdatingTotals
                    ? ExpressiveLoader(size: 16, contained: false, color: fg)
                    : const Icon(Icons.sync_rounded, size: 16),
                label: Text(
                  _isUpdatingTotals
                      ? "Updating Totals..."
                      : "Sync Held Totals Only",
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
            itemCount: _students.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final student = _students[index];
              final ctrl = _attendedControllers.putIfAbsent(
                student.rollNo,
                () => TextEditingController(
                  text: student.lecturesAttended.toString(),
                ),
              );

              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.hairline(context)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: inner,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        student.rollNo.toString().padLeft(2, '0'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: fg,
                          fontFeatures: const [FontFeature.tabularFigures()],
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
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: fg,
                            ),
                          ),
                          Text(
                            "PRN ${student.prn}",
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 84,
                      child: TextField(
                        controller: ctrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: fg,
                        ),
                        decoration: const InputDecoration(
                          hintText: "0",
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 8, vertical: 10),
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
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed: _isSavingBackfill ? null : _saveBulkBackfill,
              icon: _isSavingBackfill
                  ? ExpressiveLoader(
                      size: 20,
                      contained: false,
                      color: surface,
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
              label: Text(
                _isSavingBackfill ? "Saving Baseline..." : "Save Past Records",
              ),
            ),
          ),
        ),
      ],
    );
  }
}
