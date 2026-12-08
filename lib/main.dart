import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/book_repository.dart';
import 'data/book_store.dart';
import 'data/photo_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the phone will not give the app storage, it still opens and still
  // enforces every rule — it just cannot keep tickets, and the home screen
  // says so.
  BookRepository repository;
  try {
    repository = BookRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = BookRepository.unavailable();
  }

  runApp(RepairDeskApp(store: BookStore(repository), photos: PhotoStore()));
}

class RepairDeskApp extends StatefulWidget {
  const RepairDeskApp({required this.store, this.photos, super.key});

  final BookStore store;
  final PhotoStore? photos;

  @override
  State<RepairDeskApp> createState() => _RepairDeskAppState();
}

class _RepairDeskAppState extends State<RepairDeskApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BookScope(
      notifier: widget.store,
      photos: widget.photos,
      child: MaterialApp(
        title: 'Repair Desk',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
