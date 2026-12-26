import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_config.dart';
import 'auth_device_service.dart';
import 'geofence_service.dart';

class AttendanceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AuthDeviceService _authDeviceService = AuthDeviceService();
  final GeofenceService _geofenceService = GeofenceService();

  CollectionReference<Map<String, dynamic>> _pollsRef(String batchId) {
    return _db.collection('batches').doc(batchId).collection('polls');
  }

  CollectionReference<Map<String, dynamic>> _studentsRef(String batchId) {
    return _db.collection('batches').doc(batchId).collection('students');
  }

  /// 1. Start an Automatic Live Attendance Poll (Host CR is auto-marked Present)
  Future<String> startLivePoll({
    required String lectureName,
    String lectureType = 'Theory',
    required int durationSeconds,
    required bool geofenceEnabled,
    required int hostCrRollNo,
    required String hostCrName,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    // Ensure no other active poll is running in this batch before starting a new one
    final activePolls = await _pollsRef(batchId)
        .where('isActive', isEqualTo: true)
        .get();

    for (final doc in activePolls.docs) {
      await finalizeLivePoll(doc.id, batchId: batchId);
    }

    if (batchId == AppConfig.defaultBatchId) {
      final rootActive = await _db
          .collection('polls')
          .where('isActive', isEqualTo: true)
          .get();
      for (final doc in rootActive.docs) {
        await finalizeLivePoll(doc.id, batchId: batchId);
      }
    }

    final String hostDeviceId = await _authDeviceService.getHardwareDeviceId();
    final DateTime now = DateTime.now();
    final DateTime expiresAt = now.add(Duration(seconds: durationSeconds));

    // Build initial status map for all students in this batch (Host CR = true, others = false)
    final Map<String, bool> attendanceMap = {};
    final studentsSnap = await _studentsRef(batchId).get();
    if (studentsSnap.docs.isNotEmpty) {
      for (final doc in studentsSnap.docs) {
        final rNo = (doc.data()['rollNo'] ?? 0) as int;
        if (rNo > 0) {
          attendanceMap[rNo.toString()] = (rNo == hostCrRollNo);
        }
      }
    } else {
      for (int i = 1; i <= 32; i++) {
        attendanceMap[i.toString()] = (i == hostCrRollNo);
      }
    }

    final DocumentReference pollRef = _pollsRef(batchId).doc();
    final Map<String, dynamic> pollData = {
      'pollId': pollRef.id,
      'lectureName': lectureName.trim(),
      'lectureType': lectureType,
      'mode': 'auto_poll',
      'isActive': true,
      'isFinalized': false,
      'geofenceEnabled': geofenceEnabled,
      'hostCrRollNo': hostCrRollNo,
      'hostCrName': hostCrName,
      'createdAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'durationSeconds': durationSeconds,
      'attendanceMap': attendanceMap,
      'usedDeviceIds': [hostDeviceId],
      'batchId': batchId,
    };

    await pollRef.set(pollData);

    // Keep root polls synced for default batch backward compatibility
    if (batchId == AppConfig.defaultBatchId) {
      await _db.collection('polls').doc(pollRef.id).set(pollData);
    }

    return pollRef.id;
  }

  /// 2. Student / Co-CR Taps "MARK PRESENT" on Live Poll
  Future<void> markPresentInLivePoll({
    required String pollId,
    required int studentRollNo,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    DocumentReference pollRef = _pollsRef(batchId).doc(pollId);
    DocumentSnapshot pollSnap = await pollRef.get();

    if (!pollSnap.exists && batchId == AppConfig.defaultBatchId) {
      pollRef = _db.collection('polls').doc(pollId);
      pollSnap = await pollRef.get();
    }

    if (!pollSnap.exists) {
      throw Exception("Poll no longer exists.");
    }

    final pollData = pollSnap.data() as Map<String, dynamic>;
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

    // Step A: Verify Campus Geofence
    final bool geofenceEnabled = pollData['geofenceEnabled'] ?? true;
    if (geofenceEnabled) {
      await _geofenceService.verifyCampusGeofence();
    }

    // Step B: Get Hardware Device ID
    final String deviceId = await _authDeviceService.getHardwareDeviceId();

    // Step C: Contention-Free Atomic Update with Clean Retry Logic
    int attempts = 0;
    const int maxAttempts = 3;

    while (attempts < maxAttempts) {
      attempts++;
      try {
        final freshSnap = await pollRef.get();
        if (!freshSnap.exists) {
          throw Exception("Poll no longer exists.");
        }

        final freshData = freshSnap.data() as Map<String, dynamic>;
        final bool isFreshActive = freshData['isActive'] ?? false;
        final Timestamp freshExpiresAt = freshData['expiresAt'] as Timestamp;

        if (!isFreshActive || DateTime.now().isAfter(freshExpiresAt.toDate())) {
          throw Exception(
              "Time expired! This attendance poll has already closed.");
        }

        final freshAttendanceMap =
            Map<String, dynamic>.from(freshData['attendanceMap'] ?? {});
        if (freshAttendanceMap[studentRollNo.toString()] == true) {
          return; // Already marked present
        }

        final List<dynamic> usedDevices =
            List<dynamic>.from(freshData['usedDeviceIds'] ?? []);
        if (usedDevices.contains(deviceId)) {
          throw Exception(
            "Attendance was already marked from this phone in this lecture! Proxy blocked.",
          );
        }

        // Direct atomic update on nested field path & arrayUnion
        final updateMap = {
          'attendanceMap.$studentRollNo': true,
          'usedDeviceIds': FieldValue.arrayUnion([deviceId]),
        };

        await pollRef.update(updateMap);

        if (batchId == AppConfig.defaultBatchId) {
          try {
            await _db.collection('polls').doc(pollId).update(updateMap);
          } catch (_) {}
        }

        return; // Successfully marked present
      } on FirebaseException catch (fe) {
        if (attempts >= maxAttempts) {
          throw Exception(
            "Connection contention error while marking attendance (${fe.code}). Please try again.",
          );
        }
        await Future.delayed(Duration(milliseconds: 150 * attempts));
      } catch (e) {
        rethrow;
      }
    }
  }

  /// 3. Finalize Live Poll (Closes Poll & Updates Cumulative Student Stats)
  Future<void> finalizeLivePoll(
    String pollId, {
    String batchId = AppConfig.defaultBatchId,
  }) async {
    DocumentReference pollRef = _pollsRef(batchId).doc(pollId);
    DocumentSnapshot pSnap = await pollRef.get();
    if (!pSnap.exists && batchId == AppConfig.defaultBatchId) {
      pollRef = _db.collection('polls').doc(pollId);
      pSnap = await pollRef.get();
    }
    if (!pSnap.exists) return;

    final pollData = pSnap.data() as Map<String, dynamic>;
    final bool alreadyFinalized = pollData['isFinalized'] ?? false;
    if (alreadyFinalized) {
      await pollRef.update({'isActive': false});
      if (batchId == AppConfig.defaultBatchId) {
        try {
          await _db.collection('polls').doc(pollId).update({'isActive': false});
        } catch (_) {}
      }
      return;
    }

    final String lectureType = (pollData['lectureType'] ?? 'Theory').toString();
    final bool isPractical = (lectureType == 'Practical');
    final Map<String, dynamic> attendanceMap =
        Map<String, dynamic>.from(pollData['attendanceMap'] ?? {});

    // Fetch all student docs in this batch
    final studentsSnap = await _studentsRef(batchId).get();
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> studentDocs =
        studentsSnap.docs.isNotEmpty
            ? studentsSnap.docs
            : (batchId == AppConfig.defaultBatchId
                ? (await _db.collection('students').get()).docs
                : []);

    final WriteBatch batch = _db.batch();

    for (final sDoc in studentDocs) {
      final sData = sDoc.data();
      final int rollNo = (sData['rollNo'] ?? int.tryParse(sDoc.id) ?? 0) as int;
      if (rollNo <= 0) continue;

      final int currentHeld = (sData['totalLecturesHeld'] ?? 0) as int;
      final int currentAttended = (sData['lecturesAttended'] ?? 0) as int;
      final int currentTheoryHeld = (sData['theoryHeld'] ?? 0) as int;
      final int currentTheoryAttended = (sData['theoryAttended'] ?? 0) as int;
      final int currentPracticalHeld = (sData['practicalHeld'] ?? 0) as int;
      final int currentPracticalAttended =
          (sData['practicalAttended'] ?? 0) as int;

      final bool isPresent = attendanceMap[rollNo.toString()] == true;

      final Map<String, dynamic> updateFields = {
        'totalLecturesHeld': currentHeld + 1,
        'lecturesAttended': isPresent ? currentAttended + 1 : currentAttended,
      };

      if (isPractical) {
        updateFields['practicalHeld'] = currentPracticalHeld + 1;
        updateFields['practicalAttended'] = isPresent
            ? currentPracticalAttended + 1
            : currentPracticalAttended;
      } else {
        updateFields['theoryHeld'] = currentTheoryHeld + 1;
        updateFields['theoryAttended'] =
            isPresent ? currentTheoryAttended + 1 : currentTheoryAttended;
      }

      batch.update(sDoc.reference, updateFields);

      if (batchId == AppConfig.defaultBatchId) {
        final rootRef = _db.collection('students').doc(rollNo.toString());
        batch.set(rootRef, updateFields, SetOptions(merge: true));
      }
    }

    final Map<String, dynamic> pollFinalizedData = {
      'isActive': false,
      'isFinalized': true,
      'finalizedAt': FieldValue.serverTimestamp(),
    };

    batch.update(pollRef, pollFinalizedData);
    if (batchId == AppConfig.defaultBatchId) {
      final rootPollRef = _db.collection('polls').doc(pollId);
      batch.update(rootPollRef, pollFinalizedData);
    }

    await batch.commit();
  }

  /// 4. Save Manual Roll Call Attendance (Mode 2)
  Future<String> saveManualRollCall({
    required String lectureName,
    String lectureType = 'Theory',
    required Map<int, bool> rollCallStatus,
    required int hostCrRollNo,
    required String hostCrName,
    DateTime? lectureDate,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    final DateTime now = lectureDate ?? DateTime.now();
    final DocumentReference pollRef = _pollsRef(batchId).doc();
    final bool isPractical = (lectureType == 'Practical');

    final Map<String, bool> stringKeyMap = {};
    for (final entry in rollCallStatus.entries) {
      stringKeyMap[entry.key.toString()] = entry.value;
    }

    // Fetch student records for batch
    final studentsSnap = await _studentsRef(batchId).get();
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> studentDocs =
        studentsSnap.docs.isNotEmpty
            ? studentsSnap.docs
            : (batchId == AppConfig.defaultBatchId
                ? (await _db.collection('students').get()).docs
                : []);

    final WriteBatch batch = _db.batch();

    for (final sDoc in studentDocs) {
      final sData = sDoc.data();
      final int rollNo = (sData['rollNo'] ?? int.tryParse(sDoc.id) ?? 0) as int;
      if (rollNo <= 0) continue;

      final int currentHeld = (sData['totalLecturesHeld'] ?? 0) as int;
      final int currentAttended = (sData['lecturesAttended'] ?? 0) as int;
      final int currentTheoryHeld = (sData['theoryHeld'] ?? 0) as int;
      final int currentTheoryAttended = (sData['theoryAttended'] ?? 0) as int;
      final int currentPracticalHeld = (sData['practicalHeld'] ?? 0) as int;
      final int currentPracticalAttended =
          (sData['practicalAttended'] ?? 0) as int;

      final bool isPresent = stringKeyMap[rollNo.toString()] == true;

      final Map<String, dynamic> updateFields = {
        'totalLecturesHeld': currentHeld + 1,
        'lecturesAttended': isPresent ? currentAttended + 1 : currentAttended,
      };

      if (isPractical) {
        updateFields['practicalHeld'] = currentPracticalHeld + 1;
        updateFields['practicalAttended'] = isPresent
            ? currentPracticalAttended + 1
            : currentPracticalAttended;
      } else {
        updateFields['theoryHeld'] = currentTheoryHeld + 1;
        updateFields['theoryAttended'] =
            isPresent ? currentTheoryAttended + 1 : currentTheoryAttended;
      }

      batch.update(sDoc.reference, updateFields);

      if (batchId == AppConfig.defaultBatchId) {
        final rootRef = _db.collection('students').doc(rollNo.toString());
        batch.set(rootRef, updateFields, SetOptions(merge: true));
      }
    }

    final Map<String, dynamic> pollData = {
      'pollId': pollRef.id,
      'lectureName': lectureName.trim(),
      'lectureType': lectureType,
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
      'batchId': batchId,
    };

    batch.set(pollRef, pollData);
    if (batchId == AppConfig.defaultBatchId) {
      final rootPollRef = _db.collection('polls').doc(pollRef.id);
      batch.set(rootPollRef, pollData);
    }

    await batch.commit();
    return pollRef.id;
  }

  /// 5. Post-Poll Override: Toggle any student between Present & Absent
  /// Automatically recalculates their cumulative total & Theory/Practical attendance
  Future<void> toggleStudentAttendanceOverride({
    required String pollId,
    required int rollNo,
    required bool newPresentStatus,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    DocumentReference pollRef = _pollsRef(batchId).doc(pollId);
    DocumentReference studentRef =
        _studentsRef(batchId).doc(rollNo.toString());

    DocumentSnapshot pollSnap = await pollRef.get();
    if (!pollSnap.exists && batchId == AppConfig.defaultBatchId) {
      pollRef = _db.collection('polls').doc(pollId);
      studentRef = _db.collection('students').doc(rollNo.toString());
      pollSnap = await pollRef.get();
    }

    DocumentSnapshot studentSnap = await studentRef.get();
    if (!studentSnap.exists && batchId == AppConfig.defaultBatchId) {
      studentRef = _db.collection('students').doc(rollNo.toString());
      studentSnap = await studentRef.get();
    }

    if (!pollSnap.exists || !studentSnap.exists) return;

    final pollData = pollSnap.data() as Map<String, dynamic>;
    final Map<String, dynamic> attendanceMap =
        Map<String, dynamic>.from(pollData['attendanceMap'] ?? {});
    final bool oldStatus = attendanceMap[rollNo.toString()] == true;

    if (oldStatus == newPresentStatus) return; // No change needed

    final bool isFinalized = pollData['isFinalized'] ?? false;
    final String lectureType = (pollData['lectureType'] ?? 'Theory').toString();
    final bool isPractical = (lectureType == 'Practical');

    final WriteBatch batch = _db.batch();

    // Update poll document's attendanceMap
    batch.update(pollRef, {
      'attendanceMap.${rollNo.toString()}': newPresentStatus,
    });
    if (batchId == AppConfig.defaultBatchId) {
      final rootPollRef = _db.collection('polls').doc(pollId);
      batch.update(rootPollRef, {
        'attendanceMap.${rollNo.toString()}': newPresentStatus,
      });
    }

    // If poll was finalized, adjust student counters
    if (isFinalized) {
      final sData = studentSnap.data() as Map<String, dynamic>;
      int attended = (sData['lecturesAttended'] ?? 0) as int;
      final int held = (sData['totalLecturesHeld'] ?? 0) as int;
      int theoryAttended = (sData['theoryAttended'] ?? 0) as int;
      final int theoryHeld = (sData['theoryHeld'] ?? 0) as int;
      int practicalAttended = (sData['practicalAttended'] ?? 0) as int;
      final int practicalHeld = (sData['practicalHeld'] ?? 0) as int;

      if (newPresentStatus) {
        attended = (attended + 1).clamp(0, held);
      } else {
        attended = (attended - 1).clamp(0, held);
      }

      final Map<String, dynamic> studentUpdates = {
        'lecturesAttended': attended,
      };

      if (isPractical) {
        if (newPresentStatus) {
          practicalAttended = (practicalAttended + 1).clamp(0, practicalHeld);
        } else {
          practicalAttended = (practicalAttended - 1).clamp(0, practicalHeld);
        }
        studentUpdates['practicalAttended'] = practicalAttended;
      } else {
        if (newPresentStatus) {
          theoryAttended = (theoryAttended + 1).clamp(0, theoryHeld);
        } else {
          theoryAttended = (theoryAttended - 1).clamp(0, theoryHeld);
        }
        studentUpdates['theoryAttended'] = theoryAttended;
      }

      batch.update(studentRef, studentUpdates);

      if (batchId == AppConfig.defaultBatchId) {
        final rootStudentRef = _db.collection('students').doc(rollNo.toString());
        batch.set(rootStudentRef, studentUpdates, SetOptions(merge: true));
      }
    }

    await batch.commit();
  }

  /// 6. Delete Poll / Lecture Record with Automatic Attendance Rollback
  Future<void> deletePollRecord(
    String pollId, {
    String batchId = AppConfig.defaultBatchId,
  }) async {
    DocumentReference pollRef = _pollsRef(batchId).doc(pollId);
    DocumentSnapshot pollSnap = await pollRef.get();
    if (!pollSnap.exists && batchId == AppConfig.defaultBatchId) {
      pollRef = _db.collection('polls').doc(pollId);
      pollSnap = await pollRef.get();
    }
    if (!pollSnap.exists) return;

    final pollData = pollSnap.data() as Map<String, dynamic>;
    final bool isFinalized = (pollData['isFinalized'] ?? false) as bool;
    final String lectureType = (pollData['lectureType'] ?? 'Theory').toString();
    final bool isPractical = (lectureType == 'Practical');
    final Map<String, dynamic> attendanceMap =
        Map<String, dynamic>.from(pollData['attendanceMap'] ?? {});

    final WriteBatch batch = _db.batch();

    if (isFinalized) {
      final studentsSnap = await _studentsRef(batchId).get();
      final List<QueryDocumentSnapshot<Map<String, dynamic>>> studentDocs =
          studentsSnap.docs.isNotEmpty
              ? studentsSnap.docs
              : (batchId == AppConfig.defaultBatchId
                  ? (await _db.collection('students').get()).docs
                  : []);

      for (final sDoc in studentDocs) {
        final sData = sDoc.data();
        final int rollNo = (sData['rollNo'] ?? int.tryParse(sDoc.id) ?? 0) as int;
        if (rollNo <= 0) continue;

        final int currentHeld = (sData['totalLecturesHeld'] ?? 0) as int;
        final int currentAttended = (sData['lecturesAttended'] ?? 0) as int;
        final int currentTheoryHeld = (sData['theoryHeld'] ?? 0) as int;
        final int currentTheoryAttended = (sData['theoryAttended'] ?? 0) as int;
        final int currentPracticalHeld = (sData['practicalHeld'] ?? 0) as int;
        final int currentPracticalAttended =
            (sData['practicalAttended'] ?? 0) as int;

        final bool wasPresent = attendanceMap[rollNo.toString()] == true;

        final int newHeld = (currentHeld - 1).clamp(0, 999999);
        final int newAttended = wasPresent
            ? (currentAttended - 1).clamp(0, newHeld)
            : currentAttended.clamp(0, newHeld);

        final Map<String, dynamic> updates = {
          'totalLecturesHeld': newHeld,
          'lecturesAttended': newAttended,
        };

        if (isPractical) {
          final int newPracticalHeld =
              (currentPracticalHeld - 1).clamp(0, 999999);
          final int newPracticalAttended = wasPresent
              ? (currentPracticalAttended - 1).clamp(0, newPracticalHeld)
              : currentPracticalAttended.clamp(0, newPracticalHeld);
          updates['practicalHeld'] = newPracticalHeld;
          updates['practicalAttended'] = newPracticalAttended;
        } else {
          final int newTheoryHeld = (currentTheoryHeld - 1).clamp(0, 999999);
          final int newTheoryAttended = wasPresent
              ? (currentTheoryAttended - 1).clamp(0, newTheoryHeld)
              : currentTheoryAttended.clamp(0, newTheoryHeld);
          updates['theoryHeld'] = newTheoryHeld;
          updates['theoryAttended'] = newTheoryAttended;
        }

        batch.update(sDoc.reference, updates);

        if (batchId == AppConfig.defaultBatchId) {
          final rootRef = _db.collection('students').doc(rollNo.toString());
          batch.set(rootRef, updates, SetOptions(merge: true));
        }
      }
    }

    batch.delete(pollRef);
    if (batchId == AppConfig.defaultBatchId) {
      batch.delete(_db.collection('polls').doc(pollId));
    }

    await batch.commit();
  }

  /// 7. Bulk Baseline Backfill for Initial Days (e.g. Past 10 Days)
  Future<void> bulkBackfillAttendance({
    required int totalLecturesHeld,
    required Map<int, int> studentAttendedMap,
    int? theoryHeld,
    Map<int, int>? studentTheoryMap,
    int? practicalHeld,
    Map<int, int>? studentPracticalMap,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    final studentsSnap = await _studentsRef(batchId).get();
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> studentDocs =
        studentsSnap.docs.isNotEmpty
            ? studentsSnap.docs
            : (batchId == AppConfig.defaultBatchId
                ? (await _db.collection('students').get()).docs
                : []);

    final WriteBatch batch = _db.batch();

    for (final sDoc in studentDocs) {
      final sData = sDoc.data();
      final int rollNo = (sData['rollNo'] ?? int.tryParse(sDoc.id) ?? 0) as int;
      if (rollNo <= 0) continue;

      final int attended =
          (studentAttendedMap[rollNo] ?? 0).clamp(0, totalLecturesHeld);

      final Map<String, dynamic> updates = {
        'totalLecturesHeld': totalLecturesHeld,
        'lecturesAttended': attended,
      };

      if (theoryHeld != null) {
        final int currentTheoryAtt = (sData['theoryAttended'] ?? 0) as int;
        final int tAtt = (studentTheoryMap?[rollNo] ?? currentTheoryAtt)
            .clamp(0, theoryHeld);
        updates['theoryHeld'] = theoryHeld;
        updates['theoryAttended'] = tAtt;
      }

      if (practicalHeld != null) {
        final int currentPracticalAtt = (sData['practicalAttended'] ?? 0) as int;
        final int pAtt = (studentPracticalMap?[rollNo] ?? currentPracticalAtt)
            .clamp(0, practicalHeld);
        updates['practicalHeld'] = practicalHeld;
        updates['practicalAttended'] = pAtt;
      }

      batch.update(sDoc.reference, updates);

      if (batchId == AppConfig.defaultBatchId) {
        final rootRef = _db.collection('students').doc(rollNo.toString());
        batch.set(rootRef, updates, SetOptions(merge: true));
      }
    }

    await batch.commit();

    // Also persist baseline targets in config/cr_settings
    try {
      final Map<String, dynamic> configUpdates = {
        'totalLecturesHeld': totalLecturesHeld,
        if (theoryHeld != null) 'theoryHeld': theoryHeld,
        if (practicalHeld != null) 'practicalHeld': practicalHeld,
      };
      await _db
          .collection('batches')
          .doc(batchId)
          .collection('config')
          .doc('cr_settings')
          .set(configUpdates, SetOptions(merge: true));
      if (batchId == AppConfig.defaultBatchId) {
        await _db
            .collection('config')
            .doc('cr_settings')
            .set(configUpdates, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  /// 8. Update Baseline Held Totals (Theory / Practical / Total) Across Batch & Config
  Future<void> updateLectureTotals({
    required int theoryHeld,
    required int practicalHeld,
    int? totalLecturesHeld,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    final int effectiveTotal =
        totalLecturesHeld ?? (theoryHeld + practicalHeld);
    final Map<String, dynamic> configUpdates = {
      'theoryHeld': theoryHeld,
      'practicalHeld': practicalHeld,
      'totalLecturesHeld': effectiveTotal,
    };

    try {
      await _db
          .collection('batches')
          .doc(batchId)
          .collection('config')
          .doc('cr_settings')
          .set(configUpdates, SetOptions(merge: true));
      if (batchId == AppConfig.defaultBatchId) {
        await _db
            .collection('config')
            .doc('cr_settings')
            .set(configUpdates, SetOptions(merge: true));
      }
    } catch (_) {}

    final studentsSnap = await _studentsRef(batchId).get();
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> studentDocs =
        studentsSnap.docs.isNotEmpty
            ? studentsSnap.docs
            : (batchId == AppConfig.defaultBatchId
                ? (await _db.collection('students').get()).docs
                : []);

    final WriteBatch batch = _db.batch();
    for (final sDoc in studentDocs) {
      final sData = sDoc.data();
      final int rollNo = (sData['rollNo'] ?? int.tryParse(sDoc.id) ?? 0) as int;
      if (rollNo <= 0) continue;

      final int curLecturesAtt = (sData['lecturesAttended'] ?? 0) as int;
      final int curTheoryAtt = (sData['theoryAttended'] ?? 0) as int;
      final int curPracticalAtt = (sData['practicalAttended'] ?? 0) as int;

      final Map<String, dynamic> updates = {
        'totalLecturesHeld': effectiveTotal,
        'theoryHeld': theoryHeld,
        'practicalHeld': practicalHeld,
        'lecturesAttended': curLecturesAtt.clamp(0, effectiveTotal),
        'theoryAttended': curTheoryAtt.clamp(0, theoryHeld),
        'practicalAttended': curPracticalAtt.clamp(0, practicalHeld),
      };

      batch.update(sDoc.reference, updates);

      if (batchId == AppConfig.defaultBatchId) {
        final rootRef = _db.collection('students').doc(rollNo.toString());
        batch.set(rootRef, updates, SetOptions(merge: true));
      }
    }

    await batch.commit();
  }
}
