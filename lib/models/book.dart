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

  /// The book's document ID is its title ("Clean Code", "Clean Code (2)", ...).
  static Future<void> add(
      {required String title, required String author, required String category}) async {
    final base = title.replaceAll('/', '-');
    var key = base;
    var n = 2;
    while ((await _books.doc(key).get()).exists) {
      key = '$base ($n)';
      n++;
    }
    await _books.doc(key).set({
      'title': title,
      'author': author,
      'category': category,
      'borrowedBy': null,
      'dueDate': null,
      'loanId': null,
    });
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
      batch.set(_books.doc(b[0]), {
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

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Creates the loan (its ID is the borrow time) and marks the book as taken.
  Future<void> borrow(String sid) async {
    final now = DateTime.now();
    final due = Timestamp.fromDate(now.add(const Duration(days: loanDays)));

    final base = '${now.year}-${_two(now.month)}-${_two(now.day)} '
        '${_two(now.hour)}:${_two(now.minute)}:${_two(now.second)}';
    var key = base;
    var n = 2;
    while ((await Loan.collection.doc(key).get()).exists) {
      key = '$base ($n)';
      n++;
    }

    final loan = Loan.collection.doc(key);
    final batch = db.batch();
    batch.set(loan, {
      'bookId': id,
      'title': title,
      'studentId': sid,
      'borrowedAt': Timestamp.fromDate(now),
      'dueDate': due,
      'returnedAt': null,
    });
    batch.update(_books.doc(id), {'borrowedBy': sid, 'dueDate': due, 'loanId': loan.id});
    await batch.commit();
  }

  /// Closes the loan and frees the book.
  Future<void> giveBack() async {
    final bookRef = _books.doc(id);

    // use the book's current data, not what the screen remembers
    final fresh = await bookRef.get();
    final currentLoanId = fresh.data()?['loanId'];
    final student = fresh.data()?['borrowedBy'];

    DocumentReference<Map<String, dynamic>>? loanRef;

    // 1. the loan the book points to
    if (currentLoanId is String && currentLoanId.isNotEmpty) {
      final snap = await Loan.collection.doc(currentLoanId).get();
      if (snap.exists) loanRef = snap.reference;
    }

    // 2. otherwise the open loan of this book and student
    if (loanRef == null) {
      final byTitle = await Loan.collection.where('title', isEqualTo: title).get();
      for (final l in byTitle.docs) {
        final m = l.data();
        if (m['returnedAt'] == null && m['studentId'] == student) {
          loanRef = l.reference;
          break;
        }
      }
    }

    final batch = db.batch();
    if (loanRef != null) {
      batch.update(loanRef, {'bookId': id, 'returnedAt': Timestamp.now()});
    }
    batch.update(bookRef, {'borrowedBy': null, 'dueDate': null, 'loanId': null});
    await batch.commit();
  }

  Future<void> delete() => _books.doc(id).delete();
}