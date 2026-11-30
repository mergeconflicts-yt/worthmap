// X01 (SPEC 6.1; SCREENS X01): the main currency chooser and Start.
import 'package:contour/design/design.dart';
import 'package:contour/features/start/x01_welcome.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _text(String value) => find.byWidgetPredicate(
      (Widget widget) =>
          widget is Text &&
          (widget.data ?? '').replaceAll('\u200B', '').trim() == value,
    );

void main() {
  testWidgets('the chooser changes the main currency and Start returns it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? started;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SectionScope(
          section: Section.home,
          child: X01Welcome(
            onStart: (String code) async => started = code,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_text('US dollar (USD)'), findsOneWidget);
    await tester.tap(_text('US dollar (USD)'));
    await tester.pumpAndSettle();

    expect(_text('Main currency'), findsOneWidget);
    expect(_text('Euro'), findsOneWidget);
    await tester.tap(_text('Euro'));
    await tester.pumpAndSettle();

    expect(_text('Euro (EUR)'), findsOneWidget);
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pump();

    expect(started, 'EUR');
  });
}
