class StudentSeedModel {
  final int rollNo;
  final String prn;
  final String fullName;
  final String shortName;
  final bool isCR;
  final bool isAssistCR;

  const StudentSeedModel({
    required this.rollNo,
    required this.prn,
    required this.fullName,
    required this.shortName,
    this.isCR = false,
    this.isAssistCR = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'rollNo': rollNo,
      'prn': prn,
      'fullName': fullName,
      'shortName': shortName,
      'isCR': isCR,
      'isAssistCR': isAssistCR,
      'lecturesAttended': 0,
      'totalLecturesHeld': 0,
      'theoryAttended': 0,
      'theoryHeld': 0,
      'practicalAttended': 0,
      'practicalHeld': 0,
      'boundDeviceId': null,
    };
  }
}

class AppConfig {
  // App Branding
  static const String appTitle = "Attend";
  static const String appSubtitle = "First Year Pharm D • GCOP";

  // Batch & Multi-Class Configuration
  static const String defaultBatchId = 'pharmd_fy_2026';
  static const String defaultBatchName = "First Year Pharm D";

  // College Details
  static const String collegeName =
      "GOVT. COLLEGE OF PHARMACY, CHH. SAMBHAJINAGAR";
  static const String batchTitle = "First Year Pharm D (A.Y. 2026-27)";

  // Default CR Whitelist Configuration (Also synced & editable in Firestore config/cr_settings)
  static const String defaultCr1Email = "yashpawar0419@gmail.com";
  static const int defaultCr1RollNo = 27; // PAWAR YASH ABHIMANYU

  static const String defaultCr2Email = "Samikshazunjare1@gmail.com";
  static const int defaultCr2RollNo = 32; // ZUNJARE SAMIKSHA DATTRAO

  // Default Dept. CRs Configuration
  static const int defaultAssistCr1RollNo = 1;
  static const int defaultAssistCr2RollNo = 2;

  // Hardcoded Geofence Coordinates & Radius for Govt College of Pharmacy, Chhatrapati Sambhajinagar
  static const double collegeLat = 19.862188;
  static const double collegeLng = 75.321063;
  static const double defaultCollegeLat = 19.862188;
  static const double defaultCollegeLng = 75.321063;
  static const double defaultGeofenceRadiusMeters = 250.0;

  // Quick-select Subjects for 1st Year Pharm D
  static const List<String> pharmDSubjects = [
    'HAP',
    'Pharmaceutics',
    'Medicinal Biochemistry',
    'Pharm. Inorganic Chem',
    'Remedial Math/Bio',
    'Lab',
  ];

