import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/settings/language_controller.dart';

/// Every language must translate every text: a missing key would silently
/// show the template's English in the middle of another language.
void main() {
  final files = Directory('lib/l10n')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.arb'))
      .toList();

  Set<String> keysOf(File file) => {
    for (final key in (jsonDecode(file.readAsStringSync()) as Map).keys)
      if (!(key as String).startsWith('@')) key,
  };

  test('there are at least two languages', () {
    expect(files.length, greaterThanOrEqualTo(2));
  });

  test('every language has the same texts', () {
    final template = keysOf(
      files.singleWhere((file) => file.path.endsWith('app_en.arb')),
    );
    for (final file in files) {
      final keys = keysOf(file);
      expect(
        template.difference(keys),
        isEmpty,
        reason: '${file.path} lacks these texts',
      );
      expect(
        keys.difference(template),
        isEmpty,
        reason: '${file.path} has texts the template does not',
      );
    }
  });

  test('every language names itself, distinctly', () {
    final names = LanguageController.available.values.toList();
    expect(names, containsAll(['Deutsch', 'English']));
    expect(names.toSet().length, names.length);
  });
}
