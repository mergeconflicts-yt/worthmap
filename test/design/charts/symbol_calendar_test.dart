// DESIGN 6.7: `SymbolCalendar` keeps its header, month slot and glyph row
// inside a phone column at 1.0 and 2.0 text scale.
//
// The screen fixtures never hold more than three events on one day, so this
// test is the only cover for the "+N" row. It uses the calendar width of a
// 360 pt phone (292) so the narrow cases are real.
import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../golden/design/golden_harness.dart';

/// The calendar width inside a card on a 360 pt phone (DESIGN 4).
const double _calendarWidth = 292;

Widget _app(Widget child, {required double scale}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: SectionScope(
      section: Section.home,
      child: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Center(
              child: SizedBox(width: _calendarWidth, child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

Finder _countText() => find.byWidgetPredicate(
      (Widget widget) => widget is Text && (widget.data ?? '').startsWith('+'),
    );

void main() {
  setUpAll(loadContourFonts);

  final first = LocalDate(2026, 12, 1);
  final last = LocalDate(2026, 12, 10);
  final today = LocalDate(2026, 12, 5);
  final entries = <CalendarEntry>[
    for (var index = 0; index < 5; index += 1)
      CalendarEntry(date: today, mark: CalendarMark.values[index % 3]),
  ];

  for (final scale in <double>[1.0, 2.0]) {
    testWidgets('five events keep a readable count at ${scale}x', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          SymbolCalendar(
            first: first,
            last: last,
            today: today,
            entries: entries,
          ),
          scale: scale,
        ),
      );

      expect(tester.takeException(), isNull);
      final count = _countText();
      expect(count, findsOneWidget);

      // A clipped count keeps its full laid-out width in the tree; the
      // painted width must equal it.
      final paragraph = tester.renderObject<RenderParagraph>(count);
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
        ),
      );
    });

    testWidgets('the weekday header fits at ${scale}x', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          SymbolCalendar(
            first: first,
            last: last,
            today: today,
            entries: const <CalendarEntry>[],
          ),
          scale: scale,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(scale > 1.5 ? 'MO' : 'MON'), findsOneWidget);
    });

    testWidgets('the month mark keeps a short form at ${scale}x', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          SymbolCalendar(
            first: first,
            last: last,
            today: today,
            entries: const <CalendarEntry>[],
          ),
          scale: scale,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(scale > 1.5 ? 'DE' : 'DEC'), findsOneWidget);
    });
  }
}
