// DESIGN 7.2: `StepChart` — the cash flow shape (X50b, X41d).
//
// The chart steps on event days only: the balance holds until the next event,
// then moves at once. No smoothing and no daily value are drawn (SCREENS
// X50b, X41d). DESIGN_REFERENCE 7.2: the lowest point carries the end-point
// mark. A missing balance is a gap, never a zero. The hidden state keeps the
// shape and masks the spoken values.
library;

import 'package:flutter/widgets.dart';

import '../../core/money.dart';
import '../../l10n/generated/app_localizations.dart';
import '../format/hidden_amounts.dart';
import '../format/value_presentation.dart';
import '../theme/app_theme.dart';
import '../tokens/space.dart';
import '../tokens/tokens.g.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';
import 'chart_tone.dart';
import 'multi_line_chart.dart';

/// One event day of a step chart. A null [amount] is Missing and leaves a gap.
class StepPoint {
  const StepPoint({
    required this.label,
    required this.amount,
    this.hold = false,
  });

  /// The axis label, already formatted (for example "30 Oct").
  final String label;
  final Money? amount;

  /// True for a point aligned to another series' date: the step holds its
  /// balance here and the chart draws no dot, so only real event days mark.
  final bool hold;
}

/// One line of the chart. Every series shares the same dates.
class StepSeries {
  const StepSeries({
    required this.name,
    required this.points,
    this.mark = ChartMark.neutral,
  });

  /// The legend name in words (an account name, for example).
  final String name;
  final List<StepPoint> points;
  final ChartMark mark;
}

/// A step chart over [series], oldest first.
class StepChart extends StatelessWidget {
  const StepChart({
    required this.title,
    required this.series,
    this.emptyLabel,
    this.hidden,
    this.height = 140,
    super.key,
  });

  /// The one accessible name: the exact values in reading order.
  final String title;
  final List<StepSeries> series;

  /// Shown when every point is Missing.
  final String? emptyLabel;
  final bool? hidden;
  final double height;

