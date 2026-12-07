import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Message keys of an ARB file, without the @-prefixed metadata entries.
Set<String> _messageKeys(String path) {
  final arb = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  return arb.keys.where((key) => !key.startsWith('@')).toSet();
}

void main() {
  // gen-l10n only warns about untranslated messages and falls back to the
  // template text, so a missing German string would ship as English.
  test('German translates every message of the English template', () {
    final english = _messageKeys('lib/l10n/app_en.arb');
    final german = _messageKeys('lib/l10n/app_de.arb');

    expect(german, english);
  });
}
