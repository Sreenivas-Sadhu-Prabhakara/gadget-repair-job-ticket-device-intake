import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/book.dart';

/// Reads and writes the whole repair book to the phone's own storage, as one
/// JSON document under one key. There is no server and no sync.
class BookRepository {
  BookRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that would not hand over its storage. The app still runs; it
  /// just cannot keep anything, and says so.
  BookRepository.unavailable() : _prefs = null;

  static const String storageKey = 'repairdesk.book.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing book opens empty. A damaged one is kept aside under a backup
  /// key rather than overwritten, so the next save cannot destroy it.
  RepairBook load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) return RepairBook.empty;
    try {
      return RepairBook.fromJson(jsonDecode(raw));
    } on FormatException {
      _prefs?.setString('$storageKey.damaged', raw);
      return RepairBook.empty;
    }
  }

  Future<bool> save(RepairBook book) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(book.toJson()));
  }

  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
