import 'package:flutter/widgets.dart';

import '../data/book_store.dart';
import '../data/photo_store.dart';

/// Hands the book (and the camera) down the widget tree and rebuilds the
/// screens above when the book changes. One [InheritedNotifier] instead of a
/// state-management package: the app has exactly one piece of shared state.
class BookScope extends InheritedNotifier<BookStore> {
  const BookScope({
    required BookStore super.notifier,
    required this.photos,
    required super.child,
    super.key,
  });

  /// Null where there is no camera to reach, such as in tests.
  final PhotoStore? photos;

  static BookStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<BookScope>()
        ?.notifier;
    assert(store != null, 'No BookScope above this widget');
    return store!;
  }

  static BookStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BookScope>()!.notifier!;

  static PhotoStore? photosOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BookScope>()?.photos;
}
