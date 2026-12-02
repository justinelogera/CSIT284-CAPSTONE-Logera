import 'package:cloud_firestore/cloud_firestore.dart';

import 'database.dart';

class Loan {
  static final collection = db.collection('loans');

  final String id;
  final String bookId;
  final String title;
  final String studentId;
  final DateTime borrowedAt;
  final DateTime dueDate;
  final DateTime? returnedAt;

  const Loan({
    required this.id,
    required this.bookId,
    required this.title,
    required this.studentId,
    required this.borrowedAt,
    required this.dueDate,
    this.returnedAt,
  });

  factory Loan.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return Loan(
      id: doc.id,
      bookId: d['bookId'] as String,
      title: d['title'] as String,
      studentId: d['studentId'] as String,
      borrowedAt: dateFrom(d['borrowedAt'])!,
      dueDate: dateFrom(d['dueDate'])!,
      returnedAt: dateFrom(d['returnedAt']),
    );
  }

  bool get isActive => returnedAt == null;

  /// Borrowing history, newest first (sorted here so no Firestore index is needed).
  static Stream<List<Loan>> watchAll() => collection.snapshots().map((s) =>
      s.docs.map(Loan.fromDoc).toList()
        ..sort((a, b) => b.borrowedAt.compareTo(a.borrowedAt)));
}
