import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Cloud Firestore instance used by the models.
final db = FirebaseFirestore.instance;

/// Dates are stored as Firestore Timestamps.
DateTime? dateFrom(Object? v) => v is Timestamp ? v.toDate() : null;

/// Turns borrowedAt / dueDate / returnedAt saved as text into real timestamps.
Future<void> convertTextDatesToTimestamps() async {
  const fields = ['borrowedAt', 'dueDate', 'returnedAt'];

  Future<void> fix(QuerySnapshot<Map<String, dynamic>> snap, String name) async {
    for (final doc in snap.docs) {
      final data = doc.data();
      final updates = <String, Object?>{};

      for (final f in fields) {
        final v = data[f];
        if (v is String) {
          final parsed = DateTime.tryParse(v.trim());
          if (parsed != null) {
            updates[f] = Timestamp.fromDate(parsed);
          } else {
            debugPrint('CANNOT READ $name ${doc.id}.$f = "$v" - fix by hand');
          }
        }
      }

      if (updates.isNotEmpty) {
        await doc.reference.update(updates);
        debugPrint('CONVERTED $name ${doc.id}: ${updates.keys.toList()}');
      }
    }
  }

  await fix(await db.collection('loans').get(), 'loan');
  await fix(await db.collection('books').get(), 'book');
}

/// Runs at app start.
Future<void> tidyIds() async {
  try {
    await convertTextDatesToTimestamps();
  } catch (e) {
    debugPrint('TIDY ERROR: $e');
  }
}