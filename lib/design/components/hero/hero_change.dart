// DESIGN 6.7: the change block beside a detail hero number.
//
// Two lines, right aligned: the signed amount in `bodyStrong`, the share in
// `caption`. The share sits on the hero number's baseline and the amount
// floats above it, so the block reads as one figure. The colour states gain or
// loss; a Missing change uses the neutral text colour (SPEC 4.9).
library;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../../typography/app_text.dart';

/// DESIGN 2.4: the state of the change beside the hero number.
enum HeroChangeTone { neutral, gain, loss }

/// DESIGN 6.7: the amount and share that sit beside a hero number.
class HeroChange extends StatelessWidget {
  const HeroChange({
    required this.amount,
    this.share,
    this.tone = HeroChangeTone.neutral,
    super.key,
  });

  /// The signed amount, already formatted for the screen.
  final String amount;

  /// The share of the change, already formatted. Null when Missing.
  final String? share;

  final HeroChangeTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colour = switch (tone) {
      HeroChangeTone.neutral => tokens.textSecondary,
      HeroChangeTone.gain => tokens.stateGain,
      HeroChangeTone.loss => tokens.stateLoss,
    };
    final amountText = Text(
      amount,
      style: AppText.bodyStrong.copyWith(color: colour),
      textAlign: TextAlign.right,
    );
    final shareText = share == null
        ? null
        : Text(
            share!,
            style: AppText.caption.copyWith(color: colour),
            textAlign: TextAlign.right,
          );
    final label = share == null ? amount : '$amount, $share';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: shareText == null
          ? amountText
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              // A Column reports its first child's baseline.
              // [VerticalDirection.up] puts the share at the bottom, so it sets
              // the shared baseline and the amount sits above it.
              verticalDirection: VerticalDirection.up,
              children: <Widget>[shareText, amountText],
            ),
    );
  }
}
