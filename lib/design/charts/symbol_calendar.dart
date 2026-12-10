// DESIGN 6.7: `SymbolCalendar` — a continuous day grid with one flow glyph
// per event, today outlined, month marks on the first day of a month.
//
// A day with events is a button that opens the Day sheet. Amounts stay out of
// the cells: they live in the spoken label and the list below the grid.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/dates.dart';
import '../../domain/periods/period_math.dart';
import '../../l10n/generated/app_localizations.dart';
import '../components/interaction/app_interaction.dart';
import '../format/date_text.dart';
import '../theme/app_theme.dart';
import '../tokens/space.dart';
import '../tokens/tokens.g.dart';
import '../typography/app_text.dart';
import 'chart_tone.dart';

/// The flow group of one calendar glyph (DESIGN 6.7).
enum CalendarMark { income, investing, spending }

/// One entry on a day.
class CalendarEntry {
  const CalendarEntry({required this.date, required this.mark});

  final LocalDate date;
  final CalendarMark mark;
}

/// A day grid from [first] to [last], Monday first.
class SymbolCalendar extends StatelessWidget {
  const SymbolCalendar({
    required this.first,
    required this.last,
    required this.today,
    required this.entries,
    this.onDay,
    this.spokenLabel,
    this.maxGlyphs = 3,
    super.key,
  });

  final LocalDate first;
  final LocalDate last;
  final LocalDate today;
  final List<CalendarEntry> entries;

  /// Opens the Day sheet for a day with at least one entry.
  final ValueChanged<LocalDate>? onDay;

