// SYSTEM_DESIGN 7: the decimal fractional-power kernel.
//
// The `decimal` package raises only to integer powers. The return engine
// checks ln, exp and fractional powers against high-precision reference
// values. No `dart:math` and no `double`.

import 'package:contour/domain/returns/decimal_math.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void _expectClose(
  Decimal actual,
  String expected, {
  String tolerance = '1e-30',
}) {
  final target = Decimal.parse(expected);
  final difference = (actual - target).abs();
  expect(
    difference <= Decimal.parse(tolerance),
    isTrue,
    reason: 'expected $expected, got $actual',
  );
}

void main() {
  test('natural logarithm', () {
    _expectClose(
      decimalLn(Decimal.parse('2')),
      '0.693147180559945309417232121458176568',
    );
    _expectClose(decimalLn(Decimal.one), '0');
    _expectClose(
      decimalLn(Decimal.parse('10')),
      '2.302585092994045684017991454684364208',
    );
  });

  test('exponential', () {
    _expectClose(
      decimalExp(Decimal.one),
      '2.718281828459045235360287471352662498',
    );
    _expectClose(decimalExp(Decimal.zero), '1');
    _expectClose(
      decimalExp(Decimal.parse('0.5')),
      '1.648721270700128146848650787814163571',
    );
    _expectClose(
      decimalExp(Decimal.parse('0.1')),
      '1.105170918075647624811707826490246668',
    );
  });

  test('fractional powers', () {
    _expectClose(
      decimalPow(Decimal.parse('1.21'), Decimal.parse('0.5')),
      '1.1',
    );
    _expectClose(
      decimalPow(Decimal.fromInt(2), Decimal.parse('0.5')),
      '1.414213562373095048801688724209698079',
    );
    _expectClose(
      decimalPow(Decimal.parse('1.21'), Decimal.parse('0.499954')),
      '1.099990354652091656921800873437',
    );
    _expectClose(decimalPow(Decimal.parse('1.1'), Decimal.fromInt(2)), '1.21');
    expect(decimalPow(Decimal.zero, Decimal.fromInt(2)), Decimal.zero);
    expect(decimalPow(Decimal.parse('7'), Decimal.zero), Decimal.one);
  });

  test('a non-positive base is a programmer error', () {
    expect(
      () => decimalLn(Decimal.zero),
      throwsArgumentError,
    );
    expect(
      () => decimalPow(Decimal.zero, Decimal.zero),
      throwsArgumentError,
    );
    expect(
      () => decimalPow(Decimal.parse('-1'), Decimal.one),
      throwsArgumentError,
    );
  });
}
