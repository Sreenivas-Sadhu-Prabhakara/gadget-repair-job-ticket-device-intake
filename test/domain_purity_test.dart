import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `lib/domain/` is the whole of the business logic and must stay runnable
/// without a device, so this fails the build if Flutter or a plugin creeps in.
void main() {
  test('no file in lib/domain imports Flutter or a plugin', () {
    const banned = [
      'package:flutter/',
      'dart:ui',
      'dart:io',
      'package:shared_preferences/',
      'package:share_plus/',
      'package:image_picker/',
      'package:path_provider/',
    ];
    final offences = <String>[];
    for (final f in Directory('lib/domain').listSync().whereType<File>()) {
      for (final line in f.readAsLinesSync()) {
        if (!line.startsWith('import ')) continue;
        for (final b in banned) {
          if (line.contains(b)) offences.add('${f.path}: $line');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing in lib makes a network call', () {
    const banned = [
      'package:http/',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
    ];
    final offences = <String>[];
    for (final e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final src = e.readAsStringSync();
      for (final b in banned) {
        if (src.contains(b)) offences.add('${e.path}: $b');
      }
    }
    expect(offences, isEmpty);
  });
}
