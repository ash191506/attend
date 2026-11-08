import 'package:cloud_firestore/cloud_firestore.dart';
import 'auth_device_service.dart';
import 'geofence_service.dart';

class AttendanceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AuthDeviceService _authDeviceService = AuthDeviceService();
  final GeofenceService _geofenceService = GeofenceService();

  /// 1. Start an Automatic Live Attendance Poll (Host CR is auto-marked Present)
  Future<String> startLivePoll({
    required String lectureName,
    required int durationSeconds,
    required bool geofenceEnabled,
    required int hostCrRollNo,
    required String hostCrName,
  }) async {
    // Ensure no other active poll is running before starting a new one
    final activePolls =
        await _db.collection('polls').where('isActive', isEqualTo: true).get();

    for (final doc in activePolls.docs) {
      await finalizeLivePoll(doc.id);
    }

    final String hostDeviceId = await _authDeviceService.getHardwareDeviceId();
    final DateTime now = DateTime.now();
    final DateTime expiresAt = now.add(Duration(seconds: durationSeconds));

    // Build initial status map for all 32 students (Host CR = true, others = false)
    final Map<String, bool> attendanceMap = {};
    for (int i = 1; i <= 32; i++) {
      attendanceMap[i.toString()] = (i == hostCrRollNo);
    }

    final DocumentReference pollRef = _db.collection('polls').doc();
    await pollRef.set({
      'pollId': pollRef.id,
      'lectureName': lectureName.trim(),
      'mode': 'auto_poll',
      'isActive': true,
      'isFinalized': false,
      'geofenceEnabled': geofenceEnabled,
      'hostCrRollNo': hostCrRollNo,
      'hostCrName': hostCrName,
      'createdAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'durationSeconds': durationSeconds,
      'attendanceMap': attendanceMap, // RollNo (String) -> bool (true=Present)
      'usedDeviceIds': [hostDeviceId], // Anti-proxy device list for this poll
    });

    return pollRef.id;
  }

  /// 2. Student / Co-CR Taps "MARK PRESENT" on Live Poll
  Future<void> markPresentInLivePoll({
    required String pollId,
    required int studentRollNo,
  }) async {
    final pollRef = _db.collection('polls').doc(pollId);
    final pollSnap = await pollRef.get();

    if (!pollSnap.exists) {
      throw Exception("Poll no longer exists.");
    }

    final pollData = pollSnap.data()!;
    final bool isActive = pollData['isActive'] ?? false;
    final Timestamp expiresAtTs = pollData['expiresAt'] as Timestamp;

    if (!isActive || DateTime.now().isAfter(expiresAtTs.toDate())) {
      throw Exception("Time expired! This attendance poll has already closed.");
    }

    final Map<String, dynamic> attendanceMap =
        Map<String, dynamic>.from(pollData['attendanceMap'] ?? {});
    if (attendanceMap[studentRollNo.toString()] == true) {
      return; // Already marked present
    }

    // Step A: Verify 100m Geofence + Fake GPS check if enabled for this poll
    final bool geofenceEnabled = pollData['geofenceEnabled'] ?? true;
    if (geofenceEnabled) {
      await _geofenceService.verifyCampusGeofence();
    }

    // Step B: Get Hardware Device ID and run Atomic Transaction
    final String deviceId = await _authDeviceService.getHardwareDeviceId();

    await _db.runTransaction((transaction) async {
      final freshSnap = await transaction.get(pollRef);
      final freshData = freshSnap.data()!;

      if (!(freshData['isActive'] ?? false)) {
        throw Exception("Poll was just closed by the CR.");
      }

      final List<dynamic> usedDevices =
          List<dynamic>.from(freshData['usedDeviceIds'] ?? []);
      if (usedDevices.contains(deviceId)) {
        throw Exception(
          "Attendance was already marked from this phone in this lecture! Proxy blocked.",
        );
      }

      usedDevices.add(deviceId);
      transaction.update(pollRef, {
        'attendanceMap.${studentRollNo.toString()}': true,
        'usedDeviceIds': usedDevices,
      });
    });
  }

  /// 3. Finalize Live Poll (Closes Poll & Updates Cumulative Student Stats)
  Future<void> finalizeLivePoll(String pollId) async {
    final pollRef = _db.collection('polls').doc(pollId);

    await _db.runTransaction((transaction) async {
      final pollSnap = await transaction.get(pollRef);
      if (!pollSnap.exists) return;

      final pollData = pollSnap.data()!;
      final bool alreadyFinalized = pollData['isFinalized'] ?? false;

      if (alreadyFinalized) {
        // Just ensure isActive is false
        transaction.update(pollRef, {'isActive': false});
        return;
      }

      final Map<String, dynamic> attendanceMap =
          Map<String, dynamic>.from(pollData['attendanceMap'] ?? {});

      // Fetch all 32 student docs first (Firestore transactions require reads before writes)
      final List<DocumentSnapshot> studentSnaps = [];
      for (int i = 1; i <= 32; i++) {
        final sRef = _db.collection('students').doc(i.toString());
        studentSnaps.add(await transaction.get(sRef));
      }

      // Update each student's totalLecturesHeld & lecturesAttended
      for (int i = 1; i <= 32; i++) {
        final sSnap = studentSnaps[i - 1];
        if (!sSnap.exists) continue;
        final sData = sSnap.data() as Map<String, dynamic>;

        final int currentHeld = (sData['totalLecturesHeld'] ?? 0) as int;
        final int currentAttended = (sData['lecturesAttended'] ?? 0) as int;
        final bool isPresent = attendanceMap[i.toString()] == true;

        transaction.update(sSnap.reference, {
          'totalLecturesHeld': currentHeld + 1,
          'lecturesAttended': isPresent ? currentAttended + 1 : currentAttended,
        });
      }

      transaction.update(pollRef, {
        'isActive': false,
        'isFinalized': true,
        'finalizedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// 4. Save Manual Roll Call Attendance (Mode 2)
  Future<String> saveManualRollCall({
    required String lectureName,
    required Map<int, bool> rollCallStatus,
    required int hostCrRollNo,
    required String hostCrName,
  }) async {
    final DateTime now = DateTime.now();
    final DocumentReference pollRef = _db.collection('polls').doc();

    final Map<String, bool> stringKeyMap = {};
    for (int i = 1; i <= 32; i++) {
      stringKeyMap[i.toString()] = rollCallStatus[i] ?? false;
    }

    await _db.runTransaction((transaction) async {
      final List<DocumentSnapshot> studentSnaps = [];
      for (int i = 1; i <= 32; i++) {
        final sRef = _db.collection('students').doc(i.toString());
        studentSnaps.add(await transaction.get(sRef));
      }

      for (int i = 1; i <= 32; i++) {
        final sSnap = studentSnaps[i - 1];
        if (!sSnap.exists) continue;
        final sData = sSnap.data() as Map<String, dynamic>;

        final int currentHeld = (sData['totalLecturesHeld'] ?? 0) as int;
        final int currentAttended = (sData['lecturesAttended'] ?? 0) as int;
        final bool isPresent = stringKeyMap[i.toString()] == true;

        transaction.update(sSnap.reference, {
          'totalLecturesHeld': currentHeld + 1,
          'lecturesAttended': isPresent ? currentAttended + 1 : currentAttended,
        });
      }

      transaction.set(pollRef, {
        'pollId': pollRef.id,
        'lectureName': lectureName.trim(),
        'mode': 'manual_roll_call',
        'isActive': false,
        'isFinalized': true,
        'geofenceEnabled': false,
        'hostCrRollNo': hostCrRollNo,
        'hostCrName': hostCrName,
        'createdAt': Timestamp.fromDate(now),
        'expiresAt': Timestamp.fromDate(now),
        'durationSeconds': 0,
        'attendanceMap': stringKeyMap,
        'usedDeviceIds': [],
      });
    });

    return pollRef.id;
  }

  /// 5. Post-Poll Override: Toggle any student between Present & Absent
  /// Automatically recalculates their cumulative lecturesAttended in Firestore
  Future<void> toggleStudentAttendanceOverride({
    required String pollId,
    required int rollNo,
    required bool newPresentStatus,
  }) async {
    final pollRef = _db.collection('polls').doc(pollId);
    final studentRef = _db.collection('students').doc(rollNo.toString());

    await _db.runTransaction((transaction) async {
      final pollSnap = await transaction.get(pollRef);
      final studentSnap = await transaction.get(studentRef);

      if (!pollSnap.exists || !studentSnap.exists) return;

      final pollData = pollSnap.data()!;
      final Map<String, dynamic> attendanceMap =
          Map<String, dynamic>.from(pollData['attendanceMap'] ?? {});
      final bool oldStatus = attendanceMap[rollNo.toString()] == true;

      if (oldStatus == newPresentStatus) return; // No change needed

      final bool isFinalized = pollData['isFinalized'] ?? false;

      // Update poll document's attendanceMap
      transaction.update(pollRef, {
        'attendanceMap.${rollNo.toString()}': newPresentStatus,
      });

      // If the poll was already finalized, adjust the student's cumulative count
      if (isFinalized) {
        final sData = studentSnap.data()!;
        int attended = (sData['lecturesAttended'] ?? 0) as int;
        final int held = (sData['totalLecturesHeld'] ?? 0) as int;

        if (newPresentStatus) {
          attended = (attended + 1).clamp(0, held);
        } else {
          attended = (attended - 1).clamp(0, held);
        }

        transaction.update(studentRef, {'lecturesAttended': attended});
      }
    });
  }
}