  @override
  Widget build(BuildContext context) {
    final hiddenNow = HiddenAmountsScope.resolve(context, hidden);
    final hasValue = series.any(
      (StepSeries line) => line.points.any((StepPoint p) => p.amount != null),
    );
    final tokens = context.tokens;
    if (!hasValue) {
      final l = AppLocalizations.of(context);
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            emptyLabel ?? l.chartNoneRecorded,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ),
      );
    }
    final colours = ChartColours.of(context, ChartTone.onStage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ChartFrame(
          preview: true,
          label: hiddenNow ? amountHiddenLabel : title,
          chart: SizedBox(
            height: height,
            width: double.infinity,
            child: CustomPaint(
              painter: _StepPainter(
                series: <({Color colour, List<StepPoint> points})>[
                  for (final StepSeries line in series)
                    (colour: colours.mark(line.mark), points: line.points),
                ],
                base: colours.chrome.base,
                axis: colours.chrome.axis,
              ),
            ),
          ),
        ),
        if (series.length > 1) ...<Widget>[
          const VSpace(Space.s),
          Wrap(
            spacing: Space.m,
            runSpacing: Space.xxs,
            children: <Widget>[
              for (final StepSeries line in series)
                ChartLegendItem(
                  name: line.name,
                  colour: colours.mark(line.mark),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StepPainter extends CustomPainter {
  const _StepPainter({
    required this.series,
    required this.base,
    required this.axis,
  });

  final List<({Color colour, List<StepPoint> points})> series;
  final Color base;
  final Color axis;

  static const double _padTop = 12;
  static const double _padBottom = 18;

  @override
  void paint(Canvas canvas, Size size) {
    var min = 0.0;
    var max = 0.0;
    var hasValue = false;
    for (final line in series) {
      for (final point in line.points) {
        final amount = point.amount;
        if (amount == null) continue;
        final value = amount.minor.toDouble();
        if (!hasValue) {
          min = value;
          max = value;
          hasValue = true;
        } else {
          if (value < min) min = value;
          if (value > max) max = value;
        }
      }
    }
    if (!hasValue) return;
    final span = max - min == 0 ? 1.0 : max - min;
    final plotHeight = size.height - _padTop - _padBottom;
    final length = series.isEmpty ? 0 : series.first.points.length;
    final stepX = length <= 1 ? 0.0 : (size.width - 8) / (length - 1);

    double yOf(double value) =>
        _padTop + plotHeight - ((value - min) / span) * plotHeight;
    double xOf(int index) => 4 + stepX * index;

    // A zero line shows a balance below zero in the same neutral style.
    if (min < 0) {
      final zero = yOf(0);
      canvas.drawLine(
        Offset(0, zero),
        Offset(size.width, zero),
        Paint()
          ..color = base
          ..strokeWidth = 1,
      );
    }
    canvas.drawLine(
      Offset(0, size.height - _padBottom),
      Offset(size.width, size.height - _padBottom),
      Paint()
        ..color = base
        ..strokeWidth = 1,
    );

    // The lowest point of every series carries the end-point mark.
    final lowest = _lowest();

    for (final line in series) {
      final paint = Paint()
        ..color = line.colour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.miter;
      final path = Path();
      StepPoint? previous;
      for (var index = 0; index < line.points.length; index++) {
        final point = line.points[index];
        final amount = point.amount;
        if (amount == null) {
          previous = null;
          continue;
        }
        final y = yOf(amount.minor.toDouble());
        if (previous == null) {
          path.moveTo(xOf(index), y);
        } else {
          path.lineTo(xOf(index), yOf(previous.amount!.minor.toDouble()));
          path.lineTo(xOf(index), y);
        }
        previous = point;
      }
      canvas.drawPath(path, paint);

      for (var index = 0; index < line.points.length; index++) {
        final point = line.points[index];
        final amount = point.amount;
        if (amount == null || point.hold) continue;
        final centre = Offset(xOf(index), yOf(amount.minor.toDouble()));
        if (lowest != null &&
            identical(lowest.line, line.points) &&
            lowest.index == index) {
          canvas.drawCircle(
            centre,
            GlowTokens.haloRadius,
            Paint()
              ..color = line.colour.withValues(
                alpha: GlowTokens.markMaxOpacity * 0.25,
              ),
          );
        }
        canvas.drawCircle(
          centre,
          GlowTokens.endDotDiameter / 2,
          Paint()..color = line.colour,
        );
      }
    }

    final labels = series.isEmpty ? const <StepPoint>[] : series.first.points;
    if (labels.isNotEmpty) {
      _label(canvas, size, labels.first.label, 0, alignEnd: false);
      _label(canvas, size, labels.last.label, size.width, alignEnd: true);
    }
  }

  ({int index, List<StepPoint> line})? _lowest() {
    int? lowestIndex;
    List<StepPoint>? lowestLine;
    for (final line in series) {
      for (var index = 0; index < line.points.length; index++) {
        final amount = line.points[index].amount;
        if (amount == null) continue;
        if (lowestIndex == null ||
            amount.minor < lowestLine![lowestIndex].amount!.minor) {
          lowestIndex = index;
          lowestLine = line.points;
        }
      }
    }
    if (lowestIndex == null || lowestLine == null) {
      return null;
    }
    return (index: lowestIndex, line: lowestLine);
  }

  void _label(
    Canvas canvas,
    Size size,
    String text,
    double x, {
    required bool alignEnd,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: AppText.chartAxis.copyWith(color: axis),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final dx = alignEnd ? x - painter.width : x;
    painter.paint(canvas, Offset(dx, size.height - painter.height));
  }

  @override
  bool shouldRepaint(_StepPainter oldDelegate) =>
      oldDelegate.series != series ||
      oldDelegate.base != base ||
      oldDelegate.axis != axis;
}
