import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_config.dart';
import 'auth_device_service.dart';
import 'geofence_service.dart';

class AttendanceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AuthDeviceService _authDeviceService = AuthDeviceService();
  final GeofenceService _geofenceService = GeofenceService();

  CollectionReference<FirestoreMap> _pollsRef(String batchId) {
    return _db.collection('batches').doc(batchId).collection('polls');
  }

  CollectionReference<FirestoreMap> _studentsRef(String batchId) {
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
    final activePolls =
        await _pollsRef(batchId).where('isActive', isEqualTo: true).get();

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
        final rNo = (doc.data()['rollNo'] as num?)?.toInt() ??
            int.tryParse(doc.id) ??
            0;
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
    final FirestoreMap pollData = {
      'pollId': pollRef.id,
      'lectureName': lectureName.trim(),
      'lectureType': lectureType,
      'mode': 'auto_poll',
      'isActive': true,
      'isFinalized': false,
      'isFinalizing': false,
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

    final pollData = pollSnap.data() as FirestoreMap;
    final bool isActive = pollData['isActive'] == true;
    final Timestamp? expiresAtTs = pollData['expiresAt'] as Timestamp?;
    // Allow 5-minute tolerance for student phone clock drift; CR controls isActive
    final bool hardExpired = expiresAtTs != null &&
        DateTime.now()
            .isAfter(expiresAtTs.toDate().add(const Duration(minutes: 5)));

    if (!isActive || hardExpired) {
      throw Exception("Time expired! This attendance poll has already closed.");
    }

    final FirestoreMap attendanceMap =
        FirestoreMap.from(pollData['attendanceMap'] ?? {});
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

        final freshData = freshSnap.data() as FirestoreMap;
        final bool isFreshActive = freshData['isActive'] == true;
        if (!isFreshActive) {
          throw Exception(
              "Time expired! This attendance poll has already closed.");
        }

        final freshAttendanceMap =
            FirestoreMap.from(freshData['attendanceMap'] ?? {});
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

        final updateMap = {
          'attendanceMap.$studentRollNo': true,
          'usedDeviceIds': FieldValue.arrayUnion([deviceId]),
        };

        await pollRef.update(updateMap);

        final rootPollRef = _db.collection('polls').doc(pollId);
        if (batchId == AppConfig.defaultBatchId &&
            pollRef.path != rootPollRef.path) {
          try {
            await rootPollRef.update(updateMap);
          } catch (_) {}
        }

        return; // Successfully marked present
      } on FirebaseException catch (fe) {
        if (attempts >= maxAttempts) {
          throw Exception(
            "Connection contention error while marking attendance (${fe.code}). Please try again.",
          );
        }
        await Future.delayed(Duration(milliseconds: 200 * attempts));
      } catch (e) {
        rethrow;
      }
    }
  }

  /// 3. Finalize Live Poll (Transaction-Locked — Impossible to Double-Count)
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

    // Atomic lock so two phones can NEVER finalize the same poll simultaneously
    FirestoreMap? lockedPollData;
    final bool acquiredLock = await _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(pollRef);
      if (!snap.exists) return false;
      final data = snap.data() as FirestoreMap;
      if (data['isFinalized'] == true || data['isFinalizing'] == true) {
        if (data['isActive'] == true) {
          tx.update(pollRef, {'isActive': false});
        }
        return false;
      }
      lockedPollData = FirestoreMap.from(data);
      tx.update(pollRef, {'isFinalizing': true, 'isActive': false});
      return true;
    });

    if (!acquiredLock || lockedPollData == null) return;

    try {
      final pollData = lockedPollData!;
      final String lectureType =
          (pollData['lectureType'] ?? 'Theory').toString();
      final bool isPractical = (lectureType == 'Practical');
      final FirestoreMap attendanceMap =
          FirestoreMap.from(pollData['attendanceMap'] ?? {});

      final studentsSnap = await _studentsRef(batchId).get();
      final List<QueryDocumentSnapshot<FirestoreMap>> studentDocs =
          studentsSnap.docs.isNotEmpty
              ? studentsSnap.docs
              : (batchId == AppConfig.defaultBatchId
                  ? (await _db.collection('students').get()).docs
                  : []);

      final WriteBatch batch = _db.batch();

      for (final sDoc in studentDocs) {
        final sData = sDoc.data();
        final int rollNo =
            (sData['rollNo'] as num?)?.toInt() ?? int.tryParse(sDoc.id) ?? 0;
        if (rollNo <= 0) continue;

        final int currentHeld =
            (sData['totalLecturesHeld'] as num?)?.toInt() ?? 0;
        final int currentAttended =
            (sData['lecturesAttended'] as num?)?.toInt() ?? 0;
        final int currentTheoryHeld =
            (sData['theoryHeld'] as num?)?.toInt() ?? 0;
        final int currentTheoryAttended =
            (sData['theoryAttended'] as num?)?.toInt() ?? 0;
        final int currentPracticalHeld =
            (sData['practicalHeld'] as num?)?.toInt() ?? 0;
        final int currentPracticalAttended =
            (sData['practicalAttended'] as num?)?.toInt() ?? 0;

        final bool isPresent = attendanceMap[rollNo.toString()] == true;

        final FirestoreMap updateFields = {
          'rollNo': rollNo,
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

      final FirestoreMap pollFinalizedData = {
        'isActive': false,
        'isFinalized': true,
        'isFinalizing': false,
        'finalizedAt': FieldValue.serverTimestamp(),
      };

      batch.update(pollRef, pollFinalizedData);

      final rootPollRef = _db.collection('polls').doc(pollId);
      if (batchId == AppConfig.defaultBatchId &&
          pollRef.path != rootPollRef.path) {
        final rootPollSnap = await rootPollRef.get();
        if (rootPollSnap.exists) {
          batch.update(rootPollRef, pollFinalizedData);
        }
      }

      await batch.commit();
    } catch (e) {
      // Release lock if batch failed so CR can retry
      await pollRef.update({'isFinalizing': false});
      rethrow;
    }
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

    final studentsSnap = await _studentsRef(batchId).get();
    final List<QueryDocumentSnapshot<FirestoreMap>> studentDocs =
        studentsSnap.docs.isNotEmpty
            ? studentsSnap.docs
            : (batchId == AppConfig.defaultBatchId
                ? (await _db.collection('students').get()).docs
                : []);

    final WriteBatch batch = _db.batch();

    for (final sDoc in studentDocs) {
      final sData = sDoc.data();
      final int rollNo =
          (sData['rollNo'] as num?)?.toInt() ?? int.tryParse(sDoc.id) ?? 0;
      if (rollNo <= 0) continue;

      final int currentHeld =
          (sData['totalLecturesHeld'] as num?)?.toInt() ?? 0;
      final int currentAttended =
          (sData['lecturesAttended'] as num?)?.toInt() ?? 0;
      final int currentTheoryHeld = (sData['theoryHeld'] as num?)?.toInt() ?? 0;
      final int currentTheoryAttended =
          (sData['theoryAttended'] as num?)?.toInt() ?? 0;
      final int currentPracticalHeld =
          (sData['practicalHeld'] as num?)?.toInt() ?? 0;
      final int currentPracticalAttended =
          (sData['practicalAttended'] as num?)?.toInt() ?? 0;

      final bool isPresent = stringKeyMap[rollNo.toString()] == true;

      final FirestoreMap updateFields = {
        'rollNo': rollNo,
        'totalLecturesHeld': currentHeld + 1,
        'lecturesAttended': isPresent ? currentAttended + 1 : currentAttended,
      };

      if (isPractical) {
        updateFields['practicalHeld'] = currentPracticalHeld + 1;
        updateFields['practicalAttended'] =
            isPresent ? currentPracticalAttended + 1 : currentPracticalAttended;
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

    final FirestoreMap pollData = {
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
  Future<void> toggleStudentAttendanceOverride({
    required String pollId,
    required int rollNo,
    required bool newPresentStatus,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    DocumentReference pollRef = _pollsRef(batchId).doc(pollId);
    DocumentReference studentRef = _studentsRef(batchId).doc(rollNo.toString());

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

    final pollData = pollSnap.data() as FirestoreMap;
    final FirestoreMap attendanceMap =
        FirestoreMap.from(pollData['attendanceMap'] ?? {});
    final bool oldStatus = attendanceMap[rollNo.toString()] == true;

    if (oldStatus == newPresentStatus) return;

    final bool isFinalized = pollData['isFinalized'] == true;
    final String lectureType = (pollData['lectureType'] ?? 'Theory').toString();
    final bool isPractical = (lectureType == 'Practical');

    final WriteBatch batch = _db.batch();

    batch.update(pollRef, {
      'attendanceMap.${rollNo.toString()}': newPresentStatus,
    });

    final rootPollRef = _db.collection('polls').doc(pollId);
    if (batchId == AppConfig.defaultBatchId &&
        pollRef.path != rootPollRef.path) {
      final rootPollSnap = await rootPollRef.get();
      if (rootPollSnap.exists) {
        batch.update(rootPollRef, {
          'attendanceMap.${rollNo.toString()}': newPresentStatus,
        });
      }
    }

    if (isFinalized) {
      final sData = studentSnap.data() as FirestoreMap;
      int attended = (sData['lecturesAttended'] as num?)?.toInt() ?? 0;
      final int held = (sData['totalLecturesHeld'] as num?)?.toInt() ?? 0;
      int theoryAttended = (sData['theoryAttended'] as num?)?.toInt() ?? 0;
      final int theoryHeld = (sData['theoryHeld'] as num?)?.toInt() ?? 0;
      int practicalAttended =
          (sData['practicalAttended'] as num?)?.toInt() ?? 0;
      final int practicalHeld = (sData['practicalHeld'] as num?)?.toInt() ?? 0;

      if (newPresentStatus) {
        attended = (attended + 1).clamp(0, held);
      } else {
        attended = (attended - 1).clamp(0, held);
      }

      final FirestoreMap studentUpdates = {
        'rollNo': rollNo,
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
        final rootStudentRef =
            _db.collection('students').doc(rollNo.toString());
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

    final pollData = pollSnap.data() as FirestoreMap;
    final bool isFinalized = pollData['isFinalized'] == true;
    final String lectureType = (pollData['lectureType'] ?? 'Theory').toString();
    final bool isPractical = (lectureType == 'Practical');
    final FirestoreMap attendanceMap =
        FirestoreMap.from(pollData['attendanceMap'] ?? {});

    final WriteBatch batch = _db.batch();

    if (isFinalized) {
      final studentsSnap = await _studentsRef(batchId).get();
      final List<QueryDocumentSnapshot<FirestoreMap>> studentDocs =
          studentsSnap.docs.isNotEmpty
              ? studentsSnap.docs
              : (batchId == AppConfig.defaultBatchId
                  ? (await _db.collection('students').get()).docs
                  : []);

      for (final sDoc in studentDocs) {
        final sData = sDoc.data();
        final int rollNo =
            (sData['rollNo'] as num?)?.toInt() ?? int.tryParse(sDoc.id) ?? 0;
        if (rollNo <= 0) continue;

        final int currentHeld =
            (sData['totalLecturesHeld'] as num?)?.toInt() ?? 0;
        final int currentAttended =
            (sData['lecturesAttended'] as num?)?.toInt() ?? 0;
        final int currentTheoryHeld =
            (sData['theoryHeld'] as num?)?.toInt() ?? 0;
        final int currentTheoryAttended =
            (sData['theoryAttended'] as num?)?.toInt() ?? 0;
        final int currentPracticalHeld =
            (sData['practicalHeld'] as num?)?.toInt() ?? 0;
        final int currentPracticalAttended =
            (sData['practicalAttended'] as num?)?.toInt() ?? 0;

        final bool wasPresent = attendanceMap[rollNo.toString()] == true;

        final int newHeld = (currentHeld - 1).clamp(0, 999999);
        final int newAttended = wasPresent
            ? (currentAttended - 1).clamp(0, newHeld)
            : currentAttended.clamp(0, newHeld);

        final FirestoreMap updates = {
          'rollNo': rollNo,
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
    final rootPollRef = _db.collection('polls').doc(pollId);
    if (batchId == AppConfig.defaultBatchId &&
        pollRef.path != rootPollRef.path) {
      batch.delete(rootPollRef);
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
    final List<QueryDocumentSnapshot<FirestoreMap>> studentDocs =
        studentsSnap.docs.isNotEmpty
            ? studentsSnap.docs
            : (batchId == AppConfig.defaultBatchId
                ? (await _db.collection('students').get()).docs
                : []);

    final WriteBatch batch = _db.batch();

    for (final sDoc in studentDocs) {
      final sData = sDoc.data();
      final int rollNo =
          (sData['rollNo'] as num?)?.toInt() ?? int.tryParse(sDoc.id) ?? 0;
      if (rollNo <= 0) continue;

      final int attended =
          (studentAttendedMap[rollNo] ?? 0).clamp(0, totalLecturesHeld);

      final FirestoreMap updates = {
        'rollNo': rollNo,
        'totalLecturesHeld': totalLecturesHeld,
        'lecturesAttended': attended,
      };

      if (theoryHeld != null) {
        final int currentTheoryAtt =
            (sData['theoryAttended'] as num?)?.toInt() ?? 0;
        final int tAtt = (studentTheoryMap?[rollNo] ?? currentTheoryAtt)
            .clamp(0, theoryHeld);
        updates['theoryHeld'] = theoryHeld;
        updates['theoryAttended'] = tAtt;
      }

      if (practicalHeld != null) {
        final int currentPracticalAtt =
            (sData['practicalAttended'] as num?)?.toInt() ?? 0;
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

    try {
      final FirestoreMap configUpdates = {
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
    final FirestoreMap configUpdates = {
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
    final List<QueryDocumentSnapshot<FirestoreMap>> studentDocs =
        studentsSnap.docs.isNotEmpty
            ? studentsSnap.docs
            : (batchId == AppConfig.defaultBatchId
                ? (await _db.collection('students').get()).docs
                : []);

    final WriteBatch batch = _db.batch();
    for (final sDoc in studentDocs) {
      final sData = sDoc.data();
      final int rollNo =
          (sData['rollNo'] as num?)?.toInt() ?? int.tryParse(sDoc.id) ?? 0;
      if (rollNo <= 0) continue;

      final int curLecturesAtt =
          (sData['lecturesAttended'] as num?)?.toInt() ?? 0;
      final int curTheoryAtt = (sData['theoryAttended'] as num?)?.toInt() ?? 0;
      final int curPracticalAtt =
          (sData['practicalAttended'] as num?)?.toInt() ?? 0;

      final FirestoreMap updates = {
        'rollNo': rollNo,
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
