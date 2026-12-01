// DESIGN 7.2: `AreaLineChart` — a preview line for a short series.
//
// Used by X10 for the last 12 month-end net worth values. It is a preview
// chart: one spoken label with the main values and no table (PREVIEW-CHART).
// A missing point is a gap, never a zero. The hidden state keeps the shape and
// masks the spoken values.
library;

import 'package:flutter/widgets.dart';

import '../../core/money.dart';
import '../../l10n/generated/app_localizations.dart';
import '../format/hidden_amounts.dart';
import '../format/money_format.dart';
import '../format/value_presentation.dart';
import '../theme/app_theme.dart';
import '../tokens/tokens.g.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';
import 'chart_tone.dart';

/// DESIGN 7.2: how much chart chrome the preview draws.
enum LineChartVariant {
  /// A filled area, a baseline and the first and last axis labels.
  area,

  /// One plain line and its end dot, with no fill, baseline or axis labels
  /// (X10 Home top section).
  line,

  /// A filled area and the first and last axis labels, with no baseline
  /// (X43 hero). The labels carry the period ends, for example "9:30 AM" and
  /// "4:00 PM".
  hero,
}

/// One point of the line. A null [amount] is Missing and leaves a gap.
class LinePoint {
  const LinePoint({
    required this.label,
    required this.amount,
    this.dashed = false,
    this.marker = false,
  });

  /// The axis label, already formatted (for example "Nov" or "Oct 25").
  final String label;
  final Money? amount;

  /// The segment that arrives at this point is dashed (DESIGN 7.2: a dashed
  /// line marks a rule estimate after the last real value).
  final bool dashed;

  /// Draws a solid dot at this point (a recorded statement, not an estimate).
  final bool marker;
}

/// DESIGN 7.2: a dashed reference line across the plot, such as a cost basis.
///
/// The [label] sits at the right end, under the line.
class LineReference {
  const LineReference({required this.amount, required this.label});

  final Money amount;
  final String label;
}

/// DESIGN 7.2: a dot at one point of the series, such as a received lot.
class LineMark {
  const LineMark({required this.index, required this.amount});

  /// The index in [AreaLineChart.points] the dot belongs to.
  final int index;
  final Money amount;
}

/// A preview line chart over [points], oldest first.
class AreaLineChart extends StatelessWidget {
  const AreaLineChart({
    required this.title,
    required this.points,
    this.emptyLabel,
    this.hidden,
    this.mark = ChartMark.neutral,
    this.tone = ChartTone.onCard,
    this.height = 96,
    this.variant = LineChartVariant.area,
    this.reference,
    this.marks = const <LineMark>[],
    super.key,
  });

  final String title;
  final List<LinePoint> points;

  /// Shown when every point is Missing.
  final String? emptyLabel;
  final bool? hidden;
  final ChartMark mark;

  /// DESIGN 7.2: where the chart sits. It changes the neutral chrome only.
  final ChartTone tone;
  final double height;
  final LineChartVariant variant;

  /// DESIGN 7.2: an optional dashed reference (cost basis, money put in).
  final LineReference? reference;

  /// DESIGN 7.2: optional dots at recorded points (received lots).
  final List<LineMark> marks;

