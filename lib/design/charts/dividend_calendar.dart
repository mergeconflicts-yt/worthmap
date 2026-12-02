// DESIGN 7.2: `DividendCalendar` — one cell a month, solid when received.
//
// X43f shows twelve received months and six expected months. The bar height is
// the amount against the largest month; a month with no dividend carries no
// bar and an en dash. A received bar is solid in the money-in hue; an expected
// bar is dashed, because it is an estimate. One spoken label, no table
// (CHART-NO-TABLE).

import 'package:flutter/widgets.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../format/date_text.dart';
import '../format/hidden_amounts.dart';
import '../format/value_presentation.dart';
import '../theme/app_theme.dart';
import '../tokens/space.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';
import 'chart_tone.dart';
import 'chart_values.dart';

/// DESIGN 7.2: one month of the dividend calendar.
class DividendCell {
  const DividendCell({
    required this.month,
    required this.amount,
    required this.expected,
  });

  /// The first day of the month.
  final LocalDate month;

  /// The amount of the month, or null when no dividend falls in it.
  final Money? amount;

  /// True for an expected month (dashed bar).
  final bool expected;
}

/// The dividend calendar: months as cells with a bar for the amount.
class DividendCalendar extends StatelessWidget {
  const DividendCalendar({
    required this.title,
    required this.period,
    required this.cells,
    this.emptyLabel,
    this.hidden,
    super.key,
  });

  final String title;
  final String period;
  final List<DividendCell> cells;
  final String? emptyLabel;
  final bool? hidden;

  @override
  Widget build(BuildContext context) {
    final hiddenNow = HiddenAmountsScope.resolve(context, hidden);
    final tokens = context.tokens;
    final colours = ChartColours.of(context, ChartTone.onStage);
    final label = <String>[
      title,
      period,
      if (cells.isEmpty)
        (emptyLabel ?? '')
      else
        for (final cell in cells)
          '${formatMonthYear(cell.month)} '
                  '${cell.amount == null ? '' : chartAmountText(cell.amount!, hidden: hiddenNow)}'
                  '${cell.expected ? ' expected' : ''}'
              .trim(),
    ].where((part) => part.isNotEmpty).join('. ');

    if (cells.isEmpty) {
      return ChartFrame(
        preview: true,
        label: label,
        chart: SizedBox(
          height: 64,
          child: Center(
            child: Text(
              emptyLabel ?? '',
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ),
        ),
      );
    }

    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    final columns = largeText ? 3 : 6;
    var largest = 0;
    for (final cell in cells) {
      final amount = cell.amount;
      if (amount != null && amount.minor > largest) {
        largest = amount.minor;
      }
    }
    final rows = <List<DividendCell>>[];
    for (var index = 0; index < cells.length; index += columns) {
      rows.add(
        cells.sublist(
          index,
          index + columns > cells.length ? cells.length : index + columns,
        ),
      );
    }

    return ChartFrame(
      preview: true,
      label: label,
      chart: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var row = 0; row < rows.length; row++) ...<Widget>[
            if (row > 0) const VSpace(Space.s),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                for (var column = 0; column < columns; column++) ...<Widget>[
                  if (column > 0) const HSpace(Space.xs),
                  Expanded(
                    child: column < rows[row].length
                        ? _cell(
                            context,
                            rows[row][column],
                            largest,
                            colours,
                            hiddenNow,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    DividendCell cell,
    int largest,
    ChartColours colours,
    bool hiddenNow,
  ) {
    final tokens = context.tokens;
    final amount = cell.amount;
    final fraction =
        largest == 0 || amount == null ? 0.0 : amount.minor / largest;
    final colour = colours.mark(ChartMark.moneyIn);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          formatMonthShort(cell.month),
          style: AppText.caption.copyWith(color: tokens.textSecondary),
          maxLines: 1,
        ),
        const VSpace(Space.xxs),
        SizedBox(
          height: 40,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: amount == null
                ? const SizedBox.shrink()
                : SizedBox(
                    width: 18,
                    height: 4 + 36 * fraction,
                    child: CustomPaint(
                      painter: _CellBar(
                        colour: colour,
                        dashed: cell.expected,
                        fraction: fraction,
                      ),
                    ),
                  ),
          ),
        ),
        const VSpace(Space.xxs),
        Text(
          amount == null
              ? '—'
              : hiddenNow
                  ? amountHiddenLabel
                  : chartAmountText(amount, hidden: hiddenNow),
          style: AppText.caption.copyWith(color: tokens.textPrimary),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _CellBar extends CustomPainter {
  const _CellBar({
    required this.colour,
    required this.dashed,
    required this.fraction,
  });

  final Color colour;
  final bool dashed;
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = colour;
    if (!dashed) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(2),
        ),
        paint,
      );
      return;
    }
    // DESIGN 7.2: a dashed bar marks an estimate.
    var y = 0.0;
    const dash = 4.0;
    const gap = 3.0;
    while (y < size.height) {
      final end = y + dash < size.height ? y + dash : size.height;
      canvas.drawRect(
        Rect.fromLTRB(0, y, size.width, end),
        paint,
      );
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_CellBar oldDelegate) =>
      oldDelegate.colour != colour ||
      oldDelegate.dashed != dashed ||
      oldDelegate.fraction != fraction;
}
