class StudentModel {
  final int rollNo;
  final String prn;
  final String fullName;
  final String shortName;
  final bool isCR;
  final bool isAssistCR;
  final String? googleUid;
  final String? googleEmail;
  final String? boundDeviceId;
  final int totalLecturesHeld;
  final int lecturesAttended;
  final int theoryHeld;
  final int theoryAttended;
  final int practicalHeld;
  final int practicalAttended;
  final String? batchId;

  const StudentModel({
    required this.rollNo,
    required this.prn,
    required this.fullName,
    required this.shortName,
    this.isCR = false,
    this.isAssistCR = false,
    this.googleUid,
    this.googleEmail,
    this.boundDeviceId,
    this.totalLecturesHeld = 0,
    this.lecturesAttended = 0,
    this.theoryHeld = 0,
    this.theoryAttended = 0,
    this.practicalHeld = 0,
    this.practicalAttended = 0,
    this.batchId,
  });

  bool get isAccountClaimed =>
      googleUid != null && googleUid!.trim().isNotEmpty;

  double get overallPercentage => totalLecturesHeld == 0
      ? 100.0
      : (lecturesAttended / totalLecturesHeld) * 100.0;

  double get theoryPercentage =>
      theoryHeld == 0 ? 100.0 : (theoryAttended / theoryHeld) * 100.0;

  double get practicalPercentage =>
      practicalHeld == 0 ? 100.0 : (practicalAttended / practicalHeld) * 100.0;

  int get missedLectures =>
      (totalLecturesHeld - lecturesAttended).clamp(0, 999999);

  Map<String, dynamic> toMap() {
    return {
      'rollNo': rollNo,
      'prn': prn,
      'fullName': fullName,
      'shortName': shortName,
      'isCR': isCR,
      'isAssistCR': isAssistCR,
      'googleUid': googleUid,
      'googleEmail': googleEmail,
      'boundDeviceId': boundDeviceId,
      'totalLecturesHeld': totalLecturesHeld,
      'lecturesAttended': lecturesAttended,
      'theoryHeld': theoryHeld,
      'theoryAttended': theoryAttended,
      'practicalHeld': practicalHeld,
      'practicalAttended': practicalAttended,
      if (batchId != null) 'batchId': batchId,
    };
  }

  factory StudentModel.fromMap(Map<String, dynamic> map, [String? id]) {
    final int roll =
        (map['rollNo'] ?? (id != null ? int.tryParse(id) : null) ?? 0) as int;
    return StudentModel(
      rollNo: roll,
      prn: (map['prn'] ?? '').toString(),
      fullName: (map['fullName'] ?? '').toString(),
      shortName: (map['shortName'] ?? '').toString(),
      isCR: (map['isCR'] ?? false) as bool,
      isAssistCR: (map['isAssistCR'] ?? false) as bool,
      googleUid: map['googleUid'] as String?,
      googleEmail: map['googleEmail'] as String?,
      boundDeviceId: map['boundDeviceId'] as String?,
      totalLecturesHeld: (map['totalLecturesHeld'] ?? 0) as int,
      lecturesAttended: (map['lecturesAttended'] ?? 0) as int,
      theoryHeld: (map['theoryHeld'] ?? 0) as int,
      theoryAttended: (map['theoryAttended'] ?? 0) as int,
      practicalHeld: (map['practicalHeld'] ?? 0) as int,
      practicalAttended: (map['practicalAttended'] ?? 0) as int,
      batchId: map['batchId'] as String?,
    );
  }

  StudentModel copyWith({
    int? rollNo,
    String? prn,
    String? fullName,
    String? shortName,
    bool? isCR,
    bool? isAssistCR,
    String? googleUid,
    String? googleEmail,
    String? boundDeviceId,
    int? totalLecturesHeld,
    int? lecturesAttended,
    int? theoryHeld,
    int? theoryAttended,
    int? practicalHeld,
    int? practicalAttended,
    String? batchId,
  }) {
    return StudentModel(
      rollNo: rollNo ?? this.rollNo,
      prn: prn ?? this.prn,
      fullName: fullName ?? this.fullName,
      shortName: shortName ?? this.shortName,
      isCR: isCR ?? this.isCR,
      isAssistCR: isAssistCR ?? this.isAssistCR,
      googleUid: googleUid ?? this.googleUid,
      googleEmail: googleEmail ?? this.googleEmail,
      boundDeviceId: boundDeviceId ?? this.boundDeviceId,
      totalLecturesHeld: totalLecturesHeld ?? this.totalLecturesHeld,
      lecturesAttended: lecturesAttended ?? this.lecturesAttended,
      theoryHeld: theoryHeld ?? this.theoryHeld,
      theoryAttended: theoryAttended ?? this.theoryAttended,
      practicalHeld: practicalHeld ?? this.practicalHeld,
      practicalAttended: practicalAttended ?? this.practicalAttended,
      batchId: batchId ?? this.batchId,
    );
  }
}