  @override
  Widget build(BuildContext context) {
    final hiddenNow = HiddenAmountsScope.resolve(context, hidden);
    final values = <Money>[
      for (final point in points)
        if (point.amount != null) point.amount!,
    ];
    if (values.isEmpty) {
      final l = AppLocalizations.of(context);
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            emptyLabel ?? l.chartNoneRecorded,
            style: AppText.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ),
      );
    }
    final first = values.first;
    final last = values.last;
    final label = hiddenNow
        ? amountHiddenLabel
        : AppLocalizations.of(context).chartLineSpoken(
            formatMoney(first),
            formatMoney(last),
            title,
          );
    final area = variant != LineChartVariant.line;
    final baseline = variant == LineChartVariant.area;
    final colours = ChartColours.of(context, tone);
    final markColour = colours.mark(mark);
    final reference = hiddenNow ? null : this.reference;
    return ChartFrame(
      preview: true,
      label: label,
      chart: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _LinePainter(
            points: points,
            mark: markColour,
            grid: colours.chrome.grid,
            axis: colours.chrome.axis,
            referenceColour: colours.chrome.reference,
            reference: reference,
            marks: hiddenNow ? const <LineMark>[] : marks,
            fill: area ? markColour.withValues(alpha: 0.16) : null,
            showBaseline: baseline,
            showAxisLabels: area,
          ),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.points,
    required this.mark,
    required this.grid,
    required this.axis,
    required this.referenceColour,
    required this.reference,
    required this.marks,
    required this.fill,
    required this.showBaseline,
    required this.showAxisLabels,
  });

  final List<LinePoint> points;
  final Color mark;
  final Color grid;
  final Color axis;
  final Color referenceColour;
  final LineReference? reference;
  final List<LineMark> marks;
  final Color? fill;
  final bool showBaseline;
  final bool showAxisLabels;

  @override
  void paint(Canvas canvas, Size size) {
    final values = <double>[];
    var min = 0.0;
    var max = 0.0;
    var hasValue = false;
    for (final point in points) {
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
      values.add(value);
    }
    if (values.isEmpty) return;
    // DESIGN 7.2: the reference stays inside the plot.
    final referenceValue = reference?.amount.minor.toDouble();
    if (referenceValue != null) {
      if (referenceValue < min) min = referenceValue;
      if (referenceValue > max) max = referenceValue;
    }
    final range = max - min;
    final span = range == 0 ? 1.0 : range;
    const padTop = 10.0;
    const padBottom = 16.0;
    final plotHeight = size.height - padTop - padBottom;
    final stepX =
        points.length <= 1 ? 0.0 : (size.width - 8) / (points.length - 1);

    Offset pointAt(int index, double value) {
      final y = padTop + plotHeight - ((value - min) / span) * plotHeight;
      return Offset(4 + stepX * index, y);
    }

    final line = Path();
    final area = Path();
    final dashedSegments = <(Offset, Offset)>[];
    var started = false;
    var index = 0;
    double? lastX;
    Offset? previousOffset;
    for (final point in points) {
      final amount = point.amount;
      if (amount == null) {
        started = false;
        previousOffset = null;
        index++;
        continue;
      }
      final offset = pointAt(index, amount.minor.toDouble());
      if (!started) {
        line.moveTo(offset.dx, offset.dy);
        area.moveTo(offset.dx, size.height - padBottom);
        area.lineTo(offset.dx, offset.dy);
        started = true;
      } else if (point.dashed && previousOffset != null) {
        dashedSegments.add((previousOffset, offset));
        line.moveTo(offset.dx, offset.dy);
        area.lineTo(offset.dx, offset.dy);
      } else {
        line.lineTo(offset.dx, offset.dy);
        area.lineTo(offset.dx, offset.dy);
      }
      previousOffset = offset;
      lastX = offset.dx;
      index++;
    }
    area.lineTo(lastX ?? size.width, size.height - padBottom);
    area.close();

    if (fill != null) {
      canvas.drawPath(
        area,
        Paint()
          ..color = fill!
          ..style = PaintingStyle.fill,
      );
    }
    // The dashed estimate segments, before the solid line.
    final dashPaint = Paint()
      ..color = mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final segment in dashedSegments) {
      _dashed(canvas, segment.$1, segment.$2, dashPaint);
    }
    // The end dot glow (DESIGN 7.1: glow only on an end-point mark).
    if (lastX != null) {
      final lastValue = _lastValue();
      if (lastValue != null) {
        final end = pointAt(points.length - 1, lastValue);
        canvas.drawCircle(
          end,
          GlowTokens.haloRadius,
          Paint()
            ..color = mark.withValues(alpha: GlowTokens.markMaxOpacity * 0.25),
        );
        canvas.drawCircle(
          end,
          GlowTokens.haloRadius / 2,
          Paint()
            ..color = mark.withValues(alpha: GlowTokens.markMaxOpacity * 0.4),
        );
      }
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = mark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // DESIGN 7.2: a dashed reference line and its right-end label.
    if (referenceValue != null) {
      final y =
          padTop + plotHeight - ((referenceValue - min) / span) * plotHeight;
      _dashed(
        canvas,
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = referenceColour
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
      final referenceLabel = reference?.label ?? '';
      if (referenceLabel.isNotEmpty) {
        _referenceLabel(canvas, size, referenceLabel, y);
      }
    }
    // DESIGN 7.2: a dot at each recorded mark (a received lot).
    for (final point in marks) {
      if (point.index < 0 || point.index >= points.length) {
        continue;
      }
      final offset = pointAt(point.index, point.amount.minor.toDouble());
      canvas.drawCircle(
        offset,
        GlowTokens.endDotDiameter * 0.35,
        Paint()..color = mark,
      );
    }
    // A solid dot at each recorded point (for example the last statement).
    index = 0;
    for (final point in points) {
      final amount = point.amount;
      if (amount != null && point.marker) {
        canvas.drawCircle(
          pointAt(index, amount.minor.toDouble()),
          GlowTokens.endDotDiameter / 2,
          Paint()..color = mark,
        );
      }
      index++;
    }
    // The end dot.
    final endValue = _lastValue();
    if (lastX != null && endValue != null) {
      final end = pointAt(points.length - 1, endValue);
      canvas.drawCircle(
        end,
        GlowTokens.endDotDiameter / 2,
        Paint()..color = mark,
      );
    }
    if (showBaseline) {
      canvas.drawLine(
        Offset(0, size.height - padBottom),
        Offset(size.width, size.height - padBottom),
        Paint()
          ..color = grid
          ..strokeWidth = 1,
      );
    }
    if (showAxisLabels) {
      _label(canvas, size, points.first.label, 0, alignEnd: false);
      _label(canvas, size, points.last.label, size.width, alignEnd: true);
    }
  }

  double? _lastValue() {
    for (var i = points.length - 1; i >= 0; i--) {
      final amount = points[i].amount;
      if (amount != null) return amount.minor.toDouble();
    }
    return null;
  }

  /// DESIGN 7.2: a dashed segment marks a rule estimate.
  void _dashed(Canvas canvas, Offset from, Offset to, Paint paint) {
    const dash = 4.0;
    const gap = 3.0;
    final delta = to - from;
    final length = delta.distance;
    if (length == 0) {
      return;
    }
    final direction = delta / length;
    var travelled = 0.0;
    while (travelled < length) {
      final end = travelled + dash < length ? travelled + dash : length;
      canvas.drawLine(
        from + direction * travelled,
        from + direction * end,
        paint,
      );
      travelled += dash + gap;
    }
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

  /// DESIGN 7.2: the reference label sits at the right end of the line.
  ///
  /// It goes above the line, so the dashed stroke never crosses the text.
  void _referenceLabel(Canvas canvas, Size size, String text, double y) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: AppText.chartAxis.copyWith(color: axis),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(
      canvas,
      Offset(size.width - painter.width, y - painter.height - 2),
    );
  }

  @override
  bool shouldRepaint(_LinePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.mark != mark ||
      oldDelegate.fill != fill ||
      oldDelegate.reference != reference ||
      oldDelegate.marks != marks ||
      oldDelegate.showBaseline != showBaseline ||
      oldDelegate.showAxisLabels != showAxisLabels;
}
