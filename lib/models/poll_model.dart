import 'package:cloud_firestore/cloud_firestore.dart';

class PollModel {
  final String pollId;
  final String lectureName;
  final String lectureType; // 'Theory' or 'Practical'
  final String mode; // 'auto_poll' or 'manual_roll_call'
  final bool isActive;
  final bool isFinalized;
  final bool geofenceEnabled;
  final int hostCrRollNo;
  final String hostCrName;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? finalizedAt;
  final int durationSeconds;
  final Map<String, bool> attendanceMap;
  final List<String> usedDeviceIds;
  final String? batchId;

  const PollModel({
    required this.pollId,
    required this.lectureName,
    this.lectureType = 'Theory',
    required this.mode,
    required this.isActive,
    required this.isFinalized,
    required this.geofenceEnabled,
    required this.hostCrRollNo,
    required this.hostCrName,
    required this.createdAt,
    required this.expiresAt,
    this.finalizedAt,
    required this.durationSeconds,
    required this.attendanceMap,
    required this.usedDeviceIds,
    this.batchId,
  });

  bool get isTheory => lectureType == 'Theory';
  bool get isPractical => lectureType == 'Practical';

  int get presentCount => attendanceMap.values.where((v) => v == true).length;
  int get totalCount => attendanceMap.length;
  int get absentCount => (totalCount - presentCount).clamp(0, 999999);

  Map<String, dynamic> toMap() {
    return {
      'pollId': pollId,
      'lectureName': lectureName,
      'lectureType': lectureType,
      'mode': mode,
      'isActive': isActive,
      'isFinalized': isFinalized,
      'geofenceEnabled': geofenceEnabled,
      'hostCrRollNo': hostCrRollNo,
      'hostCrName': hostCrName,
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
      if (finalizedAt != null) 'finalizedAt': Timestamp.fromDate(finalizedAt!),
      'durationSeconds': durationSeconds,
      'attendanceMap': attendanceMap,
      'usedDeviceIds': usedDeviceIds,
      if (batchId != null) 'batchId': batchId,
    };
  }

  factory PollModel.fromMap(Map<String, dynamic> map, String id) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is DateTime) return val;
      return DateTime.now();
    }

    final rawMap = map['attendanceMap'] as Map<String, dynamic>? ?? {};
    final attendance = rawMap.map((k, v) => MapEntry(k, v == true));

    final rawDevices = map['usedDeviceIds'] as List<dynamic>? ?? [];
    final devices = rawDevices.map((e) => e.toString()).toList();

    return PollModel(
      pollId: id,
      lectureName: (map['lectureName'] ?? 'Lecture').toString(),
      lectureType: (map['lectureType'] ?? 'Theory').toString(),
      mode: (map['mode'] ?? 'auto_poll').toString(),
      isActive: (map['isActive'] ?? false) as bool,
      isFinalized: (map['isFinalized'] ?? false) as bool,
      geofenceEnabled: (map['geofenceEnabled'] ?? true) as bool,
      hostCrRollNo: (map['hostCrRollNo'] ?? 0) as int,
      hostCrName: (map['hostCrName'] ?? '').toString(),
      createdAt: parseDate(map['createdAt']),
      expiresAt: parseDate(map['expiresAt']),
      finalizedAt: map['finalizedAt'] != null ? parseDate(map['finalizedAt']) : null,
      durationSeconds: (map['durationSeconds'] ?? 0) as int,
      attendanceMap: attendance,
      usedDeviceIds: devices,
      batchId: map['batchId'] as String?,
    );
  }
}
