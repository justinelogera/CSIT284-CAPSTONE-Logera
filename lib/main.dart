import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'models/database.dart';
import 'models/book.dart';

import 'screens/book_list_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: const FirebaseOptions(apiKey: 'PASTE_API_KEY', appId: 'PASTE_APP_ID', messagingSenderId: 'PASTE_SENDER_ID', projectId: 'flutter-10333', authDomain: 'flutter-10333.firebaseapp.com', storageBucket: 'PASTE_STORAGE_BUCKET', databaseURL: 'https://flutter-10333-default-rtdb.asia-southeast1.firebasedatabase.app'));
  try {
    await Book.seed();
  } catch (_) {
    // e.g. rules not published yet; the screens will show the error instead.
  }
  await tidyIds(); // renames books and loans to their titles
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF1F6F5C));
    return MaterialApp(
      title: 'Book Borrowing Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: const Color(0xFFF7F5EF),
        appBarTheme: AppBarTheme(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
      ),
      home: const BookListScreen(),
    );
  }
}