// DESIGN 7.2: `StepChart` — the cash flow shape (X50b).
//
// The chart steps on event days only: the balance holds until the next event,
// then moves at once. No smoothing and no daily value are drawn (SCREENS
// X50b). DESIGN_REFERENCE 7.2: the lowest point carries the end-point mark.
// A missing balance is a gap, never a zero. The hidden state keeps the shape
// and masks the spoken values.
library;

import 'package:flutter/widgets.dart';

import '../../core/money.dart';
import '../../l10n/generated/app_localizations.dart';
import '../format/hidden_amounts.dart';
import '../format/value_presentation.dart';
import '../theme/app_theme.dart';
import '../tokens/tokens.g.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';
import 'chart_tone.dart';

/// One event day of a step chart. A null [amount] is Missing and leaves a gap.
class StepPoint {
  const StepPoint({required this.label, required this.amount});

  /// The axis label, already formatted (for example "30 Oct").
  final String label;
  final Money? amount;
}

/// A step chart over [points], oldest first.
class StepChart extends StatelessWidget {
  const StepChart({
    required this.title,
    required this.points,
    this.emptyLabel,
    this.hidden,
    this.mark = ChartMark.neutral,
    this.height = 140,
    super.key,
  });

  /// The one accessible name: the exact values in reading order.
  final String title;
  final List<StepPoint> points;

  /// Shown when every point is Missing.
  final String? emptyLabel;
  final bool? hidden;
  final ChartMark mark;
  final double height;

  @override
  Widget build(BuildContext context) {
    final hiddenNow = HiddenAmountsScope.resolve(context, hidden);
    final hasValue = points.any((point) => point.amount != null);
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
    return ChartFrame(
      preview: true,
      label: hiddenNow ? amountHiddenLabel : title,
      chart: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _StepPainter(
            points: points,
            mark: colours.mark(mark),
            base: colours.chrome.base,
            axis: colours.chrome.axis,
          ),
        ),
      ),
    );
  }
}

class _StepPainter extends CustomPainter {
  const _StepPainter({
    required this.points,
    required this.mark,
    required this.base,
    required this.axis,
  });

  final List<StepPoint> points;
  final Color mark;
  final Color base;
  final Color axis;

  static const double _padTop = 12;
  static const double _padBottom = 18;

  @override
  void paint(Canvas canvas, Size size) {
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
    }
    if (!hasValue) return;
    final range = max - min;
    final span = range == 0 ? 1.0 : range;
    final plotHeight = size.height - _padTop - _padBottom;
    final stepX =
        points.length <= 1 ? 0.0 : (size.width - 8) / (points.length - 1);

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

    final line = Paint()
      ..color = mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.miter;

    // The step: hold the balance to the next event day, then move at once.
    final path = Path();
    int? previous;
    for (var index = 0; index < points.length; index++) {
      final amount = points[index].amount;
      if (amount == null) {
        previous = null;
        continue;
      }
      final y = yOf(amount.minor.toDouble());
      if (previous == null) {
        path.moveTo(xOf(index), y);
      } else {
        path.lineTo(xOf(index), yOf(_valueAt(previous)));
        path.lineTo(xOf(index), y);
      }
      previous = index;
    }
    canvas.drawPath(path, line);

    // The lowest point carries the end-point mark (DESIGN 7.2).
    final lowest = _lowestIndex();
    for (var index = 0; index < points.length; index++) {
      final amount = points[index].amount;
      if (amount == null) continue;
      final centre = Offset(xOf(index), yOf(amount.minor.toDouble()));
      if (index == lowest) {
        canvas.drawCircle(
          centre,
          GlowTokens.haloRadius,
          Paint()
            ..color = mark.withValues(alpha: GlowTokens.markMaxOpacity * 0.25),
        );
      }
      canvas.drawCircle(
        centre,
        GlowTokens.endDotDiameter / 2,
        Paint()..color = mark,
      );
    }

    _label(canvas, size, points.first.label, 0, alignEnd: false);
    _label(canvas, size, points.last.label, size.width, alignEnd: true);
  }

  double _valueAt(int index) => points[index].amount!.minor.toDouble();

  int? _lowestIndex() {
    int? lowest;
    for (var index = 0; index < points.length; index++) {
      final amount = points[index].amount;
      if (amount == null) continue;
      if (lowest == null || amount.minor <= points[lowest].amount!.minor) {
        lowest = index;
      }
    }
    return lowest;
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
      oldDelegate.points != points ||
      oldDelegate.mark != mark ||
      oldDelegate.base != base ||
      oldDelegate.axis != axis;
}
