import 'dart:io';
import 'dart:math';
import 'package:android_id/android_id.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/batch_model.dart';
import '../models/student_model.dart';

typedef FirestoreMap = Map<String, dynamic>;
typedef StudentProfileMap = FirestoreMap;

class GoogleSignInStepResult {
  final User firebaseUser;
  final bool needsRollClaim;
  final StudentProfileMap? studentData;
  final bool isCrSession;

  const GoogleSignInStepResult({
    required this.firebaseUser,
    required this.needsRollClaim,
    this.studentData,
    this.isCrSession = false,
  });
}

class AuthDeviceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: const ['email']);
  static const AndroidId _androidIdPlugin = AndroidId();

  static const String keyLoggedInRollNo = 'loggedInRollNo';
  static const String keyIsCrSession = 'isCrSession';
  static const String keyActiveBatchId = 'activeBatchId';
  static const String _keyLocalDeviceId = 'attend_local_device_id';

  /// Save active login session locally
  Future<void> saveSession({
    required int rollNo,
    required bool isCrSession,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(keyLoggedInRollNo, rollNo);
    await prefs.setBool(keyIsCrSession, isCrSession);
    await prefs.setString(keyActiveBatchId, batchId);
  }

  /// Retrieve saved session if available
  Future<FirestoreMap?> getSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    final int? rollNo = prefs.getInt(keyLoggedInRollNo);
    final bool? isCr = prefs.getBool(keyIsCrSession);
    final String? batchId = prefs.getString(keyActiveBatchId);
    if (rollNo != null && isCr != null) {
      return {
        'rollNo': rollNo,
        'isCrSession': isCr,
        'batchId': batchId ?? AppConfig.defaultBatchId,
      };
    }
    return null;
  }

  /// Clear saved session from local storage
  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyLoggedInRollNo);
    await prefs.remove(keyIsCrSession);
  }

  /// Get active batch ID from local storage
  Future<String> getActiveBatchId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(keyActiveBatchId) ?? AppConfig.defaultBatchId;
  }

  /// Set active batch ID in local storage
  Future<void> setActiveBatchId(String batchId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyActiveBatchId, batchId);
  }

  /// Reference helper for students collection scoped by batch
  CollectionReference<FirestoreMap> studentsRef(String batchId) {
    return _db.collection('batches').doc(batchId).collection('students');
  }

  /// Reference helper for config document scoped by batch
  DocumentReference<FirestoreMap> configRef(String batchId) {
    return _db
        .collection('batches')
        .doc(batchId)
        .collection('config')
        .doc('cr_settings');
  }

  /// Stream of students for a batch
  Stream<QuerySnapshot<FirestoreMap>> getStudentsStream({
    String batchId = AppConfig.defaultBatchId,
  }) {
    return studentsRef(batchId).orderBy('rollNo').snapshots();
  }

  /// Stream of all registered batches
  Stream<QuerySnapshot<FirestoreMap>> getBatchesStream() {
    return _db.collection('batches').orderBy('name').snapshots();
  }

  /// Fetch all batches once
  Future<List<BatchModel>> getBatches() async {
    final snap = await _db.collection('batches').orderBy('name').get();
    if (snap.docs.isEmpty) {
      return [
        BatchModel(
          id: AppConfig.defaultBatchId,
          name: AppConfig.defaultBatchName,
          createdAt: DateTime.now(),
        ),
      ];
    }
    return snap.docs.map((d) => BatchModel.fromMap(d.data(), d.id)).toList();
  }

  /// Create a new batch
  Future<void> createBatch({
    required String batchId,
    required String batchName,
  }) async {
    final cleanId = batchId.trim().toLowerCase().replaceAll(' ', '_');
    final cleanName = batchName.trim();
    if (cleanId.isEmpty || cleanName.isEmpty) {
      throw Exception("Batch ID and Batch Name cannot be empty.");
    }

    final batchDoc = _db.collection('batches').doc(cleanId);
    final snap = await batchDoc.get();
    if (snap.exists) {
      throw Exception("Batch ID '$cleanId' already exists.");
    }

    await batchDoc.set({
      'id': cleanId,
      'name': cleanName,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await configRef(cleanId).set({
      'cr1Email': AppConfig.defaultCr1Email.toLowerCase().trim(),
      'cr1RollNo': AppConfig.defaultCr1RollNo,
      'cr2Email': AppConfig.defaultCr2Email.toLowerCase().trim(),
      'cr2RollNo': AppConfig.defaultCr2RollNo,
      'assistCr1RollNo': AppConfig.defaultAssistCr1RollNo,
      'assistCr2RollNo': AppConfig.defaultAssistCr2RollNo,
      'collegeLat': AppConfig.collegeLat,
      'collegeLng': AppConfig.collegeLng,
      'geofenceRadiusMeters': AppConfig.defaultGeofenceRadiusMeters,
    });
  }

  /// 1. Auto-Seed Batch, 32 Students & Default CR/Geofence Config on First Launch
  Future<void> ensureInitialSeedData({
    String batchId = AppConfig.defaultBatchId,
  }) async {
    final batchRef = _db.collection('batches').doc(batchId);
    final batchSnap = await batchRef.get();
    if (!batchSnap.exists) {
      await batchRef.set({
        'id': batchId,
        'name': AppConfig.defaultBatchName,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    final FirestoreMap initialConfig = {
      'cr1Email': AppConfig.defaultCr1Email.toLowerCase().trim(),
      'cr1RollNo': AppConfig.defaultCr1RollNo,
      'cr2Email': AppConfig.defaultCr2Email.toLowerCase().trim(),
      'cr2RollNo': AppConfig.defaultCr2RollNo,
      'assistCr1RollNo': AppConfig.defaultAssistCr1RollNo,
      'assistCr2RollNo': AppConfig.defaultAssistCr2RollNo,
      'collegeLat': AppConfig.collegeLat,
      'collegeLng': AppConfig.collegeLng,
      'geofenceRadiusMeters': AppConfig.defaultGeofenceRadiusMeters,
    };

    final rootConfigRef = _db.collection('config').doc('cr_settings');
    final rootConfigSnap = await rootConfigRef.get();
    if (!rootConfigSnap.exists) {
      await rootConfigRef.set(initialConfig);
    }

    final scopedConfigRef = configRef(batchId);
    final scopedConfigSnap = await scopedConfigRef.get();
    if (!scopedConfigSnap.exists) {
      await scopedConfigRef.set(initialConfig);
    }

    final scopedStudentsSnap = await studentsRef(batchId).limit(1).get();
    if (scopedStudentsSnap.docs.isEmpty) {
      final rootStudentsSnap = await _db.collection('students').get();
      final WriteBatch batch = _db.batch();

      if (rootStudentsSnap.docs.isNotEmpty &&
          batchId == AppConfig.defaultBatchId) {
        for (final doc in rootStudentsSnap.docs) {
          final sRef = studentsRef(batchId).doc(doc.id);
          final data = FirestoreMap.from(doc.data());
          data['batchId'] = batchId;
          data['isAssistCR'] = data['isAssistCR'] ?? false;
          data['theoryAttended'] = data['theoryAttended'] ?? 0;
          data['theoryHeld'] = data['theoryHeld'] ?? 0;
          data['practicalAttended'] = data['practicalAttended'] ?? 0;
          data['practicalHeld'] = data['practicalHeld'] ?? 0;
          batch.set(sRef, data);
        }
      } else {
        for (final student in AppConfig.initialRoster) {
          final sRef = studentsRef(batchId).doc(student.rollNo.toString());
          final data = student.toMap();
          data['batchId'] = batchId;
          batch.set(sRef, data);

          if (batchId == AppConfig.defaultBatchId) {
            final rootDocRef =
                _db.collection('students').doc(student.rollNo.toString());
            batch.set(rootDocRef, data, SetOptions(merge: true));
          }
        }
      }
      await batch.commit();
    }
  }

  /// Generate & persist a fallback unique ID (used on Web or if OS ID is unavailable)
  Future<String> _getOrCreateLocalFallbackId(String prefix) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_keyLocalDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;

    final rand = Random.secure();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final generated = '${prefix}_$hex';
    await prefs.setString(_keyLocalDeviceId, generated);
    return generated;
  }

  /// 2. Get Truly Unique Device ID (Fixes Build.ID collision bug)
  /// Used strictly for Option A: Per-Poll anti-proxy device lock.
  Future<String> getHardwareDeviceId() async {
    if (kIsWeb) {
      return _getOrCreateLocalFallbackId('web');
    }

    try {
      if (Platform.isAndroid) {
        final String? androidId = await _androidIdPlugin.getId();
        if (androidId != null && androidId.trim().isNotEmpty) {
          return 'and_${androidId.trim()}';
        }
        return await _getOrCreateLocalFallbackId('and_fb');
      } else if (Platform.isIOS) {
        final iosInfo = await DeviceInfoPlugin().iosInfo;
        final idfv = iosInfo.identifierForVendor;
        if (idfv != null && idfv.trim().isNotEmpty) {
          return 'ios_${idfv.trim()}';
        }
        return await _getOrCreateLocalFallbackId('ios_fb');
      } else if (Platform.isWindows) {
        final winInfo = await DeviceInfoPlugin().windowsInfo;
        if (winInfo.deviceId.trim().isNotEmpty) {
          return 'win_${winInfo.deviceId.trim()}';
        }
      }
    } catch (e) {
      debugPrint('Hardware device ID lookup fallback: $e');
    }

    return _getOrCreateLocalFallbackId('dev');
  }

  /// Deprecated under Option A: Login is no longer hardware-locked.
  Future<void> verifyAndBindDevice(
    int rollNo, {
    String batchId = AppConfig.defaultBatchId,
  }) async {
    return;
  }

  /// Helper to load CR email whitelist for a batch
  Future<FirestoreMap> _loadCrWhitelist(String batchId) async {
    DocumentSnapshot configSnap = await configRef(batchId).get();
    if (!configSnap.exists) {
      configSnap = await _db.collection('config').doc('cr_settings').get();
    }
    final configData = (configSnap.data() as StudentProfileMap?) ?? {};

    return {
      'cr1Email': (configData['cr1Email'] ?? AppConfig.defaultCr1Email)
          .toString()
          .toLowerCase()
          .trim(),
      'cr1RollNo':
          ((configData['cr1RollNo'] ?? AppConfig.defaultCr1RollNo) as num)
              .toInt(),
      'cr2Email': (configData['cr2Email'] ?? AppConfig.defaultCr2Email)
          .toString()
          .toLowerCase()
          .trim(),
      'cr2RollNo':
          ((configData['cr2RollNo'] ?? AppConfig.defaultCr2RollNo) as num)
              .toInt(),
      'codeCr1': AppConfig.defaultCr1Email.toLowerCase().trim(),
      'codeCr2': AppConfig.defaultCr2Email.toLowerCase().trim(),
    };
  }

  /// 3. Unified Google Sign-In for ALL Users (Students, Dept. CRs, and Main CRs)
  Future<GoogleSignInStepResult> signInWithGoogleForBatch({
    String batchId = AppConfig.defaultBatchId,
  }) async {
    try {
      // Safe signOut: never fail login if Play Services has no cached account
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        throw Exception("Google Sign-In cancelled.");
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      if (googleAuth.idToken == null && googleAuth.accessToken == null) {
        throw Exception(
          "Google authentication token was empty. Check internet/Play Services and try again.",
        );
      }

      final OAuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential =
          await _auth.signInWithCredential(credential);
      final User? user = userCredential.user;
      final String? email = user?.email?.toLowerCase().trim();

      if (user == null || email == null || email.isEmpty) {
        await _auth.signOut();
        throw Exception("Could not retrieve email from Google account.");
      }

      final whitelist = await _loadCrWhitelist(batchId);
      final bool isWhitelistedCr1 =
          email == whitelist['cr1Email'] || email == whitelist['codeCr1'];
      final bool isWhitelistedCr2 =
          email == whitelist['cr2Email'] || email == whitelist['codeCr2'];

      // A. Check if this Google UID is already linked to a student in this batch
      final uidSnap = await studentsRef(batchId)
          .where('googleUid', isEqualTo: user.uid)
          .limit(1)
          .get();

      DocumentSnapshot<FirestoreMap>? matchedDoc;
      if (uidSnap.docs.isNotEmpty) {
        matchedDoc = uidSnap.docs.first;
      } else {
        // B. Fallback: check by linked email
        final emailSnap = await studentsRef(batchId)
            .where('googleEmail', isEqualTo: email)
            .limit(1)
            .get();
        if (emailSnap.docs.isNotEmpty) {
          matchedDoc = emailSnap.docs.first;
        }
      }

      // C. If not yet linked, auto-link whitelisted CRs to their configured Roll No
      if (matchedDoc == null && (isWhitelistedCr1 || isWhitelistedCr2)) {
        final int crRollNo = ((isWhitelistedCr1
                ? whitelist['cr1RollNo']
                : whitelist['cr2RollNo']) as num)
            .toInt();
        final crRef = studentsRef(batchId).doc(crRollNo.toString());
        final crSnap = await crRef.get();
        if (crSnap.exists) {
          await crRef.update({
            'googleUid': user.uid,
            'googleEmail': email,
            'isCR': true,
          });
          if (batchId == AppConfig.defaultBatchId) {
            await _db.collection('students').doc(crRollNo.toString()).set({
              'rollNo': crRollNo,
              'googleUid': user.uid,
              'googleEmail': email,
              'isCR': true,
            }, SetOptions(merge: true));
          }
          matchedDoc = await crRef.get();
        }
      }

      // D. First-time student: needs one-time Roll Number + PRN linking
      if (matchedDoc == null || !matchedDoc.exists) {
        return GoogleSignInStepResult(
          firebaseUser: user,
          needsRollClaim: true,
        );
      }

      // E. Already linked user -> sync fields & enter Dashboard
      final StudentProfileMap studentData =
          FirestoreMap.from(matchedDoc.data()!);
      final int rollNo = (studentData['rollNo'] as num?)?.toInt() ??
          int.tryParse(matchedDoc.id) ??
          0;
      studentData['rollNo'] = rollNo;

      final bool isLeader = (studentData['isCR'] == true) ||
          (studentData['isAssistCR'] == true) ||
          isWhitelistedCr1 ||
          isWhitelistedCr2;

      final FirestoreMap syncPatch = {};
      if (studentData['googleUid'] != user.uid) {
        syncPatch['googleUid'] = user.uid;
        studentData['googleUid'] = user.uid;
      }
      if (studentData['googleEmail'] != email) {
        syncPatch['googleEmail'] = email;
        studentData['googleEmail'] = email;
      }
      if ((isWhitelistedCr1 || isWhitelistedCr2) &&
          studentData['isCR'] != true) {
        syncPatch['isCR'] = true;
        studentData['isCR'] = true;
      }
      if (syncPatch.isNotEmpty) {
        await matchedDoc.reference.update(syncPatch);
        if (batchId == AppConfig.defaultBatchId) {
          await _db.collection('students').doc(rollNo.toString()).set(
            {...syncPatch, 'rollNo': rollNo},
            SetOptions(merge: true),
          );
        }
      }

      await saveSession(
        rollNo: rollNo,
        isCrSession: isLeader,
        batchId: batchId,
      );

      return GoogleSignInStepResult(
        firebaseUser: user,
        needsRollClaim: false,
        studentData: studentData,
        isCrSession: isLeader,
      );
    } on PlatformException catch (pe) {
      if (pe.code == '10' ||
          pe.message?.contains('10') == true ||
          pe.toString().contains('code: 10') ||
          pe.toString().contains('DEVELOPER_ERROR')) {
        throw Exception(
          "Google Sign-In Error 10 (DEVELOPER_ERROR): Missing SHA-1 fingerprint in Firebase Console. Add your SHA-1/SHA-256 fingerprint in Firebase Project Settings.",
        );
      }
      throw Exception(
          "Google Sign-In failed (${pe.code}): ${pe.message ?? pe.toString()}");
    }
  }

  /// 4. One-Time Roll Number Claim (Verifies PRN once and binds Google UID)
  Future<StudentProfileMap> claimRollNumberWithGoogle({
    required int rollNo,
    required String enteredPrn,
    required User firebaseUser,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    final String email = (firebaseUser.email ?? '').toLowerCase().trim();
    if (email.isEmpty) {
      throw Exception("Missing Google account email. Please sign in again.");
    }

    // Prevent one Google account from claiming two Roll Numbers in the same batch
    final alreadyLinked = await studentsRef(batchId)
        .where('googleUid', isEqualTo: firebaseUser.uid)
        .limit(1)
        .get();
    if (alreadyLinked.docs.isNotEmpty) {
      final existingRoll =
          (alreadyLinked.docs.first.data()['rollNo'] as num?)?.toInt();
      if (existingRoll != null && existingRoll != rollNo) {
        throw Exception(
          "This Google account is already linked to Roll No $existingRoll.",
        );
      }
    }

    late StudentProfileMap updatedStudentData;

    await _db.runTransaction((transaction) async {
      final studentRef = studentsRef(batchId).doc(rollNo.toString());
      final rootStudentRef = _db.collection('students').doc(rollNo.toString());

      final studentSnap = await transaction.get(studentRef);
      if (!studentSnap.exists) {
        throw Exception("Student Roll No $rollNo not found in selected batch.");
      }

      final data = FirestoreMap.from(studentSnap.data()!);
      final String actualPrn =
          (data['prn'] ?? '').toString().replaceAll(' ', '').toUpperCase();
      final String cleanEnteredPrn =
          enteredPrn.replaceAll(' ', '').toUpperCase();
      final String? existingUid = data['googleUid'] as String?;

      if (existingUid != null &&
          existingUid.isNotEmpty &&
          existingUid != firebaseUser.uid) {
        throw Exception(
          "Roll No $rollNo is already linked to another Google account. Contact your CR if this is a mistake.",
        );
      }

      if (cleanEnteredPrn != actualPrn) {
        throw Exception(
          "Invalid PRN! Enter your exact College PRN to verify Roll No $rollNo.",
        );
      }

      final patch = {
        'rollNo': rollNo,
        'googleUid': firebaseUser.uid,
        'googleEmail': email,
      };

      transaction.update(studentRef, patch);
      if (batchId == AppConfig.defaultBatchId) {
        transaction.set(rootStudentRef, patch, SetOptions(merge: true));
      }

      data['rollNo'] = rollNo;
      data['googleUid'] = firebaseUser.uid;
      data['googleEmail'] = email;
      updatedStudentData = data;
    });

    final bool isLeader = (updatedStudentData['isCR'] == true) ||
        (updatedStudentData['isAssistCR'] == true);

    await saveSession(
      rollNo: rollNo,
      isCrSession: isLeader,
      batchId: batchId,
    );

    return updatedStudentData;
  }

  /// 5. CR Power: Unlink a Student's Google Account (and clean up any legacy device lock)
  Future<void> resetStudentDeviceLock(
    int rollNo, {
    String batchId = AppConfig.defaultBatchId,
  }) async {
    final studentRef = studentsRef(batchId).doc(rollNo.toString());
    final rootStudentRef = _db.collection('students').doc(rollNo.toString());

    DocumentSnapshot studentSnap = await studentRef.get();
    if (!studentSnap.exists && batchId == AppConfig.defaultBatchId) {
      studentSnap = await rootStudentRef.get();
    }
    if (!studentSnap.exists) return;

    final data = studentSnap.data() as FirestoreMap;
    final String? oldDeviceId = data['boundDeviceId'] as String?;

    final clearPatch = {
      'rollNo': rollNo,
      'boundDeviceId': null,
      'googleUid': null,
      'googleEmail': null,
    };

    final WriteBatch batch = _db.batch();
    batch.update(studentRef, clearPatch);
    if (batchId == AppConfig.defaultBatchId) {
      batch.set(rootStudentRef, clearPatch, SetOptions(merge: true));
    }

    if (oldDeviceId != null && oldDeviceId.isNotEmpty) {
      final deviceRef = _db.collection('bound_devices').doc(oldDeviceId);
      batch.delete(deviceRef);
    }

    await batch.commit();
  }

  /// 6. CR Power: In-App Student Roster Management — Add Student
  Future<void> addStudent({
    required String batchId,
    required int rollNo,
    required String fullName,
    required String shortName,
    required String prn,
  }) async {
    if (rollNo <= 0) {
      throw Exception("Roll Number must be greater than 0.");
    }
    if (fullName.trim().isEmpty || shortName.trim().isEmpty) {
      throw Exception("Student full name and short name cannot be empty.");
    }
    if (prn.trim().length < 5) {
      throw Exception(
          "PRN must be at least 5 characters (standard 10 digits).");
    }

    final sRef = studentsRef(batchId).doc(rollNo.toString());
    final existingSnap = await sRef.get();
    if (existingSnap.exists) {
      throw Exception(
          "Student with Roll No $rollNo already exists in this batch.");
    }

    final student = StudentModel(
      rollNo: rollNo,
      prn: prn.trim(),
      fullName: fullName.trim().toUpperCase(),
      shortName: shortName.trim(),
      isCR: false,
      isAssistCR: false,
      totalLecturesHeld: 0,
      lecturesAttended: 0,
      theoryHeld: 0,
      theoryAttended: 0,
      practicalHeld: 0,
      practicalAttended: 0,
      batchId: batchId,
    );

    final WriteBatch batch = _db.batch();
    batch.set(sRef, student.toMap());

    if (batchId == AppConfig.defaultBatchId) {
      final rootRef = _db.collection('students').doc(rollNo.toString());
      batch.set(rootRef, student.toMap(), SetOptions(merge: true));
    }

    await batch.commit();
  }

  /// 7. CR Power: In-App Student Roster Management — Remove Student
  Future<void> removeStudent({
    required String batchId,
    required int rollNo,
  }) async {
    final sRef = studentsRef(batchId).doc(rollNo.toString());
    final rootRef = _db.collection('students').doc(rollNo.toString());

    DocumentSnapshot sSnap = await sRef.get();
    if (!sSnap.exists && batchId == AppConfig.defaultBatchId) {
      sSnap = await rootRef.get();
    }
    if (!sSnap.exists) {
      throw Exception("Student Roll No $rollNo not found.");
    }

    final data = sSnap.data() as FirestoreMap;
    final String? boundDeviceId = data['boundDeviceId'] as String?;

    final WriteBatch batch = _db.batch();
    batch.delete(sRef);

    if (batchId == AppConfig.defaultBatchId) {
      batch.delete(rootRef);
    }

    if (boundDeviceId != null && boundDeviceId.isNotEmpty) {
      final deviceRef = _db.collection('bound_devices').doc(boundDeviceId);
      batch.delete(deviceRef);
    }

    await batch.commit();
  }

  /// 8. CR Power: Dynamic Leadership Configuration (CR 1/2 + Dept. CR 1/2)
  Future<void> updateCrLeadershipSettings({
    required String batchId,
    required String newCr1Email,
    required int newCr1RollNo,
    required String newCr2Email,
    required int newCr2RollNo,
    required int newAssistCr1RollNo,
    required int newAssistCr2RollNo,
  }) async {
    final WriteBatch batch = _db.batch();

    final FirestoreMap settingsData = {
      'cr1Email': newCr1Email.toLowerCase().trim(),
      'cr1RollNo': newCr1RollNo,
      'cr2Email': newCr2Email.toLowerCase().trim(),
      'cr2RollNo': newCr2RollNo,
      'assistCr1RollNo': newAssistCr1RollNo,
      'assistCr2RollNo': newAssistCr2RollNo,
    };

    batch.set(configRef(batchId), settingsData, SetOptions(merge: true));
    if (batchId == AppConfig.defaultBatchId) {
      batch.set(
        _db.collection('config').doc('cr_settings'),
        settingsData,
        SetOptions(merge: true),
      );
    }

    final allStudents = await studentsRef(batchId).get();
    for (final doc in allStudents.docs) {
      final int rNo =
          (doc.data()['rollNo'] as num?)?.toInt() ?? int.tryParse(doc.id) ?? 0;
      if (rNo <= 0) continue;

      final bool isCr = (rNo == newCr1RollNo || rNo == newCr2RollNo);
      final bool isAssistCr =
          (rNo == newAssistCr1RollNo || rNo == newAssistCr2RollNo);
      batch.update(doc.reference, {
        'isCR': isCr,
        'isAssistCR': isAssistCr,
      });

      if (batchId == AppConfig.defaultBatchId) {
        final rootDocRef = _db.collection('students').doc(rNo.toString());
        batch.set(
          rootDocRef,
          {
            'rollNo': rNo,
            'isCR': isCr,
            'isAssistCR': isAssistCr,
          },
          SetOptions(merge: true),
        );
      }
    }

    await batch.commit();
  }

  /// Backward-compatible alias for updateCrSettings
  Future<void> updateCrSettings({
    required String newCr1Email,
    required int newCr1RollNo,
    required String newCr2Email,
    required int newCr2RollNo,
    int? newAssistCr1RollNo,
    int? newAssistCr2RollNo,
    String batchId = AppConfig.defaultBatchId,
  }) async {
    await updateCrLeadershipSettings(
      batchId: batchId,
      newCr1Email: newCr1Email,
      newCr1RollNo: newCr1RollNo,
      newCr2Email: newCr2Email,
      newCr2RollNo: newCr2RollNo,
      newAssistCr1RollNo:
          newAssistCr1RollNo ?? AppConfig.defaultAssistCr1RollNo,
      newAssistCr2RollNo:
          newAssistCr2RollNo ?? AppConfig.defaultAssistCr2RollNo,
    );
  }

  /// 9. Sign Out
  Future<void> logout() async {
    try {
      await clearSession();
      await _googleSignIn.signOut();
      await _auth.signOut();
    } catch (_) {}
  }
}