  // Exact 32-Student Roster for First Year Pharm D (2026-27)
  static const List<StudentSeedModel> initialRoster = [
    StudentSeedModel(
      rollNo: 1,
      prn: "2026305001",
      fullName: "AKHADE SHRUTI DNYANESHWAR",
      shortName: "Shruti Akhade",
    ),
    StudentSeedModel(
      rollNo: 2,
      prn: "2026305002",
      fullName: "BARVE YOGITA SANTOSH",
      shortName: "Yogita Barve",
    ),
    StudentSeedModel(
      rollNo: 3,
      prn: "2026305003",
      fullName: "BHOSLE TEJAS CHANDRAKANT",
      shortName: "Tejas Bhosle",
    ),
    StudentSeedModel(
      rollNo: 4,
      prn: "2026305004",
      fullName: "BHOYAR RUTUJA BHAURAO",
      shortName: "Rutuja Bhoyar",
    ),
    StudentSeedModel(
      rollNo: 5,
      prn: "2026305005",
      fullName: "BISWAS SHATAKSHI",
      shortName: "Shatakshi Biswas",
    ),
    StudentSeedModel(
      rollNo: 6,
      prn: "2026305006",
      fullName: "BORULKAR SIDDHI UDHAV",
      shortName: "Siddhi Borulkar",
    ),
    StudentSeedModel(
      rollNo: 7,
      prn: "2026305007",
      fullName: "CHAUDHARI VANSHITA SACHIN",
      shortName: "Vanshita Chaudhari",
    ),
    StudentSeedModel(
      rollNo: 8,
      prn: "2026305008",
      fullName: "CHINTAMANI SHWETA SHASHIKANT",
      shortName: "Shweta Chintamani",
    ),
    StudentSeedModel(
      rollNo: 9,
      prn: "2026305009",
      fullName: "DAYAMA VARAD MUNNALAL",
      shortName: "Varad Dayama",
    ),
    StudentSeedModel(
      rollNo: 10,
      prn: "2026305010",
      fullName: "FARIHA KULSUM MOHAMMAD RASHEDUDDIN",
      shortName: "Fariha Kulsum",
    ),
    StudentSeedModel(
      rollNo: 11,
      prn: "2026305011",
      fullName: "GUNDECHA DARSHAN MAHAVIR",
      shortName: "Darshan Gundecha",
    ),
    StudentSeedModel(
      rollNo: 12,
      prn: "2026305012",
      fullName: "INGLE BODHIRAJ BHIMRAO",
      shortName: "Bodhiraj Ingle",
    ),
    StudentSeedModel(
      rollNo: 13,
      prn: "2026305013",
      fullName: "JADHAV YASH VIJAY",
      shortName: "Yash Jadhav",
    ),
    StudentSeedModel(
      rollNo: 14,
      prn: "2026305014",
      fullName: "JADHAVARVIND SANTOSH",
      shortName: "Arvind Jadhav",
    ),
    StudentSeedModel(
      rollNo: 15,
      prn: "2026305015",
      fullName: "JADVA KAVERI MADHUKAR",
      shortName: "Kaveri Jadva",
    ),
    StudentSeedModel(
      rollNo: 16,
      prn: "2026305016",
      fullName: "KATKAR RUSHALI DNYANESHWAR",
      shortName: "Rushali Katkar",
    ),
    StudentSeedModel(
      rollNo: 17,
      prn: "2026305017",
      fullName: "KULKARNI DURGA PRATAPRAO",
      shortName: "Durga Kulkarni",
    ),
    StudentSeedModel(
      rollNo: 18,
      prn: "2026305018",
      fullName: "MADAVI HARSHITA RAVINDRA",
      shortName: "Harshita Madavi",
    ),
    StudentSeedModel(
      rollNo: 19,
      prn: "2026305019",
      fullName: "MAINDAD VAISHNVI GOVIND",
      shortName: "Vaishnvi Maindad",
    ),
    StudentSeedModel(
      rollNo: 20,
      prn: "2026305020",
      fullName: "MESHRAM HIMANSHU YOGIRAJ",
      shortName: "Himanshu Meshram",
    ),
    StudentSeedModel(
      rollNo: 21,
      prn: "2026305021",
      fullName: "MUBASHIRA AMREEN",
      shortName: "Mubashira Amreen",
    ),
    StudentSeedModel(
      rollNo: 22,
      prn: "2026305022",
      fullName: "NATKAR TRUPTI APPASAHEB",
      shortName: "Trupti Natkar",
    ),
    StudentSeedModel(
      rollNo: 23,
      prn: "2026305023",
      fullName: "NAVARKALE KAVYA NARENDRA",
      shortName: "Kavya Navarkale",
    ),
    StudentSeedModel(
      rollNo: 24,
      prn: "2026305024",
      fullName: "NEVE SHUBHRA JITENDRA",
      shortName: "Shubhra Neve",
    ),
    StudentSeedModel(
      rollNo: 25,
      prn: "2026305025",
      fullName: "PADUL GAURAV PRAKASH",
      shortName: "Gaurav Padul",
    ),
    StudentSeedModel(
      rollNo: 26,
      prn: "2026305026",
      fullName: "PAWAR KOMAL SANTOSH",
      shortName: "Komal Pawar",
    ),
    StudentSeedModel(
      rollNo: 27,
      prn: "2026305027",
      fullName: "PAWAR YASH ABHIMANYU",
      shortName: "Yash Pawar",
      isCR: true,
    ),
    StudentSeedModel(
      rollNo: 28,
      prn: "2026305028",
      fullName: "SHIMPLE MAHESH ARJUN",
      shortName: "Mahesh Shimple",
    ),
    StudentSeedModel(
      rollNo: 29,
      prn: "2026305029",
      fullName: "TIKAIT SHREYAS RAJKUMAR",
      shortName: "Shreyas Tikait",
    ),
    StudentSeedModel(
      rollNo: 30,
      prn: "2026305030",
      fullName: "UMMEHANI KUTUBUDDIN JAMADAR",
      shortName: "Ummehani Jamadar",
    ),
    StudentSeedModel(
      rollNo: 31,
      prn: "2026305031",
      fullName: "WAGHMARE GAYATRI GOPALRAO",
      shortName: "Gayatri Waghmare",
    ),
    StudentSeedModel(
      rollNo: 32,
      prn: "2026305032",
      fullName: "ZUNJARE SAMIKSHA DATTRAO",
      shortName: "Samiksha Zunjare",
      isCR: true,
    ),
  ];
}
