// DESIGN 7.2: the squarified treemap layout.
//
// Areas keep their share of the rectangle, tiles do not overlap, and a
// dominant value takes most of the area. An empty or zero set gives no tiles.

import 'package:contour/design/charts/treemap.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('four equal values fill the rectangle without overlap', () {
    final rects = squarifyRects(
      <double>[25, 25, 25, 25],
      const Rect.fromLTWH(0, 0, 200, 100),
    );

    expect(rects, hasLength(4));
    final area = rects.fold<double>(0, (sum, r) => sum + r.width * r.height);
    expect(area, closeTo(200 * 100, 0.01));
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse);
      }
    }
  });

  test('one value takes the whole rectangle', () {
    final rects = squarifyRects(
      <double>[1],
      const Rect.fromLTWH(0, 0, 200, 100),
    );

    expect(rects, hasLength(1));
    expect(rects.single.width, closeTo(200, 0.01));
    expect(rects.single.height, closeTo(100, 0.01));
  });

  test('a dominant value takes most of the area', () {
    final rects = squarifyRects(
      <double>[90, 10],
      const Rect.fromLTWH(0, 0, 200, 100),
    );

    final first = rects.first.width * rects.first.height;
    expect(first / (200 * 100), closeTo(0.9, 0.001));
  });

  test('no values gives no tiles', () {
    expect(
      squarifyRects(const <double>[], const Rect.fromLTWH(0, 0, 1, 1)),
      isEmpty,
    );
    expect(
      squarifyRects(<double>[0, 0], const Rect.fromLTWH(0, 0, 1, 1)),
      isEmpty,
    );
  });

  test('a zero or negative area is skipped', () {
    final rects = squarifyRects(
      <double>[50, 0, 50],
      const Rect.fromLTWH(0, 0, 200, 100),
    );

    expect(rects, hasLength(2));
  });
}
