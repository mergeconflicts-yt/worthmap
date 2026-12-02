// DESIGN 6.4: `SearchField`, the lean search entry under a tab title.
//
// One 44 pt pill: a small search glyph and a secondary placeholder. It opens
// the search screen; the field itself writes nothing (SCREENS X10, X15). The
// heavier `GlassCard` row was the earlier shape; a field is what the reference
// draws.
library;

import 'package:flutter/widgets.dart';

import '../../icons/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../tokens/space.dart';
import '../../tokens/tokens.g.dart';
import '../../typography/app_text.dart';
import '../interaction/app_interaction.dart';

class SearchField extends StatelessWidget {
  const SearchField({
    required this.hint,
    required this.semanticLabel,
    required this.onPressed,
    super.key,
  });

  /// The placeholder, for example "Search".
  final String hint;

  /// The spoken name. It replaces the visible text, so nothing is read twice.
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = onPressed != null;
    return Semantics(
      label: semanticLabel,
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      child: AppInteraction(
        onActivated: onPressed,
        enabled: enabled,
        borderRadius: BorderRadius.circular(RadiusTokens.pill),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surfaceTrack,
            borderRadius: BorderRadius.circular(RadiusTokens.pill),
            border: Border.all(color: tokens.borderChip),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: SizeTokens.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.card),
              child: Row(
                children: <Widget>[
                  AppIcon(
                    data: AppIcons.search,
                    size: SizeTokens.iconS,
                    color: tokens.iconSecondary,
                  ),
                  const HSpace(Space.s),
                  Expanded(
                    child: Text(
                      hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
