import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../config/app_config.dart';

typedef StudentProfileMap = Map<String, dynamic>;

class AuthDeviceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  /// 1. Auto-Seed the 32 Students & Default CR/Geofence Config on First Launch
  Future<void> ensureInitialSeedData() async {
    final configRef = _db.collection('config').doc('cr_settings');
    final configSnap = await configRef.get();
    if (!configSnap.exists) {
      await configRef.set({
        'cr1Email': AppConfig.defaultCr1Email.toLowerCase(),
        'cr1RollNo': AppConfig.defaultCr1RollNo,
        'cr2Email': AppConfig.defaultCr2Email.toLowerCase(),
        'cr2RollNo': AppConfig.defaultCr2RollNo,
        'collegeLat': AppConfig.defaultCollegeLat,
        'collegeLng': AppConfig.defaultCollegeLng,
        'geofenceRadiusMeters': AppConfig.defaultGeofenceRadiusMeters,
      });
    }

    final studentsSnap = await _db.collection('students').limit(1).get();
    if (studentsSnap.docs.isEmpty) {
      final WriteBatch batch = _db.batch();
      for (final student in AppConfig.initialRoster) {
        final docRef =
            _db.collection('students').doc(student.rollNo.toString());
        batch.set(docRef, student.toMap());
      }
      await batch.commit();
    }
  }

  /// 2. Get Persistent Hardware Device ID
  Future<String> getHardwareDeviceId() async {
    if (kIsWeb) return 'web_browser_device';
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      return androidInfo.id;
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfo.iosInfo;
      return iosInfo.identifierForVendor ?? 'unknown_ios_device';
    } else if (Platform.isWindows) {
      final winInfo = await deviceInfo.windowsInfo;
      return winInfo.deviceId;
    }
    return 'unsupported_platform_device';
  }

  /// 3. Verify & Bind Hardware Device to Roll No (Strict 1-Account-Per-Device Lock)
  Future<void> verifyAndBindDevice(int rollNo) async {
    final String currentDeviceId = await getHardwareDeviceId();

    await _db.runTransaction((transaction) async {
      final studentRef = _db.collection('students').doc(rollNo.toString());
      final deviceRef = _db.collection('bound_devices').doc(currentDeviceId);

      final studentSnap = await transaction.get(studentRef);
      final deviceSnap = await transaction.get(deviceRef);

      if (!studentSnap.exists) {
        throw Exception("Student Roll No $rollNo not found in database.");
      }

      final StudentProfileMap studentData = studentSnap.data()!;
      final String? studentBoundDevice =
          studentData['boundDeviceId'] as String?;

      // RULE 2: Check if this phone is already bound to ANOTHER student's Roll No
      if (deviceSnap.exists) {
        final int boundRollNo = deviceSnap.data()!['rollNo'] as int;
        if (boundRollNo != rollNo) {
          throw Exception(
            "This device is already registered to another student (Roll No $boundRollNo). Proxy login is blocked.",
          );
        }
      }

      // RULE 3: Check if this student's account is already locked to a DIFFERENT phone
      if (studentBoundDevice != null &&
          studentBoundDevice.isNotEmpty &&
          studentBoundDevice != currentDeviceId) {
        throw Exception(
          "Account locked to your primary device. Contact CR Yash or Samiksha if you changed your phone.",
        );
      }

      // RULE 1: First login (or after CR reset) -> Bind student & device
      if (studentBoundDevice == null || studentBoundDevice.isEmpty) {
        transaction.update(studentRef, {'boundDeviceId': currentDeviceId});
        transaction.set(deviceRef, {
          'rollNo': rollNo,
          'boundAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  /// 4. Student Login (Roll No + 10-digit College PRN)
  Future<StudentProfileMap> loginStudentWithPrn({
    required int rollNo,
    required String enteredPrn,
  }) async {
    final docSnap =
        await _db.collection('students').doc(rollNo.toString()).get();
    if (!docSnap.exists) {
      throw Exception("Student record not found.");
    }

    final StudentProfileMap data = docSnap.data()!;
    final String actualPrn = (data['prn'] ?? '').toString().trim();

    if (enteredPrn.trim() != actualPrn) {
      throw Exception(
        "Invalid PRN! Please enter your exact 10-digit College PRN.",
      );
    }

    await verifyAndBindDevice(rollNo);
    return data;
  }

  /// 5. CR Login via Google Sign-In (Strict 2-Email Whitelist Check)
  Future<StudentProfileMap> loginCrWithGoogle() async {
    await _googleSignIn.signOut();
    final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
    if (googleUser == null) {
      throw Exception("Google Sign-In cancelled.");
    }

    final GoogleSignInAuthentication googleAuth =
        await googleUser.authentication;
    final OAuthCredential credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    final UserCredential userCredential =
        await _auth.signInWithCredential(credential);
    final String? email = userCredential.user?.email?.toLowerCase().trim();

    if (email == null) {
      await _auth.signOut();
      throw Exception("Could not retrieve email from Google account.");
    }

    final configSnap = await _db.collection('config').doc('cr_settings').get();
    final StudentProfileMap configData = configSnap.data() ?? {};

    final String cr1Email =
        (configData['cr1Email'] ?? AppConfig.defaultCr1Email)
            .toString()
            .toLowerCase()
            .trim();
    final int cr1RollNo =
        (configData['cr1RollNo'] ?? AppConfig.defaultCr1RollNo) as int;

    final String cr2Email =
        (configData['cr2Email'] ?? AppConfig.defaultCr2Email)
            .toString()
            .toLowerCase()
            .trim();
    final int cr2RollNo =
        (configData['cr2RollNo'] ?? AppConfig.defaultCr2RollNo) as int;

    int? matchedRollNo;
    if (email == cr1Email) {
      matchedRollNo = cr1RollNo;
    } else if (email == cr2Email) {
      matchedRollNo = cr2RollNo;
    }

    if (matchedRollNo == null) {
      await _googleSignIn.signOut();
      await _auth.signOut();
      throw Exception(
        "Access Denied: Only the 2 authorized Class Representatives can log in via Google.",
      );
    }

    await verifyAndBindDevice(matchedRollNo);

    final studentSnap =
        await _db.collection('students').doc(matchedRollNo.toString()).get();
    final StudentProfileMap studentData = studentSnap.data()!;
    studentData['isCR'] = true;
    return studentData;
  }

  /// 6. CR Power: Reset a Student's Bound Device ID (if they bought a new phone)
  Future<void> resetStudentDeviceLock(int rollNo) async {
    final studentRef = _db.collection('students').doc(rollNo.toString());
    final studentSnap = await studentRef.get();
    if (!studentSnap.exists) return;

    final String? oldDeviceId = studentSnap.data()?['boundDeviceId'] as String?;

    final WriteBatch batch = _db.batch();
    batch.update(studentRef, {'boundDeviceId': null});

    if (oldDeviceId != null && oldDeviceId.isNotEmpty) {
      final deviceRef = _db.collection('bound_devices').doc(oldDeviceId);
      batch.delete(deviceRef);
    }

    await batch.commit();
  }

  /// 7. CR Power: Update the 2 Whitelisted CR Emails & Roll Numbers
  Future<void> updateCrSettings({
    required String newCr1Email,
    required int newCr1RollNo,
    required String newCr2Email,
    required int newCr2RollNo,
  }) async {
    final WriteBatch batch = _db.batch();

    final configRef = _db.collection('config').doc('cr_settings');
    batch.set(
      configRef,
      {
        'cr1Email': newCr1Email.toLowerCase().trim(),
        'cr1RollNo': newCr1RollNo,
        'cr2Email': newCr2Email.toLowerCase().trim(),
        'cr2RollNo': newCr2RollNo,
      },
      SetOptions(merge: true),
    );

    final allStudents = await _db.collection('students').get();
    for (final doc in allStudents.docs) {
      final int rNo = doc.data()['rollNo'] as int;
      final bool shouldBeCr = (rNo == newCr1RollNo || rNo == newCr2RollNo);
      batch.update(doc.reference, {'isCR': shouldBeCr});
    }

    await batch.commit();
  }

  /// 8. Sign Out
  Future<void> logout() async {
    try {
      await _googleSignIn.signOut();
      await _auth.signOut();
    } catch (_) {}
  }
}
