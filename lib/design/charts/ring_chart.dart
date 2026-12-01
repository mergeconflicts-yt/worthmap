// DESIGN 7.2: `RingChart` — one whole and its parts as a ring with a key.
//
// X43b, X43c and X43d group the investments and show each group's share of
// the value. Shares come from `Percent.split`, so whole percents add to
// exactly 100%. The ring reads clockwise from the top, largest first, with a
// small gap between segments. Labels stay outside the ring; only the centre
// carries the total and the group count. No glow (DESIGN 7.1).

import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/widgets.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import '../format/hidden_amounts.dart';
import '../format/value_presentation.dart';
import '../theme/app_theme.dart';
import '../tokens/space.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';
import 'chart_tone.dart';
import 'chart_values.dart';

/// DESIGN 7.2: one part of a ring.
class RingSlice {
  const RingSlice({
    required this.name,
    required this.value,
    required this.mark,
  });

  final String name;
  final Money value;

  /// DESIGN 2.4: the data role of the segment and of its key dot.
  final ChartMark mark;
}

/// A ring of [slices] with the whole in the centre and a key below.
class RingChart extends StatelessWidget {
  const RingChart({
    required this.title,
    required this.period,
    required this.slices,
    this.centreValue,
    this.centreLabel,
    this.emptyLabel,
    this.hidden,
    this.size = 148,
    this.thickness = 16,
    super.key,
  });

  /// The chart title, already localised ("By class").
  final String title;

  /// The stated basis ("share of value").
  final String period;
  final List<RingSlice> slices;

  /// The centre figure, already formatted, or null for none.
  final String? centreValue;

  /// The centre caption ("6 groups"), or null for none.
  final String? centreLabel;
  final String? emptyLabel;
  final bool? hidden;

  /// The outer diameter of the ring.
  final double size;

  /// The ring stroke.
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final hiddenNow = HiddenAmountsScope.resolve(context, hidden);
    final tokens = context.tokens;
    // DESIGN 7.1: scalable text. The centre figures move under the ring when
    // the text is too large for the opening.
    final largeText = MediaQuery.textScalerOf(context).scale(12) >= 12 * 1.3;
    final colours = ChartColours.of(context, ChartTone.onStage);
    final shares = _shares();
    final shareText = <String>[
      for (final share in shares) '${_trim(share.value)}%',
    ];
    final label = <String>[
      title,
      period,
      if (slices.isEmpty)
        (emptyLabel ?? '')
      else
        for (var i = 0; i < slices.length; i++)
          '${slices[i].name} '
              '${chartAmountText(slices[i].value, hidden: hiddenNow)} '
              '${shareText[i]}',
    ].where((part) => part.isNotEmpty).join('. ');

    if (slices.isEmpty) {
      return ChartFrame(
        preview: true,
        label: label,
        chart: SizedBox(
          height: size,
          child: Center(
            child: Text(
              emptyLabel ?? '',
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ),
        ),
      );
    }

    return ChartFrame(
      preview: true,
      label: label,
      chart: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  CustomPaint(
                    size: Size.square(size),
                    painter: _RingPainter(
                      values: <double>[
                        for (final slice in slices)
                          slice.value.minor.toDouble(),
                      ],
                      colours: <Color>[
                        for (final slice in slices) colours.mark(slice.mark),
                      ],
                      track: colours.chrome.track,
                      thickness: thickness,
                    ),
                  ),
                  if (!largeText &&
                      (centreValue != null || centreLabel != null))
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (centreValue != null)
                          Text(
                            hiddenNow ? amountHiddenLabel : centreValue!,
                            style: AppText.numberS.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        if (centreLabel != null)
                          Text(
                            centreLabel!,
                            style: AppText.caption.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (largeText && (centreValue != null || centreLabel != null)) ...[
            const VSpace(Space.s),
            Center(
              child: Column(
                children: <Widget>[
                  if (centreValue != null)
                    Text(
                      hiddenNow ? amountHiddenLabel : centreValue!,
                      style: AppText.numberS.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                  if (centreLabel != null)
                    Text(
                      centreLabel!,
                      style: AppText.caption.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
          const VSpace(Space.s),
          for (var i = 0; i < slices.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: Space.xxs),
              child: Row(
                children: <Widget>[
                  _Dot(colour: colours.mark(slices[i].mark)),
                  const HSpace(Space.xs),
                  Expanded(
                    child: Text(
                      slices[i].name,
                      style: AppText.bodyS.copyWith(color: tokens.textPrimary),
                    ),
                  ),
                  Text(
                    shareText[i],
                    style: AppText.bodyS.copyWith(color: tokens.textSecondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// SPEC 4.1: shares come from `Percent.split`, so whole percents add to
  /// exactly 100%. A zero total shows no share for any part.
  List<Percent> _shares() {
    if (slices.isEmpty) {
      return const <Percent>[];
    }
    var total = Decimal.zero;
    for (final slice in slices) {
      total = total + slice.value.toDecimal().abs();
    }
    if (total == Decimal.zero) {
      return <Percent>[for (final _ in slices) Percent.zero];
    }
    return Percent.split(
      <Decimal>[for (final slice in slices) slice.value.toDecimal().abs()],
      scale: 0,
    );
  }

  static String _trim(Decimal value) {
    final text = value.toString();
    if (!text.contains('.')) {
      return text;
    }
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.colour});

  final Color colour;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: Space.s,
        width: Space.s,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colour,
            shape: BoxShape.circle,
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.values,
    required this.colours,
    required this.track,
    required this.thickness,
  });

  final List<double> values;
  final List<Color> colours;
  final Color track;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    var total = 0.0;
    for (final value in values) {
      total += value;
    }
    if (total <= 0) {
      return;
    }
    final centre = size.center(Offset.zero);
    final radius = (size.shortestSide - thickness) / 2;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness,
    );

    // DESIGN 7.2: a 3 px gap between segments, clockwise from the top.
    final gap = radius <= 0 ? 0.0 : 3.0 / radius;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * 2 * math.pi;
      final drawn = sweep - gap;
      if (drawn > 0) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          drawn,
          false,
          Paint()
            ..color = colours[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = thickness
            ..strokeCap = StrokeCap.butt,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.colours != colours ||
      oldDelegate.track != track ||
      oldDelegate.thickness != thickness;
}
