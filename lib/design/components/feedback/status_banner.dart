// DESIGN 6.1, 14.2: `StatusBanner` — a flat tile with an icon and one or two
// sentences. The `info` tone uses the neutral icon; the `estimate` tone uses
// the gold estimate colour on the icon and the title (never an alarm colour).
//
// The banner names a state that affects the numbers on the screen, for example
// the offline prices on X89. It is not tappable; it carries one spoken label
// with both sentences.

import 'package:flutter/material.dart';

import '../../icons/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../tokens/space.dart';
import '../../tokens/tokens.g.dart';
import '../../typography/app_text.dart';

enum StatusBannerTone {
  /// A neutral note.
  info,

  /// SPEC 4.9: an old price or an earlier rate.
  estimate,
}

class StatusBanner extends StatelessWidget {
  const StatusBanner({
    required this.icon,
    required this.title,
    required this.body,
    this.tone = StatusBannerTone.info,
    super.key,
  });

  final AppIconData icon;
  final String title;
  final String body;
  final StatusBannerTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final accent = tone == StatusBannerTone.estimate
        ? tokens.stateEstimate
        : tokens.textSecondary;
    return Semantics(
      container: true,
      label: '$title $body',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(Space.card),
          decoration: BoxDecoration(
            color: tokens.surfaceTile,
            borderRadius: BorderRadius.circular(RadiusTokens.card),
            border: Border.all(
              color: tokens.borderChip,
              width: BorderTokens.hairline,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              AppIcon(data: icon, size: SizeTokens.iconM, color: accent),
              const HSpace(Space.s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppText.bodyStrong.copyWith(color: accent),
                    ),
                    const VSpace(Space.xxs),
                    Text(
                      body,
                      style: AppText.caption.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
