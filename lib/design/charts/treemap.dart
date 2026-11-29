// DESIGN 6.7, 7.2: `Treemap` — the tree view of the X43 holdings card.
//
// Squarified: area = the value now, fill = the gain for the period from the
// `data.heat` scale, strongest for a larger change. Labels sit inside a tile
// only where they fit. Tiles are not targets: `TREE-TARGETS` keeps the List
// as the accessible path, so a small tile is allowed and every value is in
// the one spoken label.
//
// Geometry may use `double` (AGENTS 12 allows it in `lib/design/charts/`);
// the values themselves stay integer minor units.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../tokens/tokens.g.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';

/// One tile: a holding, its value and its signed change for the period.
final class TreemapItem {
  const TreemapItem({
    required this.key,
    required this.label,
    required this.valueMinor,
    this.changeMinor,
  });

  final String key;
  final String label;
  final int valueMinor;
  final int? changeMinor;
}

class Treemap extends StatelessWidget {
  const Treemap({
    required this.items,
    required this.spokenLabel,
    this.height = 220,
    this.emptyLabel,
    super.key,
  });

  final List<TreemapItem> items;

  /// One label with every exact value (AGENTS 6.9).
  final String spokenLabel;
  final double height;
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final visible = <TreemapItem>[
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
          painter: _TreemapPainter(
            items: visible,
            gain: ColorTokensDark.dataHeatGain,
            loss: ColorTokensDark.dataHeatLoss,
            none: ColorTokensDark.dataHeatNone,
            label: tokens.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// DESIGN 7.2: the squarified rectangles for [values] inside [rect].
///
/// The values are taken in descending area order (the squarified algorithm
/// needs it); the result is in the same order. The caller keeps its own order
/// for labels. An empty list or a non-positive total gives an empty result.
List<Rect> squarifyRects(List<double> values, Rect rect) {
  if (values.isEmpty || rect.width <= 0 || rect.height <= 0) {
    return const <Rect>[];
  }
  final total = values.fold<double>(0, (sum, value) => sum + value);
  if (total <= 0) {
    return const <Rect>[];
  }
  final scale = rect.width * rect.height / total;
  final areas = <double>[
    for (final value in values)
      if (value > 0) value * scale,
  ];
  final out = <Rect>[];
  _layout(areas, rect, out);
  return out;
}

void _layout(List<double> areas, Rect rect, List<Rect> out) {
  if (areas.isEmpty || rect.width <= 0 || rect.height <= 0) {
    return;
  }
  final side = math.min(rect.width, rect.height);
  var taken = 0;
  var best = double.infinity;
  var rowArea = 0.0;
  while (taken < areas.length) {
    final nextArea = rowArea + areas[taken];
    final ratio = _worst(areas.sublist(0, taken + 1), nextArea, side);
    if (taken > 0 && ratio > best) {
      break;
    }
    best = ratio;
    rowArea = nextArea;
    taken++;
  }
  final row = areas.sublist(0, taken);
  final rest = areas.sublist(taken);
  final thickness = rowArea / side;
  if (rect.width >= rect.height) {
    var y = rect.top;
    for (final area in row) {
      final height = area / thickness;
      out.add(Rect.fromLTWH(rect.left, y, thickness, height));
      y += height;
    }
    _layout(
      rest,
      Rect.fromLTWH(
        rect.left + thickness,
        rect.top,
        rect.width - thickness,
        rect.height,
      ),
      out,
    );
  } else {
    var x = rect.left;
    for (final area in row) {
      final width = area / thickness;
      out.add(Rect.fromLTWH(x, rect.top, width, thickness));
      x += width;
    }
    _layout(
      rest,
      Rect.fromLTWH(
        rect.left,
        rect.top + thickness,
        rect.width,
        rect.height - thickness,
      ),
      out,
    );
  }
}

double _worst(List<double> row, double rowArea, double side) {
  if (row.isEmpty || rowArea <= 0 || side <= 0) {
    return double.infinity;
  }
  final small = row.reduce(math.min);
  final large = row.reduce(math.max);
  final side2 = side * side;
  final area2 = rowArea * rowArea;
  return math.max(side2 * large / area2, area2 / (side2 * small));
}

class _TreemapPainter extends CustomPainter {
  _TreemapPainter({
    required this.items,
    required this.gain,
    required this.loss,
    required this.none,
    required this.label,
  });

  final List<TreemapItem> items;
  final Color gain;
  final Color loss;
  final Color none;
  final Color label;

  static const double _gap = 2;
  static const double _labelWidth = 30;
  static const double _labelHeight = 16;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }
    // Squarify needs the largest first; keep the caller's order for nothing
    // here because the label is the caller's spoken name.
    final order = List<int>.generate(items.length, (index) => index)
      ..sort((a, b) => items[b].valueMinor.compareTo(items[a].valueMinor));
    final sorted = <TreemapItem>[for (final index in order) items[index]];
    final rects = squarifyRects(
      <double>[for (final item in sorted) item.valueMinor.toDouble()],
      Rect.fromLTWH(0, 0, size.width, size.height),
    );
    for (var i = 0; i < rects.length && i < sorted.length; i++) {
      final tile = rects[i].deflate(_gap);
      if (tile.width <= 0 || tile.height <= 0) {
        continue;
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(tile, const Radius.circular(4)),
        Paint()..color = _fill(sorted[i]),
      );
      if (tile.width >= _labelWidth && tile.height >= _labelHeight) {
        _drawLabel(canvas, sorted[i].label, tile);
      }
    }
  }

  Color _fill(TreemapItem item) {
    final change = item.changeMinor;
    if (change == null || change == 0) {
      return none;
    }
    final intensity = (change.abs() / math.max(item.valueMinor, 1))
        .clamp(0.2, 1.0)
        .toDouble();
    final base = change > 0 ? gain : loss;
    return base.withValues(alpha: 0.35 + 0.65 * intensity);
  }

  void _drawLabel(Canvas canvas, String text, Rect tile) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: AppText.caption.copyWith(
          color: label,
          fontWeight: FontWeight.w600,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: tile.width - 8);
    painter.paint(
      canvas,
      Offset(
        tile.left + (tile.width - painter.width) / 2,
        tile.top + (tile.height - painter.height) / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_TreemapPainter oldDelegate) =>
      oldDelegate.items != items ||
      oldDelegate.gain != gain ||
      oldDelegate.loss != loss ||
      oldDelegate.none != none ||
      oldDelegate.label != label;
}
