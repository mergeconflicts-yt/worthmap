// DESIGN 6.7, 7.2: `BubblePack` — the holdings view of the X43 card.
//
// Area = the value now. Fill = the gain for the period from the `data.heat`
// scale (green up, red down, grey when none), stronger for a larger change.
// A 1 pt inner edge and no shine. The largest bubble sits at the centre and
// the rest pack around it by decreasing area (DECISIONS `X43-BUBBLE-CENTRE`).
// Labels sit inside a bubble only where they fit; the caller supplies one
// spoken label with every exact value, so the chart is never the only way to
// read the numbers.
//
// Geometry may use `double` (AGENTS 12 allows it in `lib/design/charts/`);
// the values themselves stay integer minor units.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../tokens/tokens.g.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';

/// One bubble: a holding, its value and its signed change for the period.
final class BubbleItem {
  const BubbleItem({
    required this.key,
    required this.label,
    required this.valueMinor,
    this.changeMinor,
    this.changeLabel,
    this.shareLabel,
  });

  /// A stable identity (the holding symbol).
  final String key;

  /// The text drawn inside the bubble where it fits.
  final String label;

  /// The value now, in minor units. Bubbles are sized by it.
  final int valueMinor;

  /// The signed change for the period, or null when it is Missing.
  final int? changeMinor;

  /// The formatted change for the period, for example "+0.3%".
  final String? changeLabel;

  /// The formatted share of the value, for example "29.3%".
  final String? shareLabel;
}

class BubblePack extends StatelessWidget {
  const BubblePack({
    required this.items,
    required this.spokenLabel,
    this.height = 240,
    this.emptyLabel,
    super.key,
  });

  final List<BubbleItem> items;

  /// One label with every exact value (AGENTS 6.9).
  final String spokenLabel;
  final double height;

