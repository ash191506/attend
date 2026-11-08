import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../services/auth_device_service.dart';
import '../services/geofence_service.dart';

class CrSettingsModal extends StatefulWidget {
  const CrSettingsModal({super.key});

  @override
  State<CrSettingsModal> createState() => _CrSettingsModalState();
}

class _CrSettingsModalState extends State<CrSettingsModal>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AuthDeviceService _authService = AuthDeviceService();
  final GeofenceService _geofenceService = GeofenceService();

  final TextEditingController _cr1EmailCtrl = TextEditingController();
  final TextEditingController _cr2EmailCtrl = TextEditingController();
  int _cr1RollNo = AppConfig.defaultCr1RollNo;
  int _cr2RollNo = AppConfig.defaultCr2RollNo;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadCurrentSettings();
  }

  Future<void> _loadCurrentSettings() async {
    final snap = await _db.collection('config').doc('cr_settings').get();
    final data = snap.data() ?? {};
    if (!mounted) return;
    setState(() {
      _cr1EmailCtrl.text =
          (data['cr1Email'] ?? AppConfig.defaultCr1Email).toString();
      _cr1RollNo = (data['cr1RollNo'] ?? AppConfig.defaultCr1RollNo) as int;
      _cr2EmailCtrl.text =
          (data['cr2Email'] ?? AppConfig.defaultCr2Email).toString();
      _cr2RollNo = (data['cr2RollNo'] ?? AppConfig.defaultCr2RollNo) as int;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _cr1EmailCtrl.dispose();
    _cr2EmailCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveCrSettings() async {
    setState(() => _isSaving = true);
    try {
      await _authService.updateCrSettings(
        newCr1Email: _cr1EmailCtrl.text,
        newCr1RollNo: _cr1RollNo,
        newCr2Email: _cr2EmailCtrl.text,
        newCr2RollNo: _cr2RollNo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF10B981),
          content: Text("✅ CR Whitelist Emails & Roles Updated!"),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.redAccent, content: Text("Error: $e")),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _recalibrateGps() async {
    setState(() => _isSaving = true);
    try {
      final pos = await _geofenceService.recalibrateCollegeGpsPoint();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text(
            "📍 Geofence Center Recalibrated to (${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)})",
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.redAccent, content: Text("$e")),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            "CR Admin & Anti-Cheat Controls",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          TabBar(
            controller: _tabController,
            indicatorColor: Colors.amberAccent,
            labelColor: Colors.amberAccent,
            unselectedLabelColor: Colors.white60,
            tabs: const [
              Tab(
                icon: Icon(Icons.phonelink_erase_rounded),
                text: "Reset Device Locks",
              ),
              Tab(
                icon: Icon(Icons.admin_panel_settings_rounded),
                text: "CR Access & GPS",
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // TAB 1: RESET STUDENT DEVICE LOCKS
                StreamBuilder<QuerySnapshot>(
                  stream:
                      _db.collection('students').orderBy('rollNo').snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final docs = snapshot.data!.docs;
                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: docs.length,
                      separatorBuilder: (_, __) =>
                          const Divider(color: Colors.white12, height: 1),
                      itemBuilder: (context, index) {
                        final data = docs[index].data() as Map<String, dynamic>;
                        final int rollNo = data['rollNo'] as int;
                        final String fullName =
                            (data['fullName'] ?? '').toString();
                        final String? boundDevice =
                            data['boundDeviceId'] as String?;
                        final bool isLocked =
                            boundDevice != null && boundDevice.isNotEmpty;

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: isLocked
                                ? const Color(0xFF6366F1)
                                : Colors.white10,
                            child: Text(
                              rollNo.toString().padLeft(2, '0'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          title: Text(
                            fullName,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          subtitle: Text(
                            isLocked
                                ? "🔒 Bound to Device: $boundDevice"
                                : "🔓 Unbound (Will lock on next login)",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isLocked
                                  ? Colors.amberAccent
                                  : Colors.white54,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: "Reset Device Lock",
                            icon: Icon(
                              Icons.lock_reset_rounded,
                              color:
                                  isLocked ? Colors.redAccent : Colors.white24,
                            ),
                            onPressed: !isLocked
                                ? null
                                : () async {
                                    await _authService
                                        .resetStudentDeviceLock(rollNo);
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          "Device lock cleared for Roll No $rollNo",
                                        ),
                                      ),
                                    );
                                  },
                          ),
                        );
                      },
                    );
                  },
                ),

                // TAB 2: MANAGE CR EMAIL WHITELIST & COLLEGE GPS POINT
                SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        "CR 1 Configuration (Default: Yash Pawar)",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.amberAccent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _cr1EmailCtrl,
                        decoration: const InputDecoration(
                          labelText: "CR 1 Whitelisted Gmail",
                          prefixIcon: Icon(Icons.email_outlined),
                          filled: true,
                          fillColor: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        initialValue: _cr1RollNo,
                        dropdownColor: const Color(0xFF0F172A),
                        decoration: const InputDecoration(
                          labelText: "CR 1 Roll Number",
                          filled: true,
                          fillColor: Color(0xFF0F172A),
                        ),
                        items: AppConfig.initialRoster.map((s) {
                          return DropdownMenuItem<int>(
                            value: s.rollNo,
                            child: Text("${s.rollNo}. ${s.shortName}"),
                          );
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _cr1RollNo = v);
                        },
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        "CR 2 Configuration (Default: Samiksha Zunjare)",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.amberAccent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _cr2EmailCtrl,
                        decoration: const InputDecoration(
                          labelText: "CR 2 Whitelisted Gmail",
                          prefixIcon: Icon(Icons.email_outlined),
                          filled: true,
                          fillColor: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        initialValue: _cr2RollNo,
                        dropdownColor: const Color(0xFF0F172A),
                        decoration: const InputDecoration(
                          labelText: "CR 2 Roll Number",
                          filled: true,
                          fillColor: Color(0xFF0F172A),
                        ),
                        items: AppConfig.initialRoster.map((s) {
                          return DropdownMenuItem<int>(
                            value: s.rollNo,
                            child: Text("${s.rollNo}. ${s.shortName}"),
                          );
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _cr2RollNo = v);
                        },
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _isSaving ? null : _saveCrSettings,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.save_rounded),
                        label: const Text(
                          "SAVE CR WHITELIST & ROLES",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const Divider(color: Colors.white24, height: 36),
                      const Text(
                        "Campus 100m Geofence Calibration",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.cyanAccent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        "Default: Govt College of Pharmacy, Chh. Sambhajinagar (19.862188, 75.321063). Tap below if your classroom wing needs a fresh GPS center point.",
                        style: TextStyle(fontSize: 12, color: Colors.white60),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isSaving ? null : _recalibrateGps,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.cyanAccent,
                          side: const BorderSide(color: Colors.cyanAccent),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.my_location_rounded),
                        label: const Text(
                          "RECALIBRATE COLLEGE GPS POINT HERE",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
