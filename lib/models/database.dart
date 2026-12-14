import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Cloud Firestore instance used by the models.
final db = FirebaseFirestore.instance;

/// Dates are stored as Firestore Timestamps.
DateTime? dateFrom(Object? v) => v is Timestamp ? v.toDate() : null;

/// Reads a date even if it was saved as text.
DateTime? _asDate(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v);
  return null;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 2026-12-10 16:43:10
String _timeId(DateTime t) =>
    '${t.year}-${_two(t.month)}-${_two(t.day)} '
    '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

final _timeIdPattern =
    RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}( \(\d+\))?$');

/// Makes every book's document ID its title and updates the loans.
Future<void> renameBookIdsToTitles() async {
  final books = await db.collection('books').get();

  for (final book in books.docs) {
    final data = book.data();
    final title = data['title'] as String?;
    if (title == null || title.isEmpty) continue;

    final baseId = title.replaceAll('/', '-');
    if (book.id == baseId || book.id.startsWith('$baseId (')) continue;

    var newId = baseId;
    var n = 2;
    while ((await db.collection('books').doc(newId).get()).exists) {
      newId = '$baseId ($n)';
      n++;
    }

    await db.collection('books').doc(newId).set(data);

    final loans = await db
        .collection('loans')
        .where('bookId', isEqualTo: book.id)
        .get();
    for (final loan in loans.docs) {
      await loan.reference.update({'bookId': newId});
    }

    await book.reference.delete();
    debugPrint('RENAMED book ${book.id} -> $newId');
  }
}

/// Makes every loan's document ID the time it was borrowed
/// and keeps the book's loanId link working.
Future<void> renameLoanDocsToTimes() async {
  final loans = await db.collection('loans').get();

  for (final loan in loans.docs) {
    if (_timeIdPattern.hasMatch(loan.id)) continue;

    final data = loan.data();
    final borrowedAt = _asDate(data['borrowedAt']);
    if (borrowedAt == null) {
      debugPrint('SKIPPED loan ${loan.id}: no usable borrowedAt');
      continue;
    }

    final baseId = _timeId(borrowedAt);
    var newId = baseId;
    var n = 2;
    while ((await db.collection('loans').doc(newId).get()).exists) {
      newId = '$baseId ($n)';
      n++;
    }

    await db.collection('loans').doc(newId).set(data);

    final books = await db
        .collection('books')
        .where('loanId', isEqualTo: loan.id)
        .get();
    for (final b in books.docs) {
      await b.reference.update({'loanId': newId});
    }

    await loan.reference.delete();
    debugPrint('RENAMED loan ${loan.id} -> $newId');
  }
}

/// Replaces null with "Available" on books that are not borrowed.
Future<void> markAvailableBooks() async {
  final books = await db.collection('books').get();

  for (final book in books.docs) {
    final data = book.data();
    final updates = <String, Object>{};

    for (final field in ['borrowedBy', 'dueDate', 'loanId']) {
      if (data[field] == null) updates[field] = 'Available';
    }

    if (updates.isNotEmpty) {
      await book.reference.update(updates);
      debugPrint('AVAILABLE ${book.id}: ${updates.keys.toList()}');
    }
  }
}

bool _busy = false;

/// While the app is open: renames new loans and keeps returned
/// books marked as "Available".
void watchChanges() {
  Future<void> run() async {
    if (_busy) return;
    _busy = true;
    // wait so the app can finish saving the loan and the book first
    await Future.delayed(const Duration(seconds: 3));
    try {
      await renameLoanDocsToTimes();
      await markAvailableBooks();
    } catch (e) {
      debugPrint('TIDY ERROR (watch): $e');
    } finally {
      _busy = false;
    }
  }

  db.collection('loans').snapshots().listen((snap) {
    if (snap.docs.any((d) => !_timeIdPattern.hasMatch(d.id))) run();
  });

  db.collection('books').snapshots().listen((snap) {
    final needsFix = snap.docs.any((d) {
      final m = d.data();
      return m['borrowedBy'] == null ||
          m['dueDate'] == null ||
          m['loanId'] == null;
    });
    if (needsFix) run();
  });
}

/// Call this at app start.
Future<void> tidyIds() async {
  try {
    await renameBookIdsToTitles();
  } catch (e) {
    debugPrint('TIDY ERROR (books): $e');
  }
  try {
    await renameLoanDocsToTimes();
  } catch (e) {
    debugPrint('TIDY ERROR (loans): $e');
  }
  try {
    await markAvailableBooks();
  } catch (e) {
    debugPrint('TIDY ERROR (available): $e');
  }
  watchChanges();
}