// X48 (SPEC 6.6, 9.2; SCREENS X48; flow F10): one card.
//
// The statement amount and its due date, the minimum, the paying account after
// the payment, the limit used with the new spending, the statement dates and
// the recent charges. It writes nothing. A missing statement shows Missing,
// never zero. A card credit stays positive-owed.
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'owe_models.dart';

class X48Card extends StatefulWidget {
  const X48Card({
    required this.gateway,
    required this.cardId,
    required this.today,
    required this.onBack,
    this.onOpenAccount,
    this.onOpenAllPayments,
    this.onPayCard,
    this.view,
    super.key,
  });

  final OweGateway gateway;
  final String cardId;
  final LocalDate today;
  final VoidCallback onBack;
  final ValueChanged<String>? onOpenAccount;
  final VoidCallback? onOpenAllPayments;

  /// Opens the transfer form (X26).
  final VoidCallback? onPayCard;

  /// Test and golden seam: a prepared view.
  final CardDetailView? view;

  @override
  State<X48Card> createState() => _X48CardState();
}

class _X48CardState extends State<X48Card> {
  CardDetailView? _view;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _view = widget.view;
    if (_view != null) {
      _loading = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final view = await widget.gateway.loadCard(widget.cardId);
      if (!mounted) {
        return;
      }
      setState(() {
        _view = view;
        _loading = false;
        _failed = view == null;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    final view = _view;
    final card = view?.card;
    return DetailScreen(
      header: ScreenHeader(
        leading: AppIconButton(
          icon: AppIcons.back,
          semanticLabel: l.paymentsBack,
          onPressed: widget.onBack,
        ),
        title: card?.name ?? l.x48Title,
        dateLine: card?.institution,
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (_failed || view == null)
          Text(
            l.x48Unavailable,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else
          ..._body(context, l, view),
      ],
    );
  }

  List<Widget> _body(
    BuildContext context,
    AppLocalizations l,
    CardDetailView view,
  ) {
    final card = view.card;
    final currency = Currency.of(_currencyCode);
    final balance = card.balanceMinor;
    return <Widget>[
      ObHero(
        kicker: l.x48Kicker(card.name, _dueShort(l, card)).toUpperCase(),
        value: balance == null
            ? ValueSpec.missing(l.wealthMissing)
            : ValueSpec.real(Money.fromMinor(balance, currency)),
        variant: ObHeroVariant.number,
        contextLine: _heroLine(l, view, currency),
      ),
      _facts(context, l, view, currency),
      _limit(context, l, view, currency),
      _dates(context, l, view, currency),
      _recent(context, l, view),
    ];
  }

  Widget _facts(
    BuildContext context,
    AppLocalizations l,
    CardDetailView view,
    Currency currency,
  ) {
    final card = view.card;
    final close = card.statementCloseDate;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x48FullAmount,
            line: close == null
                ? l.x48NoStatement
                : l.x48StatementOn(formatDate(close, DateStyle.short)),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              card.fullAmountMinor == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(
                      Money.fromMinor(card.fullAmountMinor!, currency),
                    ),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          SelectRow(
            name: l.x48Minimum,
            line: card.dueDate == null
                ? null
                : l.x48DueOn(formatDate(card.dueDate!, DateStyle.short)),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              card.minimumMinor == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(
                      Money.fromMinor(card.minimumMinor!, currency),
                    ),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          if (card.payingAccountName != null)
            SelectRow(
              name: l.x48AfterPayment(card.payingAccountName!),
              semanticLabel: l.x48AfterPayment(card.payingAccountName!),
              stackValue: true,
              onTap:
                  card.payingAccountId == null || widget.onOpenAccount == null
                      ? null
                      : () => widget.onOpenAccount!(card.payingAccountId!),
              trailing: MoneyText(
                card.payingAccountAfterMinor == null
                    ? ValueSpec.missing(l.wealthMissing)
                    : ValueSpec.real(
                        Money.fromMinor(
                          card.payingAccountAfterMinor!,
                          currency,
                        ),
                      ),
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
        ],
      ),
    );
  }

  Widget _limit(
    BuildContext context,
    AppLocalizations l,
    CardDetailView view,
    Currency currency,
  ) {
    final card = view.card;
    final limit = card.limitMinor;
    final used = card.fullAmountMinor ?? card.balanceMinor;
    final share = card.limitUsedShare;
    final left = card.limitLeftMinor;
    return GlassCard(
      title: l.x48LimitUsed,
      meta: share == null ? l.wealthMissing : _percentWhole(share),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            used == null || limit == null
                ? l.wealthMissing
                : l.x48LimitOf(
                    _money(Money.fromMinor(used, currency), currency),
                    _money(Money.fromMinor(limit, currency), currency),
                  ),
            style: AppText.body.copyWith(color: context.tokens.textPrimary),
          ),
          if (card.newSpendingMinor != null) ...<Widget>[
            const VSpace(Space.xxs),
            Text(
              l.x48NewSpending(
                _money(
                  Money.fromMinor(card.newSpendingMinor!, currency),
                  currency,
                ),
              ),
              style: AppText.caption.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ],
          if (left != null) ...<Widget>[
            const VSpace(Space.xxs),
            Text(
              l.x48LimitLeft(
                _money(Money.fromMinor(left, currency), currency),
              ),
              style: AppText.caption.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ],
          const VSpace(Space.s),
          if (used != null && limit != null)
            CapsuleMeter(
              value: used,
              limit: limit,
              spokenLabel: l.x48LimitSpoken(
                _money(Money.fromMinor(used, currency), currency),
                _money(Money.fromMinor(limit, currency), currency),
                share == null ? l.wealthMissing : _percentWhole(share),
                left == null
                    ? l.wealthMissing
                    : l.x48LimitLeft(
                        _money(Money.fromMinor(left, currency), currency),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dates(
    BuildContext context,
    AppLocalizations l,
    CardDetailView view,
    Currency currency,
  ) {
    final card = view.card;
    final close = _nextCloseDate(card, view.today);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SelectRow(
            name: l.x48StatementCloses,
            chevron: false,
            stackValue: true,
            trailing: Text(
              close == null
                  ? l.wealthMissing
                  : formatDate(close, DateStyle.monthYear),
              style: AppText.body.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ),
          SelectRow(
            name: l.x48InterestFees,
            line: l.x48InYear('${view.today.year}'),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              card.feesYearMinor == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(
                      Money.fromMinor(card.feesYearMinor!, currency),
                    ),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          if (card.annualFeeMinor != null)
            SelectRow(
              name: l.x48AnnualFee,
              line: card.annualFeeDate == null
                  ? null
                  : l.x48On(formatDate(card.annualFeeDate!, DateStyle.short)),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                ValueSpec.real(
                  Money.fromMinor(card.annualFeeMinor!, currency),
                ),
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
          SelectRow(
            name: l.x48Instalments,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.x46NoneRecorded,
              style: AppText.body.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ),
          const VSpace(Space.s),
          SelectRow(
            name: l.x48PayCard,
            semanticLabel: l.x48PayCard,
            onTap: widget.onPayCard,
          ),
        ],
      ),
    );
  }

  Widget _recent(
    BuildContext context,
    AppLocalizations l,
    CardDetailView view,
  ) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x41Recent,
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          if (view.recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(
                l.x41RecentNone,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
            ),
          for (final payment in view.recent)
            SelectRow(
              name: payment.merchantName ?? l.x41Recent,
              line: [
                formatDate(payment.date, DateStyle.short),
                if (payment.categoryName != null) payment.categoryName!,
              ].join(' · '),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                ValueSpec.real(
                  Money.fromMinor(
                    payment.amountMinor,
                    Currency.of(payment.currencyCode),
                  ),
                ),
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
          if (view.recent.isNotEmpty)
            SelectRow(
              name: l.x41AllPayments,
              semanticLabel: l.x41AllPayments,
              onTap: widget.onOpenAllPayments,
            ),
        ],
      ),
    );
  }

  String? _heroLine(
    AppLocalizations l,
    CardDetailView view,
    Currency currency,
  ) {
    final card = view.card;
    final full = card.fullAmountMinor;
    final minimum = card.minimumMinor;
    final due = card.dueDate;
    if (full == null) {
      return l.x48NoStatementLine;
    }
    final parts = <String>[
      l.x48FullAmountLine(_money(Money.fromMinor(full, currency), currency)),
      if (minimum != null)
        l.x48MinimumLine(_money(Money.fromMinor(minimum, currency), currency)),
      if (due != null)
        _dueIn(l, due, view.today) ??
            l.x48DueOn(
              formatDate(due, DateStyle.short),
            ),
    ];
    return parts.join('. ');
  }

  String? _dueIn(AppLocalizations l, LocalDate due, LocalDate today) {
    final days = DateTime.utc(due.year, due.month, due.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    if (days == 0) {
      return l.x48DueToday;
    }
    return days > 0 ? l.x48DueInDays(days) : null;
  }

  String _dueShort(AppLocalizations l, CardOwe card) => card.dueDate == null
      ? l.x48NoStatement
      : l.x48DueOn(formatDate(card.dueDate!, DateStyle.short));

  /// The next statement close date from the card's statement day.
  LocalDate? _nextCloseDate(CardOwe card, LocalDate today) {
    // The close date is not stored per card; a statement's close date is the
    // last one. The next close is one month after the newest statement.
    final close = card.statementCloseDate;
    if (close == null) {
      return null;
    }
    final next = DateTime.utc(close.year, close.month + 1, close.day);
    final date = LocalDate(next.year, next.month, next.day);
    return date.compareTo(today) > 0 ? date : null;
  }

  String _percentWhole(Percent value) => formatPercent(value, decimals: 0);

  String _money(Money money, Currency currency) => formatValueState(
        ValueSpec.real(money),
        trimZeroFraction: true,
      ).text;

  /// The app reads one main currency (SPEC 4.4).
  static const String _currencyCode = 'USD';
}
