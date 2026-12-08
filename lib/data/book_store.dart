import 'package:flutter/foundation.dart';

import '../domain/book.dart';
import '../domain/ticket.dart';
import '../domain/workflow.dart';
import 'book_repository.dart';

/// Holds the book the app is showing and writes every change straight to the
/// phone. All rules live in `lib/domain`; this class only decides when to
/// save, what time it is, and where new ids come from.
class BookStore extends ChangeNotifier {
  BookStore(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _book = _repository.load();

  final BookRepository _repository;
  final DateTime Function() _clock;

  RepairBook _book;
  RepairBook get book => _book;

  DateTime now() => _clock();

  String? _saveError;
  String? get saveError => _saveError;

  bool get isPersistent => _repository.isPersistent;

  int _sequence = 0;

  String _newId(String prefix) {
    _sequence++;
    return '$prefix-${_clock().microsecondsSinceEpoch.toRadixString(36)}-$_sequence';
  }

  Future<void> _commit(RepairBook next) async {
    _book = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok ? null : 'This phone would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  /// Opens a ticket from a signed intake form. Throws [WorkflowError].
  Future<Ticket> openTicket(IntakeForm form) async {
    final (next, ticket) = _book.open(form, _newId('t'), _clock());
    await _commit(next);
    return ticket;
  }

  /// Applies one workflow step to a ticket. Returns the error to show, or
  /// null when it worked.
  Future<String?> update(
    String ticketId,
    Ticket Function(Ticket t, DateTime now) step,
  ) async {
    final t = _book.ticketById(ticketId);
    if (t == null) return 'That ticket is gone';
    try {
      await _commit(_book.withTicket(step(t, _clock())));
      return null;
    } on WorkflowError catch (e) {
      return e.message;
    }
  }

  Future<String?> disposeTicket(String ticketId) async {
    try {
      await _commit(_book.disposeTicket(ticketId, _newId('w'), _clock()));
      return null;
    } on WorkflowError catch (e) {
      return e.message;
    }
  }

  Future<String?> addEwaste(
    String description,
    int count,
    String ticket,
  ) async {
    try {
      await _commit(
        _book.addEwaste(
          EwasteItem(
            id: _newId('w'),
            loggedOn: _clock(),
            description: description.trim(),
            count: count,
            ticketNumber: ticket.trim(),
          ),
        ),
      );
      return null;
    } on WorkflowError catch (e) {
      return e.message;
    }
  }

  Future<String?> handOverEwaste(Set<String> ids, String to, String reg) async {
    try {
      await _commit(_book.handOverEwaste(ids, to, reg, _clock()));
      return null;
    } on WorkflowError catch (e) {
      return e.message;
    }
  }

  Future<String?> saveSettings(ShopSettings s) async {
    final problem = s.problem();
    if (problem != null) return problem;
    await _commit(_book.copyWith(settings: s));
    return null;
  }

  Future<void> deleteEverything() async {
    await _repository.clear();
    _book = RepairBook.empty;
    notifyListeners();
  }
}
