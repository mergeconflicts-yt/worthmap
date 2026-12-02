// SPEC 6.9, 4.4, 4.5; SCREENS X71; DECISIONS `CLOSED-G10`, `CLOSE-SUMMARY`:
// the month summary.
//
// "Save and finish" writes the progress row and one immutable revision
// (`CLOSED-G10`). Only after that commit does the hero say the month is closed.
//
// DECISION-PENDING `X71-TREND`: the reference draws six columns of kept %.
// The design set has no percentage-column chart and `PeriodBarChart` takes
// money, so the trend is one row a month until that chart exists.
library;

import 'package:flutter/material.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'close_summary.dart';
import 'x70_close.dart';

/// X71: the kept summary and the save.
class X71Summary extends StatefulWidget {
  const X71Summary({
    required this.gateway,
    required this.onClose,
    required this.onSaved,
    this.view,
    super.key,
  });

  final CloseScreenGateway gateway;

  /// Close (X): after a save the close stays; Close writes nothing more.
  final VoidCallback onClose;

  /// After a saved close: the caller reloads (Home shows the snapshot row).
  final VoidCallback onSaved;

  /// Test and golden seam: a prepared summary.
  final MonthSummary? view;

  @override
  State<X71Summary> createState() => _X71SummaryState();
}

class _X71SummaryState extends State<X71Summary> {
  MonthSummary? _summary;
  bool _loading = true;
  bool _saving = false;
  bool _saved = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.view != null) {
      _summary = widget.view;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final summary = await widget.gateway.summary();
      final close = await widget.gateway.load();
      if (mounted) {
        setState(() {
          _summary = summary;
          _saved = close?.saved ?? false;
          _loading = false;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.gateway.save();
      if (mounted) {
        setState(() {
          _saving = false;
          _saved = true;
        });
        widget.onSaved();
      }
    } on Object {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final summary = _summary;
    return FormScreen(
      close: AppIconButton(
        icon: AppIcons.close,
        variant: AppIconButtonVariant.onPage,
        semanticLabel: l.x71Close,
        onPressed: widget.onClose,
      ),
      primaryAction: AppButton(
        label: l.x71Save,
        onPressed: summary == null || _saved || _saving ? null : _save,
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.caption)
        else if (summary == null)
          Text(l.x71Unavailable, style: AppText.bodyStrong)
        else ...<Widget>[
          _hero(l, summary),
          _trend(l, summary),
          _facts(l, summary),
          if (_failed)
            Text(
              l.x71SaveFailed,
              style: AppText.caption.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          Text(
            _saved ? l.x71SavedCaption : l.x71Caption,
            style: AppText.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _hero(AppLocalizations l, MonthSummary summary) {
    final month = monthLabel(summary.month);
    final kept = summary.kept;
    final percent = summary.keptPercent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          (_saved ? l.x71ClosedKicker(month) : l.x71Kicker(month))
              .toUpperCase(),
          style: AppText.labelCaps.copyWith(
            color: context.tokens.role(context.section).text,
          ),
        ),
        const VSpace(Space.xs),
        Text(
          kept == null ? l.wealthMissing : formatMoney(kept),
          style: AppText.numberHeroLight,
        ),
        const VSpace(Space.xs),
        Text(
          percent == null
              ? l.x71NoShare
              : summary.previousKeptPercent == null
                  ? l.x71ShareOnly(formatPercent(percent))
                  : l.x71Share(
                      formatPercent(percent),
                      formatPercent(summary.previousKeptPercent!),
                    ),
          style: AppText.body,
        ),
      ],
    );
  }

  Widget _trend(AppLocalizations l, MonthSummary summary) {
    return GlassCard(
      title: l.x71Trend,
      meta: l.x71Months(summary.trend.length),
      child: Column(
        children: <Widget>[
          for (final month in summary.trend)
            SelectRow(
              name: monthLabel(month.month),
              value: month.kept == null
                  ? l.wealthMissing
                  : formatMoney(month.kept!),
              chevron: false,
              semanticLabel: month.kept == null
                  ? '${monthLabel(month.month)}. ${l.wealthMissing}'
                  : '${monthLabel(month.month)}. ${formatMoney(month.kept!)}',
            ),
        ],
      ),
    );
  }

  Widget _facts(AppLocalizations l, MonthSummary summary) {
    final month = monthLabel(summary.month);
    return GlassCard(
      title: month,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x71NetWorth,
            value: summary.netWorth == null
                ? l.wealthMissing
                : formatMoney(summary.netWorth!),
            chevron: false,
          ),
          SelectRow(
            name: l.x71NetWorthChange,
            value: summary.netWorthChange == null
                ? l.wealthMissing
                : formatMoney(summary.netWorthChange!),
            chevron: false,
          ),
          SelectRow(
            name: l.x71Spending,
            value: summary.spent == null
                ? l.wealthMissing
                : summary.limit == null
                    ? formatMoney(summary.spent!)
                    : l.x71OfLimit(
                        formatMoney(summary.spent!),
                        formatMoney(summary.limit!),
                      ),
            chevron: false,
          ),
          SelectRow(
            name: l.x71Largest,
            value: summary.largestCategory == null
                ? l.wealthMissing
                : l.x71LargestValue(
                    summary.largestCategory!.name,
                    formatMoney(summary.largestCategory!.spent),
                  ),
            chevron: false,
          ),
          SelectRow(
            name: l.x71Fees,
            value: summary.feesAndInterest == null
                ? l.wealthMissing
                : formatMoney(summary.feesAndInterest!),
            chevron: false,
          ),
        ],
      ),
    );
  }
}
