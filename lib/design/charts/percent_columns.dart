// DESIGN 7.2: `PercentColumns` — signed percentages as columns from a zero
// line.
//
// X71 shows the kept share of money in for six months. A negative share (the
// month spent more than it received) goes below the zero line. A missing
// month leaves a gap and is named Missing in the label, never zero (SPEC 4.3).
// No table is shown (CHART-NO-TABLE); the spoken label keeps every value.

import 'package:flutter/widgets.dart';

import '../../core/percent.dart';
import '../format/hidden_amounts.dart';
import '../format/percent_text.dart';
import '../format/value_presentation.dart';
import '../theme/app_theme.dart';
import '../tokens/space.dart';
import '../tokens/tokens.g.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';
import 'chart_tone.dart';

/// One column of a percent chart.
class PercentColumn {
  const PercentColumn({
    required this.label,
    required this.value,
    this.current = false,
  });

  /// The axis label, already formatted (for example "Oct").
  final String label;

  /// The percentage points, or null when Missing.
  final Percent? value;

  /// The current month. It uses the mark colour.
  final bool current;
}

/// DESIGN 7.2: signed percent columns from one zero line.
class PercentColumns extends StatelessWidget {
  const PercentColumns({
    required this.title,
    required this.period,
    required this.columns,
    required this.missingLabel,
    required this.emptyLabel,
    this.hidden,
    this.height = 140,
    super.key,
  });

  final String title;
  final String period;
  final List<PercentColumn> columns;

  /// The word for a month with no share, for example "Missing".
  final String missingLabel;

  /// The phrase for an empty data set, for example "None recorded".
  final String emptyLabel;

  /// The component override; null follows [HiddenAmountsScope].
  final bool? hidden;
  final double height;

  @override
  Widget build(BuildContext context) {
    final hiddenNow = HiddenAmountsScope.resolve(context, hidden);
    final tokens = context.tokens;
    final colours = ChartColours.of(context, ChartTone.onStage);
    final textScale =
        (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1.0, 2.0);
    final largeText = textScale >= 1.3;

    final label = <String>[
      title,
      period,
      if (columns.isEmpty)
        emptyLabel
      else
        for (final column in columns)
          '${column.label} '
              '${hiddenNow ? amountHiddenLabel : column.value == null ? missingLabel : formatPercent(column.value!)}',
    ].where((part) => part.isNotEmpty).join('. ');

    if (columns.isEmpty) {
      return ChartFrame(
        preview: true,
        label: label,
        chart: SizedBox(
          height: 64,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              emptyLabel,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ),
        ),
      );
    }

    var maxPositive = 0.0;
    var maxNegative = 0.0;
    for (final column in columns) {
      final value = column.value?.value.toDouble() ?? 0;
      if (value > maxPositive) {
        maxPositive = value;
      }
      if (-value > maxNegative) {
        maxNegative = -value;
      }
    }
    final total = maxPositive + maxNegative;
    final positiveShare = total == 0 ? 1.0 : maxPositive / total;
    final mark = colours.mark(ChartMark.neutral);

    return ChartFrame(
      preview: true,
      label: label,
      chart: SizedBox(
        height: height * textScale,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (!largeText && !hiddenNow) _valueRow(tokens),
            if (!largeText) const VSpace(Space.xxs),
            Expanded(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final zeroY = constraints.maxHeight * positiveShare;
                  return Stack(
                    children: <Widget>[
                      Positioned(
                        top: zeroY,
                        left: 0,
                        right: 0,
                        height: 1,
                        child: ColoredBox(color: colours.chrome.base),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (final column in columns)
                            Expanded(
                              child: _bar(
                                column,
                                zeroY,
                                constraints.maxHeight,
                                maxPositive,
                                maxNegative,
                                mark,
                                colours.chrome.pastBar,
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            const VSpace(Space.xxs),
            Row(
              children: <Widget>[
                for (final column in columns)
                  Expanded(
                    child: Text(
                      column.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.chartAxis.copyWith(
                        color: colours.chrome.axis,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _valueRow(ContourTokens tokens) {
    return Row(
      children: <Widget>[
        for (final column in columns)
          Expanded(
            child: Text(
              column.value == null
                  ? missingLabel
                  : formatPercent(column.value!),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.chartAxis.copyWith(color: tokens.textSecondary),
            ),
          ),
      ],
    );
  }

  Widget _bar(
    PercentColumn column,
    double zeroY,
    double barHeight,
    double maxPositive,
    double maxNegative,
    Color mark,
    Color past,
  ) {
    final value = column.value?.value.toDouble();
    if (value == null) {
      return const SizedBox.shrink();
    }
    final magnitude = value.abs();
    final side = value >= 0 ? maxPositive : maxNegative;
    if (side == 0 || magnitude == 0) {
      return const SizedBox.shrink();
    }
    final height =
        (magnitude / side) * (value >= 0 ? zeroY : barHeight - zeroY);
    final top = value >= 0 ? zeroY - height : zeroY;
    return Stack(
      children: <Widget>[
        Positioned(
          top: top,
          left: 0,
          right: 0,
          height: height,
          child: Center(
            child: FractionallySizedBox(
              widthFactor: 0.55,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: column.current ? mark : past,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(RadiusTokens.xs),
                    bottom: Radius.circular(RadiusTokens.xs),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
