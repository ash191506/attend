import 'package:flutter_test/flutter_test.dart';
import 'package:gcop_pharmd_attendance/models/student_model.dart';
import 'package:gcop_pharmd_attendance/models/poll_model.dart';
import 'package:gcop_pharmd_attendance/models/batch_model.dart';
import 'package:gcop_pharmd_attendance/config/app_config.dart';

void main() {
  group('StudentModel Tests', () {
    test('StudentModel defaults and percentage calculations', () {
      const student = StudentModel(
        rollNo: 27,
        prn: "2026305027",
        fullName: "PAWAR YASH ABHIMANYU",
        shortName: "Yash Pawar",
        isCR: true,
        isAssistCR: false,
        totalLecturesHeld: 20,
        lecturesAttended: 18,
        theoryHeld: 15,
        theoryAttended: 14,
        practicalHeld: 5,
        practicalAttended: 4,
      );

      expect(student.overallPercentage, equals(90.0));
      expect(student.theoryPercentage, closeTo(93.33, 0.01));
      expect(student.practicalPercentage, equals(80.0));
      expect(student.missedLectures, equals(2));
      expect(student.isCR, isTrue);
      expect(student.isAssistCR, isFalse);
    });

    test('StudentModel zero lectures defaults to 100%', () {
      const student = StudentModel(
        rollNo: 1,
        prn: "2026305001",
        fullName: "AKHADE SHRUTI DNYANESHWAR",
        shortName: "Shruti Akhade",
      );

      expect(student.overallPercentage, equals(100.0));
      expect(student.theoryPercentage, equals(100.0));
      expect(student.practicalPercentage, equals(100.0));
      expect(student.missedLectures, equals(0));
    });

    test('StudentModel serialization toMap and fromMap', () {
      const student = StudentModel(
        rollNo: 5,
        prn: "2026305005",
        fullName: "BISWAS SHATAKSHI",
        shortName: "Shatakshi Biswas",
        isCR: false,
        isAssistCR: true,
        theoryHeld: 10,
        theoryAttended: 9,
        practicalHeld: 4,
        practicalAttended: 3,
        totalLecturesHeld: 14,
        lecturesAttended: 12,
        batchId: AppConfig.defaultBatchId,
      );

      final map = student.toMap();
      expect(map['rollNo'], equals(5));
      expect(map['isAssistCR'], isTrue);
      expect(map['theoryAttended'], equals(9));
      expect(map['practicalAttended'], equals(3));

      final restored = StudentModel.fromMap(map, '5');
      expect(restored.rollNo, equals(5));
      expect(restored.fullName, equals("BISWAS SHATAKSHI"));
      expect(restored.isAssistCR, isTrue);
      expect(restored.isCR, isFalse);
      expect(restored.theoryHeld, equals(10));
      expect(restored.practicalHeld, equals(4));
      expect(restored.batchId, equals(AppConfig.defaultBatchId));
    });
  });

  group('PollModel Tests', () {
    test('PollModel defaults and lectureType Theory vs Practical', () {
      final now = DateTime.now();
      final poll = PollModel(
        pollId: "poll_123",
        lectureName: "HAP",
        lectureType: "Practical",
        mode: "auto_poll",
        isActive: true,
        isFinalized: false,
        geofenceEnabled: true,
        hostCrRollNo: 27,
        hostCrName: "Yash Pawar",
        createdAt: now,
        expiresAt: now.add(const Duration(minutes: 5)),
        durationSeconds: 300,
        attendanceMap: {"1": true, "2": false, "3": true, "4": true},
        usedDeviceIds: ["device_1"],
        batchId: AppConfig.defaultBatchId,
      );

      expect(poll.isPractical, isTrue);
      expect(poll.isTheory, isFalse);
      expect(poll.presentCount, equals(3));
      expect(poll.totalCount, equals(4));
      expect(poll.absentCount, equals(1));
    });

    test('PollModel default lectureType is Theory', () {
      final now = DateTime.now();
      final poll = PollModel(
        pollId: "poll_456",
        lectureName: "Pharmaceutics",
        mode: "manual_roll_call",
        isActive: false,
        isFinalized: true,
        geofenceEnabled: false,
        hostCrRollNo: 32,
        hostCrName: "Samiksha Zunjare",
        createdAt: now,
        expiresAt: now,
        durationSeconds: 0,
        attendanceMap: {"1": true, "2": true},
        usedDeviceIds: [],
      );

      expect(poll.isTheory, isTrue);
      expect(poll.lectureType, equals("Theory"));
      expect(poll.presentCount, equals(2));
      expect(poll.absentCount, equals(0));
    });
  });

  group('BatchModel Tests', () {
    test('BatchModel serialization and defaults', () {
      final now = DateTime.now();
      final batch = BatchModel(
        id: "pharmd_fy_2026",
        name: "First Year Pharm D",
        createdAt: now,
      );

      final map = batch.toMap();
      expect(map['id'], equals("pharmd_fy_2026"));
      expect(map['name'], equals("First Year Pharm D"));

      final restored = BatchModel.fromMap(map, "pharmd_fy_2026");
      expect(restored.id, equals("pharmd_fy_2026"));
      expect(restored.name, equals("First Year Pharm D"));
    });
  });
}
