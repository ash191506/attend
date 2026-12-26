import 'package:cloud_firestore/cloud_firestore.dart';

class BatchModel {
  final String id;
  final String name;
  final DateTime createdAt;

  const BatchModel({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory BatchModel.fromMap(Map<String, dynamic> map, String id) {
    DateTime date;
    if (map['createdAt'] is Timestamp) {
      date = (map['createdAt'] as Timestamp).toDate();
    } else {
      date = DateTime.now();
    }
    return BatchModel(
      id: id,
      name: (map['name'] ?? id).toString(),
      createdAt: date,
    );
  }
}
