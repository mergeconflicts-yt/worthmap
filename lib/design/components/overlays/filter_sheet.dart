import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/section.dart';
import '../../tokens/space.dart';
import '../../tokens/tokens.g.dart';
import '../../typography/app_text.dart';
import '../buttons/app_button.dart';
import '../interaction/app_interaction.dart';
import 'app_sheet.dart';

/// DESIGN 6.7: one choice of a [FilterGroup].
final class FilterChoice {
  const FilterChoice({
    required this.key,
    required this.label,
    this.selected = false,
    this.enabled = true,
  });

  /// A stable identity the caller maps to its own choice.
  final String key;
  final String label;
  final bool selected;

  /// False when the read cannot supply the choice yet: the chip is shown
  /// muted and does not take a press.
  final bool enabled;
}

/// DESIGN 6.7: one labelled group of single-choice chips.
final class FilterGroup {
  const FilterGroup({
    required this.key,
    required this.label,
    required this.choices,
    this.caption,
  });

  final String key;
  final String label;
  final List<FilterChoice> choices;

  /// One line under the chips, for example which choices are not recorded.
  final String? caption;
}

/// DESIGN 6.7: `FilterSheet`. A `label.caps` group of 44 pt choice chips with
/// the selected chip in `surface.inverse` and `text.onInverse`, and a sticky
/// "Done" in `action.neutral.fill`.
///
/// Returns one choice key per group, or null when the sheet is dismissed.
Future<Map<String, String>?> showFilterSheet(
  BuildContext context, {
  required String title,
  required String semanticLabel,
  required List<FilterGroup> groups,
  required String doneLabel,
}) {
  final tokens = context.tokens;
  final section = context.section;
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0x00000000),
    barrierColor: tokens.scrim,
    isDismissible: true,
    useSafeArea: true,
    builder: (context) => SectionScope(
      section: section,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: _FilterSheet(
          title: title,
          semanticLabel: semanticLabel,
          groups: groups,
          doneLabel: doneLabel,
        ),
      ),
    ),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.title,
    required this.semanticLabel,
    required this.groups,
    required this.doneLabel,
  });

  final String title;
  final String semanticLabel;
  final List<FilterGroup> groups;
  final String doneLabel;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Map<String, String> _selected = <String, String>{
    for (final group in widget.groups)
      group.key: group.choices
          .firstWhere(
            (choice) => choice.selected,
            orElse: () => group.choices.first,
          )
          .key,
  };

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: widget.title,
      semanticLabel: widget.semanticLabel,
      footer: AppButton(
        label: widget.doneLabel,
        variant: AppButtonVariant.neutral,
        onPressed: () => Navigator.of(context).pop(_selected),
      ),
      children: <Widget>[
        for (var index = 0; index < widget.groups.length; index++) ...<Widget>[
          if (index > 0) const VSpace(Space.m),
          _Group(
            group: widget.groups[index],
            selectedKey: _selected[widget.groups[index].key],
            onSelected: (key) => setState(
              () => _selected[widget.groups[index].key] = key,
            ),
          ),
        ],
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.group,
    required this.selectedKey,
    required this.onSelected,
  });

  final FilterGroup group;
  final String? selectedKey;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          group.label.toUpperCase(),
          style: AppText.labelCaps.copyWith(color: tokens.textSecondary),
          semanticsLabel: group.label,
        ),
        const VSpace(Space.s),
        Wrap(
          spacing: Space.s,
          runSpacing: Space.xs,
          children: <Widget>[
            for (final choice in group.choices)
              _Choice(
                choice: choice,
                selected: choice.key == selectedKey,
                onPressed: choice.enabled ? () => onSelected(choice.key) : null,
                groupLabel: group.label,
              ),
          ],
        ),
        if (group.caption != null) ...<Widget>[
          const VSpace(Space.xs),
          Text(
            group.caption!,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.choice,
    required this.selected,
    required this.onPressed,
    required this.groupLabel,
  });

  final FilterChoice choice;
  final bool selected;
  final VoidCallback? onPressed;
  final String groupLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = onPressed != null;
    return Semantics(
      label: '${choice.label}, $groupLabel',
      button: true,
      enabled: enabled,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      excludeSemantics: true,
      child: AppInteraction(
        onActivated: onPressed,
        enabled: enabled,
        borderRadius: BorderRadius.circular(RadiusTokens.pill),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? tokens.surfaceInverse : tokens.surfaceTrack,
            borderRadius: BorderRadius.circular(RadiusTokens.pill),
            border: Border.all(
              color: enabled ? tokens.borderChip : tokens.disabled,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: SizeTokens.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.card),
              child: Center(
                child: Text(
                  choice.label,
                  maxLines: 1,
                  softWrap: false,
                  style: AppText.buttonS.copyWith(
                    color: selected
                        ? tokens.textOnInverse
                        : enabled
                            ? tokens.textControl
                            : tokens.disabled,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
