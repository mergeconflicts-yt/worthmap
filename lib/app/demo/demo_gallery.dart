// P29 demo menu (debug only). It gives the in-memory demo a starting screen,
// because the tab shell is not mounted (P18-SHELL-MOUNT). Every screen built
// so far is listed here, so one simulator run can open each of them.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';

/// The demo start screen with one card per area and one row per screen.
class DemoGallery extends StatelessWidget {
  const DemoGallery({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return DetailScreen(
      header: ScreenHeader(
        title: l.demoTitle,
        dateLine: l.demoNote,
      ),
      children: <Widget>[
        GlassCard(
          title: l.tabSpending,
          child: Column(
            children: <Widget>[
              _row(context, l.spendingTitle, '/x30'),
              _row(context, l.demoAddPayment, '/x20'),
              _row(context, l.paymentsAllTitle, '/x37'),
              _row(context, l.spendingWhereItGoesTitle, '/x30c'),
              _row(context, l.spendingMoneyInTitle, '/x31'),
              _row(context, l.spendingBudgetTitle, '/x32'),
              _row(context, l.repeatingTitle, '/x34'),
              _row(context, l.rulesTitle, '/x84'),
              _row(context, l.historyTitle, '/c06'),
            ],
          ),
        ),
        GlassCard(
          title: l.tabWealth,
          child: Column(
            children: <Widget>[
              _row(context, l.wealthHeroKicker, '/x40'),
              _row(context, l.x43Title, '/x43'),
              _row(context, l.demoOfflinePrices, '/x89'),
              _row(context, l.x46Title, '/x46'),
              _row(context, l.x49Title, '/x49'),
              _row(context, l.x42Title, '/x42'),
            ],
          ),
        ),
        GlassCard(
          title: l.tabPlan,
          child: Column(
            children: <Widget>[
              _row(context, l.planKicker, '/x50'),
              _row(context, l.x50bTitle, '/x50b'),
            ],
          ),
        ),
        GlassCard(
          title: l.inboxTitle,
          child: Column(
            children: <Widget>[
              _row(context, l.inboxTitle, '/x60'),
              _row(context, l.importTitle, '/x63'),
            ],
          ),
        ),
        GlassCard(
          title: l.x80Title,
          child: Column(
            children: <Widget>[
              _row(context, l.x80Title, '/x80'),
              _row(context, l.x86Title, '/x86'),
            ],
          ),
        ),
        GlassCard(
          child: Column(
            children: <Widget>[
              _row(context, l.demoHome, '/x03'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, String label, String path) {
    return SelectRow(
      name: label,
      onTap: () => GoRouter.of(context).push(path),
      semanticLabel: label,
    );
  }
}
