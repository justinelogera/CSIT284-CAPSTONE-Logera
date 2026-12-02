import 'package:cloud_firestore/cloud_firestore.dart';

import 'database.dart';
import 'date_text.dart';
import 'loan.dart';

class Book {
  static const loanDays = 14;
  static final _books = db.collection('books');

  final String id;
  final String title;
  final String author;
  final String category;
  final String? borrowedBy;
  final String? loanId;
  final DateTime? dueDate;

  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    this.borrowedBy,
    this.loanId,
    this.dueDate,
  });

  factory Book.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return Book(
      id: doc.id,
      title: d['title'] as String,
      author: d['author'] as String,
      category: (d['category'] as String?) ?? '',
      borrowedBy: d['borrowedBy'] as String?,
      loanId: d['loanId'] as String?,
      dueDate: dateFrom(d['dueDate']),
    );
  }

  bool get isBorrowed => borrowedBy != null;
  bool get isOverdue => dueDate != null && dueDate!.isBefore(DateTime.now());
  String get dueText => dueDate == null ? '' : dueDate!.ymd;
  bool matches(String query) =>
      '$title $author'.toLowerCase().contains(query.toLowerCase());

  // ---------- READ ----------

  static Stream<List<Book>> watchAll() => _books.snapshots().map((s) =>
      s.docs.map(Book.fromDoc).toList()..sort((a, b) => a.title.compareTo(b.title)));

  static Stream<Book?> watchOne(String id) => _books
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? Book.fromDoc(d) : null); // null = deleted

  // ---------- CREATE ----------

  static Future<void> add(
      {required String title, required String author, required String category}) async {
    await _books.add({'title': title, 'author': author, 'category': category});
  }

  /// Seeds 10 dummy books once, if the collection is empty.
  static Future<void> seed() async {
    if ((await _books.limit(1).get()).docs.isNotEmpty) return;
    const list = [
      ['Clean Code', 'Robert C. Martin', 'Programming'],
      ['The Pragmatic Programmer', 'Andrew Hunt', 'Programming'],
      ['Introduction to Algorithms', 'Thomas H. Cormen', 'Computer Science'],
      ['Design Patterns', 'Erich Gamma', 'Programming'],
      ['Database System Concepts', 'Abraham Silberschatz', 'Databases'],
      ['Computer Networking', 'James Kurose', 'Networking'],
      ['Operating System Concepts', 'Abraham Silberschatz', 'Computer Science'],
      ['Noli Me Tangere', 'Jose Rizal', 'Literature'],
      ['El Filibusterismo', 'Jose Rizal', 'Literature'],
      ['Atomic Habits', 'James Clear', 'Self-Help'],
    ];
    final batch = db.batch();
    for (final b in list) {
      batch.set(_books.doc(), {
        'title': b[0],
        'author': b[1],
        'category': b[2],
        'borrowedBy': null,
        'dueDate': null,
        'loanId': null,
      });
    }
    await batch.commit();
  }

  // ---------- UPDATE ----------

  Future<void> edit(
          {required String title, required String author, required String category}) =>
      _books.doc(id).update({'title': title, 'author': author, 'category': category});

  /// Creates the loan and marks the book as taken in one batch.
  Future<void> borrow(String sid) async {
    final due = Timestamp.fromDate(DateTime.now().add(const Duration(days: loanDays)));
    final loan = Loan.collection.doc();
    final batch = db.batch();
    batch.set(loan, {
      'bookId': id,
      'title': title,
      'studentId': sid,
      'borrowedAt': Timestamp.now(),
      'dueDate': due,
      'returnedAt': null,
    });
    batch.update(_books.doc(id), {'borrowedBy': sid, 'dueDate': due, 'loanId': loan.id});
    await batch.commit();
  }

  /// Closes the loan and frees the book.
  Future<void> giveBack() async {
    if (loanId == null) return;
    final batch = db.batch();
    batch.update(Loan.collection.doc(loanId), {'returnedAt': Timestamp.now()});
    batch.update(_books.doc(id), {'borrowedBy': null, 'dueDate': null, 'loanId': null});
    await batch.commit();
  }

  // ---------- DELETE ----------

  Future<void> delete() => _books.doc(id).delete();
}
