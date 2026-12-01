// DEV-REAL-SIMULATOR-APP: device smoke test for the real entry.
//
// Runs on a simulator or emulator. It opens an isolated empty vault, walks
// Welcome → Home → Add chooser → account form, and checks the factual screens.
// The screen text is the product copy, so no demo seed is present.
import 'dart:io';

import 'package:contour/app/real/real_bootstrap.dart';
import 'package:contour/design/design.dart';
import 'package:flutter/material.dart';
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

    // Change the main currency before Start (SPEC 6.1).
    await tester.tap(_text('US dollar (USD)'));
    await tester.pumpAndSettle();
    await tester.tap(_text('Euro'));
    await tester.pumpAndSettle();
    expect(_text('Euro (EUR)'), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pump();
    // DECISIONS HOME-EMPTY: Home is X10 from the start, and the Add chooser
    // opens once when no record exists.
    await _until(tester, find.text('NET WORTH'));
    await _until(tester, _text('Something you own or owe'));

    // The sheet finishes its entrance before the row is tapped.
    await tester.pumpAndSettle();
    await tester.tap(_text('Something you own or owe'));
    await tester.pump();
    // The account choice opens the X42 chooser.
    await _until(tester, _text('Broker account'));
    await tester.pumpAndSettle();
    await tester.tap(_text('Bank account'));
    await tester.pump();
    await _until(tester, _text('New account'));
    expect(_text('EUR'), findsOneWidget);

    // The exact user path: name, balance, Save. Home reloads with the account.
    await tester.enterText(find.byType(TextField).first, 'Bank');
    await tester.pump();
    for (final key in <String>['1', '0', '0', '0']) {
      final finder = find.descendant(
        of: find.byType(Keypad),
        matching: find.text(key),
      );
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pump();
    }
    await tester.ensureVisible(find.text('Save account'));
    await tester.tap(find.text('Save account'));
    await tester.pump();
    await _until(tester, find.text('NET WORTH'));

    // The Quick look tiles open their pages (Home -> Investments).
    await tester.scrollUntilVisible(
      _text('Investments'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(_text('Investments'));
    await tester.pumpAndSettle();
    expect(find.text('Quick look'), findsNothing);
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
          (widget.data ?? '').replaceAll('\u200B', '').trim() == value,
    );
