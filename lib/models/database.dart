import 'package:cloud_firestore/cloud_firestore.dart';

/// Cloud Firestore instance used by the models.
final db = FirebaseFirestore.instance;

/// Dates are stored as Firestore Timestamps.
DateTime? dateFrom(Object? v) => v is Timestamp ? v.toDate() : null;
