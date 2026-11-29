// DESIGN 6.7 `FactRow`: up to three facts in one row.
//
// Each fact is a `label.caps` name, a `numberS` value and one caption line.
// The value keeps the neutral text colour, or the gain or loss colour when the
// screen marks it as a change. Missing stays the word "Missing" (SPEC 4.9).
library;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../../tokens/space.dart';
import '../../tokens/tokens.g.dart';
import '../../typography/app_text.dart';
import '../interaction/app_interaction.dart';

/// DESIGN 2.4: the colour of a fact value. Neutral for a count or a share;
/// gain or loss for a signed change.
enum FactStripTone { neutral, gain, loss }

/// One fact in a [FactStrip].
class FactStripItem {
  const FactStripItem({
    required this.label,
    required this.value,
    this.meta,
    this.tone = FactStripTone.neutral,
    this.onTap,
    this.semanticLabel,
  }) : assert(onTap == null || semanticLabel != null);

  /// The short name in `label.caps`.
  final String label;

  /// The value, already formatted by the screen.
  final String value;

  /// One caption line under the value.
  final String? meta;

  final FactStripTone tone;

  final VoidCallback? onTap;

  /// The spoken description of a tappable fact (AGENTS 6.9).
  final String? semanticLabel;
}

/// DESIGN 6.7: two to three facts across one row, one column when text is
/// large ([MediaQuery.textScalerOf] scale 1.3 or more).
class FactStrip extends StatelessWidget {
  const FactStrip({required this.items, super.key}) : assert(items.length > 0);

  final List<FactStripItem> items;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    if (largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const VSpace(Space.m),
            _fact(context, items[i]),
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final width = (constraints.maxWidth - Space.xl * (items.length - 1)) /
            items.length;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (var i = 0; i < items.length; i++) ...<Widget>[
              if (i > 0) const HSpace(Space.xl),
              SizedBox(width: width, child: _fact(context, items[i])),
            ],
          ],
        );
      },
    );
  }

  Widget _fact(BuildContext context, FactStripItem item) {
    final tokens = context.tokens;
    final toneColour = switch (item.tone) {
      FactStripTone.neutral => tokens.textPrimary,
      FactStripTone.gain => tokens.stateGain,
      FactStripTone.loss => tokens.stateLoss,
    };
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          item.label.toUpperCase(),
          style: AppText.labelCaps.copyWith(color: tokens.textSecondary),
          semanticsLabel: item.label,
        ),
        const VSpace(Space.xs),
        Text(item.value, style: AppText.numberS.copyWith(color: toneColour)),
        if (item.meta != null) ...<Widget>[
          const VSpace(Space.xxs),
          Text(
            item.meta!,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ],
    );
    if (item.onTap == null) {
      return content;
    }
    return AppInteraction(
      onActivated: item.onTap,
      borderRadius: BorderRadius.circular(RadiusTokens.m),
      child: Semantics(
        label: item.semanticLabel,
        button: true,
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: content,
        ),
      ),
    );
  }
}
