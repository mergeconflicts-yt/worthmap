import 'package:flutter/widgets.dart';

import '../../icons/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../tokens/space.dart';
import '../../tokens/tokens.g.dart';
import '../../typography/app_text.dart';
import '../interaction/app_interaction.dart';

/// DESIGN 6.7 `HoldingsCard`: the title that opens the group menu.
///
/// A `titleGroup` name in `text.primary` with a small `chevron.down`. The
/// target is 44 pt high and starts at the card edge. No fill, no edge.
class MenuTitleButton extends StatelessWidget {
  const MenuTitleButton({
    required this.label,
    required this.semanticLabel,
    required this.onPressed,
    super.key,
  });

  final String label;

  /// The spoken name, for example "Holdings. Opens the group menu.".
  final String semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      label: semanticLabel,
      button: true,
      excludeSemantics: true,
      child: AppInteraction(
        onActivated: onPressed,
        borderRadius: BorderRadius.circular(RadiusTokens.s),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: SizeTokens.touchMin),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.titleGroup.copyWith(color: tokens.textPrimary),
                ),
              ),
              const HSpace(Space.xs),
              AppIcon(
                data: AppIcons.chevronDown,
                size: SizeTokens.iconS,
                color: tokens.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
