import 'package:contour/core/money.dart';
import 'package:flutter/material.dart';

import '../components/buttons/app_button.dart';
import '../components/buttons/icon_button.dart';
import '../components/buttons/info_button.dart';
import '../components/controls/icon_segmented_control.dart';
import '../components/controls/menu_title_button.dart';
import '../components/feedback/status_banner.dart';
import '../components/hero/ob_hero.dart';
import '../components/rows/icon_tile.dart';
import '../components/rows/select_row.dart';
import '../components/surfaces/glass_card.dart';
import '../components/surfaces/screen_header.dart';
import '../components/surfaces/widget_slot.dart';
import '../format/money_text.dart';
import '../format/value_presentation.dart';
import '../icons/app_icons.dart';
import '../theme/app_theme.dart';
import '../tokens/space.dart';
import '../typography/app_text.dart';

/// DESIGN 0.5, 10: the gallery entry for the Phase 1 components. Each variant
/// and the hidden-amount state appear here (T05).
class ComponentsGallery extends StatelessWidget {
  const ComponentsGallery({super.key});

  static final Money _amount = Money.fromMinor(412365, Currency.usd);
  static final Money _gain = Money.fromMinor(24680, Currency.usd);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ColoredBox(
      color: tokens.surfacePage,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _heading(context, 'GlassCard'),
            GlassCard(
              title: 'Spending this month',
              meta: 'Jun 2026',
              child: Text(
                'Card body',
                style: AppText.body.copyWith(color: tokens.textPrimary),
              ),
            ),
            const VSpace(Space.l),
            GlassCard(
              variant: GlassCardVariant.stage,
              title: 'Trend',
              titleOpens: true,
              child: Text(
                'Stage body (a chart)',
                style: AppText.body.copyWith(color: tokens.textPrimary),
              ),
            ),
            const VSpace(Space.l),
            GlassCard(
              variant: GlassCardVariant.wide,
              child: Text(
                'Wide body',
                style: AppText.body.copyWith(color: tokens.textPrimary),
              ),
            ),
            const VSpace(Space.l),
            const GlassCard(
              variant: GlassCardVariant.list,
              child: Column(
                children: <Widget>[
                  SelectRow(
                    leading: IconTile(
                      icon: AppIcons.mic,
                      variant: IconTileVariant.neutral,
                    ),
                    name: 'Repeating',
                    line: r'7 payments · 3 changes',
                    value: r'$2,084 a month',
                  ),
                  SelectRow(
                    name: 'Money in',
                    line: r'October · avg $9,267 a month',
                    value: r'$8,200',
                  ),
                ],
              ),
            ),
            const VSpace(Space.xxl),
            _heading(context, 'AppButton'),
            for (final variant in AppButtonVariant.values) ...<Widget>[
              AppButton(
                label: _labelFor(variant),
                variant: variant,
                onPressed: () {},
              ),
              const VSpace(Space.m),
            ],
            AppButton(
              label: 'Ghost with icon',
              variant: AppButtonVariant.ghost,
              icon: AppIcons.filter,
              onPressed: () {},
            ),
            const VSpace(Space.m),
            const AppButton(label: 'Disabled', onPressed: null),
            const VSpace(Space.xxl),
            _heading(context, 'IconButton and InfoButton'),
            const Row(
              children: <Widget>[
                AppIconButton(
                  icon: AppIcons.back,
                  semanticLabel: 'Back',
                ),
                HSpace(Space.m),
                AppIconButton(
                  icon: AppIcons.close,
                  semanticLabel: 'Close',
                  variant: AppIconButtonVariant.onCard,
                ),
                HSpace(Space.m),
                AppIconButton(
                  icon: AppIcons.more,
                  semanticLabel: 'More',
                  variant: AppIconButtonVariant.plain,
                ),
                HSpace(Space.m),
                InfoButton(semanticLabel: 'About this number'),
              ],
            ),
            const VSpace(Space.xxl),
            _heading(context, 'ObHero'),
            ObHero(
              kicker: 'Available · today',
              value: ValueSpec.real(_amount),
              contextLine: 'After bills and set-asides',
              onInfo: () {},
              infoLabel: 'About available',
            ),
            const VSpace(Space.xxl),
            ObHero(
              kicker: 'Available · today',
              value: ValueSpec.real(_amount),
              hidden: true,
            ),
            const VSpace(Space.xxl),
            ObHero(
              kicker: 'Net worth',
              value: ValueSpec.real(Money.fromMinor(12345678900, Currency.usd)),
              variant: ObHeroVariant.detail,
              sideFigures: <HeroSideFigure>[
                HeroSideFigure(
                  value: MoneyText(
                    ValueSpec.real(_gain),
                    style: AppText.numberS.copyWith(color: tokens.stateGain),
                  ),
                  period: 'this month',
                ),
                HeroSideFigure(
                  value: MoneyText(
                    ValueSpec.real(_amount),
                    style: AppText.numberS.copyWith(color: tokens.textPrimary),
                  ),
                  period: 'invested',
                ),
              ],
            ),
            const VSpace(Space.xxl),
            _heading(context, 'Value states'),
            ObHero(
              kicker: 'Estimated',
              value: ValueSpec.estimated(_amount, 'Est.'),
            ),
            const VSpace(Space.l),
            ObHero(
              kicker: 'Expected',
              value: ValueSpec.expected(
                Money.fromMinor(394900, Currency.usd),
                'Expected',
              ),
            ),
            const VSpace(Space.l),
            const ObHero(
              kicker: 'None recorded',
              value: ValueSpec.noneRecorded('None recorded'),
            ),
            const VSpace(Space.l),
            const ObHero(
              kicker: 'Missing',
              value: ValueSpec.missing('Missing since 22 Oct'),
            ),
            const VSpace(Space.m),
            Row(
              children: <Widget>[
                Expanded(
                  child: MoneyText(
                    ValueSpec.estimated(_amount, 'Est.'),
                    style: AppText.numberS.copyWith(color: tokens.textPrimary),
                  ),
                ),
                Expanded(
                  child: MoneyText(
                    const ValueSpec.noneRecorded('None recorded'),
                    style:
                        AppText.numberS.copyWith(color: tokens.textSecondary),
                  ),
                ),
              ],
            ),
            const VSpace(Space.xxl),
            _heading(context, 'ScreenHeader'),
            ScreenHeader(
              title: 'Home',
              dateLine: 'Friday 19 June',
              kicker: 'Home · this month',
              leading: const AppIconButton(
                icon: AppIcons.back,
                semanticLabel: 'Back',
              ),
              actions: const <Widget>[
                AppIconButton(
                  icon: AppIcons.hide,
                  semanticLabel: 'Hide amounts',
                ),
                AppIconButton(
                  icon: AppIcons.inbox,
                  semanticLabel: 'Inbox',
                ),
                AppIconButton(
                  icon: AppIcons.settings,
                  semanticLabel: 'Settings',
                ),
              ],
            ),
            const VSpace(Space.xxl),
            _heading(context, 'StatusBanner'),
            const StatusBanner(
              icon: AppIcons.info,
              title: 'A neutral note',
              body: 'One or two sentences in the primary text colour.',
            ),
            const VSpace(Space.m),
            const StatusBanner(
              icon: AppIcons.wifiOff,
              title: 'Prices from 2 days ago.',
              body: 'You are offline. Values use the last prices.',
              tone: StatusBannerTone.estimate,
            ),
            const VSpace(Space.xxl),
            _heading(context, 'HoldingsCard controls'),
            MenuTitleButton(
              label: 'Holdings',
              semanticLabel: 'Holdings. Opens the group menu.',
              onPressed: () {},
            ),
            const VSpace(Space.s),
            Row(
              children: <Widget>[
                IconSegmentedControl(
                  segments: const <IconSegment>[
                    IconSegment(
                      icon: AppIcons.viewBubbles,
                      semanticLabel: 'Bubbles',
                    ),
                    IconSegment(
                      icon: AppIcons.viewList,
                      semanticLabel: 'List',
                    ),
                    IconSegment(
                      icon: AppIcons.viewTree,
                      semanticLabel: 'Tree',
                    ),
                  ],
                  selectedIndex: 0,
                  onChanged: (_) {},
                  groupLabel: 'Holdings view',
                ),
                const HSpace(Space.xs),
                const AppIconButton(
                  icon: AppIcons.filter,
                  semanticLabel: 'Filter holdings, choices changed',
                  dot: true,
                ),
              ],
            ),
            const VSpace(Space.xxl),
            _heading(context, 'WidgetSlot (editing)'),
            WidgetSlot(
              variant: WidgetSlotVariant.editing,
              toolRow: Text(
                'Widget tools',
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
              child: GlassCard(
                title: 'Spending this month',
                child: Text(
                  'Card body',
                  style: AppText.body.copyWith(color: tokens.textPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _labelFor(AppButtonVariant variant) => switch (variant) {
        AppButtonVariant.primary => 'Primary action',
        AppButtonVariant.neutral => 'Neutral',
        AppButtonVariant.ghost => 'Ghost',
        AppButtonVariant.soft => 'Soft',
        AppButtonVariant.destructive => 'Delete payment',
      };

  Widget _heading(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: Space.s),
        child: Text(
          text.toUpperCase(),
          style:
              AppText.labelCaps.copyWith(color: context.tokens.textSecondary),
          // CR-14: spoken name keeps the original case.
          semanticsLabel: text,
        ),
      );
}