  /// The spoken name of a day with [count] entries. Null keeps the default.
  final String Function(LocalDate date, int count)? spokenLabel;
  final int maxGlyphs;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l = AppLocalizations.of(context);
    final colours = ChartColours.of(context, ChartTone.onCard);
    // DESIGN 2.7: a cell is `size.calendarCell` high (48), and it grows with
    // the text size so the month mark, the day number and the glyph row stay
    // inside it (DESIGN 7.1, text up to 2.0). The 13 pt ratio matches the
    // sibling charts and is safe for a nonlinear text scaler.
    final scaler = MediaQuery.textScalerOf(context);
    final textScale = scaler.scale(13) / 13;
    final cellHeight = math.max(
      SizeTokens.calendarCell,
      SizeTokens.calendarCell * textScale,
    );
    final byDay = <String, List<CalendarMark>>{};
    for (final entry in entries) {
      byDay
          .putIfAbsent(entry.date.toString(), () => <CalendarMark>[])
          .add(entry.mark);
    }
    final days = <LocalDate>[];
    var cursor = first;
    while (cursor.compareTo(last) <= 0) {
      days.add(cursor);
      cursor = addDays(cursor, 1);
    }
    final leading = DateTime(first.year, first.month, first.day).weekday - 1;
    final cells = <LocalDate?>[
      for (var i = 0; i < leading; i++) null,
      ...days,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    final weekdayStyle = AppText.weekday.copyWith(
      color: tokens.textSecondary,
    );
    final monthStyle = AppText.chartAxis.copyWith(
      color: tokens.textSecondary,
    );
    final weekdayLabels = <String>[
      for (var weekday = 0; weekday < 7; weekday++)
        formatWeekdayShort(addDays(_mondayOf(first), weekday)).toUpperCase(),
    ];
    final monthLabels = <String>[
      for (var month = 1; month <= 12; month++)
        formatMonthShort(LocalDate(2026, month, 1)).toUpperCase(),
    ];

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // One length for the whole grid, so the header and the month marks
        // never mix "MON" with "TU" or "DEC" with "NO" in one row.
        final columnWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth / 7
            : SizeTokens.calendarCell;
        final weekdayLength = _fitLength(
          context,
          weekdayLabels,
          weekdayStyle,
          columnWidth,
        );
        final monthLength = _fitLength(
          context,
          monthLabels,
          monthStyle,
          math.max(0, columnWidth - 4),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                for (var weekday = 0; weekday < 7; weekday++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: Space.xs),
                      child: Text(
                        _prefix(weekdayLabels[weekday], weekdayLength),
                        style: weekdayStyle,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
              ],
            ),
            for (var row = 0; row < cells.length ~/ 7; row++)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _cell(
                        context,
                        l,
                        colours,
                        cells[row * 7 + column],
                        byDay,
                        cellHeight,
                        monthLength,
                      ),
                    ),
                ],
              ),
            const VSpace(Space.s),
            Wrap(
              spacing: Space.m,
              runSpacing: Space.xxs,
              children: <Widget>[
                _legend(
                  context,
                  colours.mark(ChartMark.moneyIn),
                  l.calendarLegendIncome,
                  CalendarMark.income,
                ),
                _legend(
                  context,
                  colours.mark(ChartMark.invested),
                  l.calendarLegendInvesting,
                  CalendarMark.investing,
                ),
                _legend(
                  context,
                  colours.mark(ChartMark.spending),
                  l.calendarLegendSpending,
                  CalendarMark.spending,
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// The Monday on or before [first], for the weekday labels.
  static LocalDate _mondayOf(LocalDate first) {
    final weekday = DateTime(first.year, first.month, first.day).weekday;
    return addDays(first, -(weekday - 1));
  }

  Widget _cell(
    BuildContext context,
    AppLocalizations l,
    ChartColours colours,
    LocalDate? date,
    Map<String, List<CalendarMark>> byDay,
    double cellHeight,
    int monthLength,
  ) {
    if (date == null) {
      return SizedBox(height: cellHeight);
    }
    final tokens = context.tokens;
    final marks = byDay[date.toString()] ?? const <CalendarMark>[];
    final isToday = date == today;
    final isPast = date.compareTo(today) < 0;
    final showMonth = date.day == 1 || date == first;
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        // Every cell reserves the month slot, so the day numbers share one
        // baseline (DESIGN 6.7). The mark uses the grid's month length.
        if (showMonth)
          _monthMark(context, date, monthLength)
        else
          _monthSlot(context),
        Text(
          '${date.day}',
          style: AppText.caption.copyWith(
            color: isPast ? tokens.textSecondary : tokens.textPrimary,
          ),
          maxLines: 1,
        ),
        const SizedBox(height: 2),
        _glyphRow(context, marks, colours),
      ],
    );

    final cell = Container(
      height: cellHeight,
      margin: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: marks.isEmpty ? null : tokens.surfaceTile,
        borderRadius: BorderRadius.circular(RadiusTokens.m),
        border:
            isToday ? Border.all(color: tokens.textPrimary, width: 1) : null,
      ),
      child: Center(child: content),
    );
    final label = spokenLabel?.call(date, marks.length) ??
        (marks.isEmpty
            ? formatDate(date, DateStyle.monthYear)
            : l.calendarSpoken(
                marks.length,
                formatDate(date, DateStyle.monthYear),
              ));
    if (marks.isEmpty || onDay == null) {
      return Semantics(label: label, excludeSemantics: true, child: cell);
    }
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: AppInteraction(
        onActivated: () => onDay!(date),
        borderRadius: BorderRadius.circular(RadiusTokens.m),
        child: cell,
      ),
    );
  }

  /// The longest prefix length that every [labels] entry fits [maxWidth], so
  /// one form serves the whole grid. Zero means no form fits (DESIGN 7.1).
  static int _fitLength(
    BuildContext context,
    List<String> labels,
    TextStyle style,
    double maxWidth,
  ) {
    var length = 0;
    for (final label in labels) {
      length = math.max(length, label.length);
    }
    while (length > 0) {
      var fits = true;
      for (final label in labels) {
        if (_textWidth(context, _prefix(label, length), style) > maxWidth) {
          fits = false;
          break;
        }
      }
      if (fits) {
        return length;
      }
      length -= 1;
    }
    return 0;
  }

  static String _prefix(String text, int length) =>
      text.length > length ? text.substring(0, length) : text;

  static double _textWidth(
    BuildContext context,
    String text,
    TextStyle style,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// The month slot height. Every cell reserves it, so the day number and the
  /// glyphs share one baseline across a row (DESIGN 6.7).
  static double _monthLine(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(AppText.chartAxis.fontSize ?? 11);

  Widget _monthSlot(BuildContext context) =>
      SizedBox(height: _monthLine(context));

  /// The month mark uses `chartAxis` (DESIGN 6.7) and the grid's month
  /// length. When even one letter does not fit, the slot stays empty; the
  /// card title and the day's spoken label still name the month.
  Widget _monthMark(BuildContext context, LocalDate date, int monthLength) {
    if (monthLength == 0) {
      return _monthSlot(context);
    }
    final label = _prefix(
      formatMonthShort(date).toUpperCase(),
      monthLength,
    );
    return SizedBox(
      height: _monthLine(context),
      child: Text(
        label,
        style: AppText.chartAxis.copyWith(
          color: context.tokens.textSecondary,
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }

  /// Up to [maxGlyphs] glyphs, then "+N" (DESIGN 6.7). The count is a visible
  /// value, so when the row is too narrow the glyphs give way first; the
  /// count stays and the spoken label keeps the exact number.
  Widget _glyphRow(
    BuildContext context,
    List<CalendarMark> marks,
    ChartColours colours,
  ) {
    final tokens = context.tokens;
    // The row holds the tallest glyph and one `chartAxis` line (DESIGN 6.7).
    final rowHeight = math.max(
      SizeTokens.glyphStar,
      MediaQuery.textScalerOf(context).scale(AppText.chartAxis.fontSize ?? 11),
    );
    final countStyle = AppText.chartAxis.copyWith(
      color: tokens.textSecondary,
    );
    return SizedBox(
      height: rowHeight,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final total = marks.length;
          var shown = math.min(total, maxGlyphs);
          var count = total > shown ? '+${total - shown}' : null;
          if (constraints.hasBoundedWidth) {
            while (shown > 0 &&
                _glyphRowWidth(context, marks, shown, count, countStyle) >
                    constraints.maxWidth) {
              shown -= 1;
              count = '+${total - shown}';
            }
          }
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (var index = 0; index < shown; index += 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: _glyph(
                    marks[index],
                    colours.mark(_chartMark(marks[index])),
                  ),
                ),
              if (count != null)
                Text(count, style: countStyle, maxLines: 1, softWrap: false),
            ],
          );
        },
      ),
    );
  }

  /// The width of [shown] glyphs and their 1 pt side paddings, plus the count.
  static double _glyphRowWidth(
    BuildContext context,
    List<CalendarMark> marks,
    int shown,
    String? count,
    TextStyle countStyle,
  ) {
    var width = 0.0;
    for (var index = 0; index < shown; index += 1) {
      width += _glyphSize(marks[index]) + 2;
    }
    if (count != null) {
      width += _textWidth(context, count, countStyle);
    }
    return width;
  }

  static ChartMark _chartMark(CalendarMark mark) => switch (mark) {
        CalendarMark.income => ChartMark.moneyIn,
        CalendarMark.investing => ChartMark.invested,
        CalendarMark.spending => ChartMark.spending,
      };

  static double _glyphSize(CalendarMark mark) => switch (mark) {
        CalendarMark.income => SizeTokens.glyphStar,
        CalendarMark.investing => SizeTokens.glyphDiamond,
        CalendarMark.spending => SizeTokens.glyphDot,
      };

  Widget _glyph(CalendarMark mark, Color colour) {
    final size = _glyphSize(mark);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GlyphPainter(mark: mark, colour: colour)),
    );
  }

  Widget _legend(
    BuildContext context,
    Color colour,
    String name,
    CalendarMark mark,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _legendGlyph(colour, mark),
        const HSpace(Space.xs),
        Text(
          name,
          style: AppText.caption.copyWith(
            color: context.tokens.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _legendGlyph(Color colour, CalendarMark mark) => _glyph(mark, colour);
}

/// A flow glyph: a circle, a diamond or a star (DESIGN 2.7: 7, 6, 9 pt).
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter({required this.mark, required this.colour});

  final CalendarMark mark;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = colour;
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    switch (mark) {
      case CalendarMark.spending:
        canvas.drawCircle(centre, radius, paint);
      case CalendarMark.investing:
        final path = Path()
          ..moveTo(centre.dx, 0)
          ..lineTo(size.width, centre.dy)
          ..lineTo(centre.dx, size.height)
          ..lineTo(0, centre.dy)
          ..close();
        canvas.drawPath(path, paint);
      case CalendarMark.income:
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final angle = (i * 36 - 90) * 3.141592653589793 / 180;
          final r = i.isEven ? radius : radius / 2.4;
          final point = Offset(
            centre.dx + r * math.cos(angle),
            centre.dy + r * math.sin(angle),
          );
          if (i == 0) {
            path.moveTo(point.dx, point.dy);
          } else {
            path.lineTo(point.dx, point.dy);
          }
        }
        path.close();
        canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.mark != mark || oldDelegate.colour != colour;
}
