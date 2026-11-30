// DEV-REAL-SIMULATOR-APP: device smoke test for the real entry.
//
// Runs on a simulator or emulator. It opens an isolated empty vault, walks
// Welcome → first-run Home → account form, and checks the factual screens.
// The screen text is the product copy, so no demo seed is present.
import 'dart:io';

import 'package:contour/app/real/real_bootstrap.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the real app starts empty and opens account setup', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('contour-real-it');
    addTearDown(() async {
      if (directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    });

    await tester.pumpWidget(
      RealAppBootstrap(vaultPath: '${directory.path}/vault.sqlite'),
    );
    await _until(tester, find.text('Start'));

    await tester.tap(find.text('Start'));
    await tester.pump();
    await _until(
      tester,
      _text('Add an account balance to see net worth.'),
    );

    await tester.ensureVisible(find.text('Add an account'));
    await tester.pump();
    await tester.tap(find.text('Add an account'));
    await tester.pump();
    await _until(tester, _text('Something you own or owe'));
  });
}

/// Pumps until [finder] matches, with real time for the plugin calls.
Future<void> _until(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 300; attempt += 1) {
    if (finder.evaluate().isNotEmpty) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await tester.pump();
  }
  throw TestFailure('Timed out waiting for $finder');
}

/// Finds visible text after dropping the zero-width spaces the design
/// formatter inserts between words.
Finder _text(String value) => find.byWidgetPredicate(
      (Widget widget) =>
          widget is Text &&
          (widget.data ?? '').replaceAll('\u200B', '').contains(value),
    );
