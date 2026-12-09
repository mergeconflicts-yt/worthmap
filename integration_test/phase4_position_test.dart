// P4-23 (SPEC 17.1 Phase 4): the position device smoke test.
//
// Runs on a simulator or emulator. It opens an isolated empty vault, adds a
// bank account, opens Wealth and the Cash and bank detail, and checks the
// phase 4 surfaces. The screen text is the product copy.
import 'dart:io';

import 'package:contour/app/real/real_bootstrap.dart';
import 'package:contour/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('add an account and open the Wealth position', (tester) async {
    final directory = await Directory.systemTemp.createTemp('contour-p4-it');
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
    await _until(tester, find.text('NET WORTH'));
    await _until(tester, _text('Something you own or owe'));

    await tester.pumpAndSettle();
    await tester.tap(_text('Something you own or owe'));
    await tester.pump();
    await _until(tester, _text('Bank account'));
    await tester.pumpAndSettle();
    await tester.tap(_text('Bank account'));
    await tester.pump();
    await _until(tester, _text('New account'));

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

    // Wealth reads the new account and groups it under Cash and bank.
    await tester.pumpAndSettle();
    final wealthTab = find.descendant(
      of: find.byType(AppTabBar),
      matching: find.text('Wealth'),
    );
    await _until(tester, wealthTab);
    await tester.tap(wealthTab);
    await tester.pumpAndSettle();
    await _until(tester, find.text('YOU OWN'));
    expect(find.text('Cash and bank'), findsOneWidget);

    // The type tile opens the cash and bank detail.
    await tester.tap(find.text('Cash and bank'));
    await tester.pumpAndSettle();
    expect(find.text('Bank'), findsWidgets);
    expect(find.textContaining('1,000'), findsWidgets);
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