  /// Shown when no item has a positive value.
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final visible = <BubbleItem>[
      for (final item in items)
        if (item.valueMinor > 0) item,
    ];
    if (visible.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            emptyLabel ?? '',
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ),
      );
    }
    return ChartFrame(
      preview: true,
      label: spokenLabel,
      chart: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _BubblePainter(
            items: visible,
            gain: ColorTokensDark.dataHeatGain,
            loss: ColorTokensDark.dataHeatLoss,
            none: ColorTokensDark.dataHeatNone,
            edge: tokens.borderChip,
          ),
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({
    required this.items,
    required this.gain,
    required this.loss,
    required this.none,
    required this.edge,
  });

  final List<BubbleItem> items;
  final Color gain;
  final Color loss;
  final Color none;
  final Color edge;

  static const double _gap = 6;
  static const double _labelMin = 50;
  static const double _threeLinesMin = 64;

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) =>
      oldDelegate.items != items ||
      oldDelegate.gain != gain ||
      oldDelegate.loss != loss ||
      oldDelegate.none != none ||
      oldDelegate.edge != edge;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }
    final sorted = <BubbleItem>[...items]
      ..sort((a, b) => b.valueMinor.compareTo(a.valueMinor));
    final largest = sorted.first.valueMinor.toDouble();
    final maxDiameter = math.min(size.width, size.height) * 0.62;

    // The largest sits at the centre. The rest pack around it; the whole pack
    // shrinks until every bubble fits in the frame.
    List<_Placed>? placed;
    for (var factor = 1.0; factor >= 0.24; factor -= 0.06) {
      placed = _pack(sorted, size, maxDiameter * factor, largest);
      if (placed != null) {
        break;
      }
    }
    if (placed == null) {
      return;
    }

    for (final bubble in placed) {
      final fill = _fill(bubble.item);
      canvas.drawCircle(
        bubble.centre,
        bubble.radius,
        Paint()..color = fill,
      );
      canvas.drawCircle(
        bubble.centre,
        math.max(0, bubble.radius - 0.5),
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      final diameter = bubble.radius * 2;
      if (diameter >= _labelMin) {
        _drawLabel(canvas, bubble.item, bubble.centre, diameter, fill);
      }
    }
  }

  List<_Placed>? _pack(
    List<BubbleItem> sorted,
    Size size,
    double maxDiameter,
    double largest,
  ) {
    final radii = <double>[
      for (final item in sorted)
        maxDiameter / 2 * math.sqrt(item.valueMinor / largest),
    ];
    final placed = <_Placed>[
      _Placed(
        item: sorted.first,
        centre: Offset(size.width / 2, size.height / 2),
        radius: radii.first,
      ),
    ];
    if (!_inside(placed.first, size)) {
      return null;
    }

    for (var index = 1; index < sorted.length; index++) {
      final radius = radii[index];
      final anchor = placed.first.radius;
      var found = false;
      // A spiral around the centre: the angle turns faster than the radius
      // grows, so the next bubble sits near the largest one.
      for (var step = 0; step < 600; step++) {
        final turn = step / 24;
        final distance = anchor + radius + _gap + turn * (radius * 0.45 + _gap);
        final angle = step * 1.15;
        final centre = Offset(
          size.width / 2 + distance * math.cos(angle),
          size.height / 2 + distance * math.sin(angle),
        );
        final candidate = _Placed(
          item: sorted[index],
          centre: centre,
          radius: radius,
        );
        if (!_inside(candidate, size)) {
          continue;
        }
        final clear = placed.every(
          (other) =>
              (other.centre - centre).distance >= other.radius + radius + _gap,
        );
        if (clear) {
          placed.add(candidate);
          found = true;
          break;
        }
      }
      if (!found) {
        return null;
      }
    }
    return placed;
  }

  bool _inside(_Placed bubble, Size size) {
    return bubble.centre.dx - bubble.radius >= 0 &&
        bubble.centre.dx + bubble.radius <= size.width &&
        bubble.centre.dy - bubble.radius >= 0 &&
        bubble.centre.dy + bubble.radius <= size.height;
  }

  Color _fill(BubbleItem item) {
    final change = item.changeMinor;
    if (change == null) {
      return none;
    }
    if (change == 0) {
      return none;
    }
    final intensity = (change.abs() / math.max(item.valueMinor, 1))
        .clamp(0.2, 1.0)
        .toDouble();
    final base = change > 0 ? gain : loss;
    return base.withValues(alpha: 0.35 + 0.65 * intensity);
  }

  void _drawLabel(
    Canvas canvas,
    BubbleItem item,
    Offset centre,
    double diameter,
    Color fill,
  ) {
    // The label keeps 3:1 or more: white on a dark heat fill, ink on a pale one
    // (DESIGN 7.1, Light marks).
    final label = fill.computeLuminance() > 0.35
        ? ColorTokensLight.roleTextPrimary
        : ColorTokensDark.paletteWhite;
    final lines = <(String, TextStyle)>[
      (
        item.label,
        AppText.chartLabel.copyWith(
          color: label,
          fontWeight: FontWeight.w600,
        ),
      ),
      if (item.changeLabel != null && diameter >= _threeLinesMin)
        (item.changeLabel!, AppText.chartAxis.copyWith(color: label)),
      if (item.shareLabel != null && diameter >= _threeLinesMin)
        (item.shareLabel!, AppText.chartAxis.copyWith(color: label)),
    ];
    final painters = <TextPainter>[
      for (final line in lines)
        TextPainter(
          text: TextSpan(text: line.$1, style: line.$2),
          textAlign: TextAlign.center,
          maxLines: 1,
          ellipsis: '…',
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: diameter * 0.82),
    ];
    final height = painters.fold<double>(
      0,
      (sum, painter) => sum + painter.height,
    );
    var y = centre.dy - height / 2;
    for (final painter in painters) {
      painter.paint(
        canvas,
        Offset(centre.dx - painter.width / 2, y),
      );
      y += painter.height;
    }
  }
}

final class _Placed {
  const _Placed({
    required this.item,
    required this.centre,
    required this.radius,
  });

  final BubbleItem item;
  final Offset centre;
  final double radius;
}
