// DESIGN 7.2: `GainBars` — signed values from one zero line.
//
// X43e shows the unrealised gain of each holding, largest first. Positive bars
// run right in the gain hue, negative bars left in the loss hue, on one scale
// for both signs. Each value carries its sign and its glyph. No glow, no
// table (CHART-NO-TABLE); the spoken label keeps every exact value.

import 'package:flutter/widgets.dart';

import '../../core/money.dart';
import '../format/hidden_amounts.dart';
import '../format/money_format.dart';
import '../format/value_presentation.dart';
import '../theme/app_theme.dart';
import '../tokens/space.dart';
import '../typography/app_text.dart';
import 'chart_frame.dart';
import 'chart_tone.dart';
import 'chart_values.dart';

/// One signed value of the gain chart.
class GainBar {
  const GainBar({required this.label, required this.amount});

  final String label;
  final Money amount;
}

/// A list of signed bars from a zero line.
class GainBars extends StatelessWidget {
  const GainBars({
    required this.title,
    required this.period,
    required this.bars,
    this.emptyLabel,
    this.hidden,
    super.key,
  });

  final String title;
  final String period;
  final List<GainBar> bars;
  final String? emptyLabel;
  final bool? hidden;

  @override
  Widget build(BuildContext context) {
    final hiddenNow = HiddenAmountsScope.resolve(context, hidden);
    final tokens = context.tokens;
    final colours = ChartColours.of(context, ChartTone.onStage);
    final label = <String>[
      title,
      period,
      if (bars.isEmpty)
        (emptyLabel ?? '')
      else
        for (final bar in bars)
          '${bar.label} ${chartAmountText(bar.amount, hidden: hiddenNow)}',
    ].where((part) => part.isNotEmpty).join('. ');

    if (bars.isEmpty) {
      return ChartFrame(
        preview: true,
        label: label,
        chart: SizedBox(
          height: 64,
          child: Center(
            child: Text(
              emptyLabel ?? '',
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ),
        ),
      );
    }

    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    var largest = 0;
    for (final bar in bars) {
      final magnitude = bar.amount.minor.abs();
      if (magnitude > largest) {
        largest = magnitude;
      }
    }

    return ChartFrame(
      preview: true,
      label: label,
      chart: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < bars.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : Space.xs),
              child: _row(
                context,
                bars[i],
                largest,
                colours,
                hiddenNow,
                largeText,
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    GainBar item,
    int largest,
    ChartColours colours,
    bool hiddenNow,
    bool largeText,
  ) {
    final tokens = context.tokens;
    final positive = item.amount.minor >= 0;
    final valueText = hiddenNow
        ? amountHiddenLabel
        : '${positive ? '▲' : '▼'} '
            '${formatValueState(
            ValueSpec.real(item.amount),
            sign: SignStyle.always,
            trimZeroFraction: true,
          ).text}';
    final colour = positive ? tokens.stateGain : tokens.stateLoss;
    final barWidget = SizedBox(
      height: 14,
      child: CustomPaint(
        painter: _BarPainter(
          fraction: largest == 0 ? 0 : item.amount.minor.abs() / largest,
          positive: positive,
          zero: colours.chrome.base,
          colour: colours.mark(positive ? ChartMark.gain : ChartMark.loss),
        ),
      ),
    );
    final labelWidget = Text(
      item.label,
      style: AppText.bodyS.copyWith(color: tokens.textPrimary),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final valueWidget = Text(
      valueText,
      textAlign: TextAlign.right,
      style: AppText.numberXS.copyWith(color: colour),
    );
    if (largeText) {
      // 200%: the bar takes its own line under the name and the value.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: labelWidget),
              const HSpace(Space.s),
              valueWidget,
            ],
          ),
          const VSpace(Space.xxs),
          barWidget,
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(flex: 3, child: labelWidget),
        const HSpace(Space.s),
        Expanded(flex: 4, child: barWidget),
        const HSpace(Space.s),
        Expanded(flex: 4, child: valueWidget),
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.fraction,
    required this.positive,
    required this.zero,
    required this.colour,
  });

  final double fraction;
  final bool positive;
  final Color zero;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    // DESIGN 7.2: the visible zero line stays for both signs.
    canvas.drawLine(
      Offset(middle, 0),
      Offset(middle, size.height),
      Paint()
        ..color = zero
        ..strokeWidth = 1,
    );
    final length = (size.width / 2 - 2) * fraction.clamp(0.0, 1.0);
    if (length <= 0) {
      return;
    }
    final rect = Rect.fromLTWH(
      positive ? middle : middle - length,
      size.height / 2 - 2,
      length,
      4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      Paint()..color = colour,
    );
  }

  @override
  bool shouldRepaint(_BarPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.positive != positive ||
      oldDelegate.zero != zero ||
      oldDelegate.colour != colour;
}
