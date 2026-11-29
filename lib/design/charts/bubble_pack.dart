// DESIGN 6.7, 7.2: `BubblePack` — the holdings view of the X43 card.
//
// Area = the value now. Fill = the gain for the period from the `data.heat`
// scale (green up, red down, grey when none), stronger for a larger change.
// A 1 pt inner edge and no shine. Labels sit inside a bubble only where they
// fit; the caller supplies one spoken label with every exact value, so the
// chart is never the only way to read the numbers.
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
  });

  /// A stable identity (the holding symbol).
  final String key;

  /// The text drawn inside the bubble where it fits.
  final String label;

  /// The value now, in minor units. Bubbles are sized by it.
  final int valueMinor;

  /// The signed change for the period, or null when it is Missing.
  final int? changeMinor;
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
            label: ColorTokensDark.paletteWhite,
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
    required this.label,
  });

  final List<BubbleItem> items;
  final Color gain;
  final Color loss;
  final Color none;
  final Color edge;
  final Color label;

  static const double _gap = 6;
  static const double _labelMin = 54;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }
    final sorted = <BubbleItem>[...items]
      ..sort((a, b) => b.valueMinor.compareTo(a.valueMinor));
    final largest = sorted.first.valueMinor.toDouble();
    final maxDiameter = math.min(size.width, size.height) * 0.62;
    final raw = <double>[
      for (final item in sorted)
        maxDiameter * math.sqrt(item.valueMinor / largest),
    ];

    // Rows: put as many bubbles on a line as the width allows.
    final rows = <_Row>[];
    var row = _Row();
    for (var i = 0; i < sorted.length; i++) {
      final diameter = math.min(raw[i], size.width);
      final needed = row.items.isEmpty ? diameter : row.width + _gap + diameter;
      if (row.items.isNotEmpty && needed > size.width) {
        rows.add(row);
        row = _Row();
      }
      row.add(sorted[i], diameter);
    }
    if (row.items.isNotEmpty) {
      rows.add(row);
    }

    final totalHeight = rows.fold<double>(
          0,
          (sum, r) => sum + r.height,
        ) +
        _gap * math.max(0, rows.length - 1);
    final scale = totalHeight > size.height ? size.height / totalHeight : 1.0;

    var y = (size.height - totalHeight * scale) / 2;
    for (final current in rows) {
      final rowWidth = current.width * scale;
      var x = (size.width - rowWidth) / 2;
      final rowHeight = current.height * scale;
      for (var i = 0; i < current.items.length; i++) {
        final diameter = current.diameters[i] * scale;
        final radius = diameter / 2;
        final centre =
            Offset(x + radius, y + (rowHeight - diameter) / 2 + radius);
        final item = current.items[i];
        final fill = _fill(item);
        final circle = Paint()..color = fill;
        canvas.drawCircle(centre, radius, circle);
        canvas.drawCircle(
          centre,
          math.max(0, radius - 0.5),
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        if (diameter >= _labelMin) {
          _drawLabel(canvas, item.label, centre, diameter);
        }
        x += diameter + _gap * scale;
      }
      y += rowHeight + _gap * scale;
    }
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

  void _drawLabel(Canvas canvas, String text, Offset centre, double diameter) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: AppText.caption.copyWith(
          color: label,
          fontWeight: FontWeight.w600,
        ),
      ),
      textAlign: TextAlign.center,
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: diameter * 0.8);
    painter.paint(
      canvas,
      Offset(centre.dx - painter.width / 2, centre.dy - painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) =>
      oldDelegate.items != items ||
      oldDelegate.gain != gain ||
      oldDelegate.loss != loss ||
      oldDelegate.none != none ||
      oldDelegate.edge != edge ||
      oldDelegate.label != label;
}

final class _Row {
  final List<BubbleItem> items = <BubbleItem>[];
  final List<double> diameters = <double>[];
  double width = 0;
  double height = 0;

  void add(BubbleItem item, double diameter) {
    items.add(item);
    diameters.add(diameter);
    width =
        items.length == 1 ? diameter : width + _BubblePainter._gap + diameter;
    height = math.max(height, diameter);
  }
}
