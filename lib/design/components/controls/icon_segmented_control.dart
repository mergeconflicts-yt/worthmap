import 'package:flutter/widgets.dart';

import '../../icons/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../tokens/space.dart';
import '../../tokens/tokens.g.dart';
import '../interaction/app_interaction.dart';

/// DESIGN 6.3, 6.7: one icon choice of an [IconSegmentedControl].
final class IconSegment {
  const IconSegment({required this.icon, required this.semanticLabel});

  final AppIconData icon;

  /// The spoken name, for example "Bubbles".
  final String semanticLabel;
}

/// DESIGN 6.7 `HoldingsCard`: three icon-only view controls, 44 × 44 each.
///
/// The track is `surface.track` with a 1 px `border.chip` edge. The selected
/// segment is a `surface.inverse` circle with a `text.onInverse` icon; the
/// others use `text.control`. The visible height is 44 pt, so every segment
/// keeps a 44 pt target. A spoken group name names the control set.
class IconSegmentedControl extends StatelessWidget {
  const IconSegmentedControl({
    required this.segments,
    required this.selectedIndex,
    required this.onChanged,
    required this.groupLabel,
    super.key,
  })  : assert(segments.length > 1),
        assert(selectedIndex >= 0 && selectedIndex < segments.length);

  final List<IconSegment> segments;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// The spoken group name, for example "Holdings view".
  final String groupLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      label: groupLabel,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.surfaceTrack,
          borderRadius: BorderRadius.circular(RadiusTokens.pill),
          border: Border.all(color: tokens.borderChip),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var index = 0; index < segments.length; index++)
                _Segment(
                  key: ValueKey<String>(segments[index].semanticLabel),
                  segment: segments[index],
                  selected: index == selectedIndex,
                  onPressed: () => onChanged(index),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final IconSegment segment;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      label: segment.semanticLabel,
      selected: selected,
      button: true,
      inMutuallyExclusiveGroup: true,
      excludeSemantics: true,
      child: AppInteraction(
        onActivated: onPressed,
        borderRadius: BorderRadius.circular(SizeTokens.touchMin / 2),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? tokens.surfaceInverse : null,
            shape: BoxShape.circle,
          ),
          child: SizedBox(
            width: SizeTokens.touchMin,
            height: SizeTokens.touchMin,
            child: Center(
              child: AppIcon(
                data: segment.icon,
                size: SizeTokens.iconM,
                color: selected ? tokens.textOnInverse : tokens.textControl,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
