// X89 (SPEC 4.9, 6.7; SCREENS X89; flow F19): the offline price state.
//
// The last price date, the banner that names it, the estimated value and the
// price facts. Today's change is Missing, never +$0. The screen writes
// nothing and makes no network call. The public path is off in this build, so
// the source is a manual price recorded on the phone (DECISIONS `X89-SOURCE`).

import 'package:flutter/material.dart';

import '../../app/portfolio_gateway.dart';
import '../../core/dates.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'portfolio_models.dart';

class X89OfflinePrices extends StatefulWidget {
  const X89OfflinePrices({
    required this.gateway,
    required this.today,
    required this.onBack,
    this.view,
    super.key,
  });

  final PortfolioGateway gateway;
  final LocalDate today;
  final VoidCallback onBack;

  /// Test and golden seam: a prepared view.
  final PortfolioView? view;

  @override
  State<X89OfflinePrices> createState() => _X89OfflinePricesState();
}

class _X89OfflinePricesState extends State<X89OfflinePrices> {
  PortfolioView? _view;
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
      final view = await widget.gateway.load();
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
    final date = view?.priceDate;
    return DetailScreen(
      header: ScreenHeader(
        leading: AppIconButton(
          icon: AppIcons.back,
          semanticLabel: l.paymentsBack,
          onPressed: widget.onBack,
        ),
        title: l.x89Title,
        dateLine: view == null || date == null
            ? null
            : l.x43Subline(
                formatDate(date, DateStyle.short),
                view.mainCurrency.code,
              ),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (_failed || view == null)
          Text(
            l.x89Unavailable,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else if (date == null)
          Text(
            l.x89NoPrices,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else
          ..._body(l, view, date),
      ],
    );
  }

  List<Widget> _body(
    AppLocalizations l,
    PortfolioView view,
    LocalDate date,
  ) {
    final days = _daysBetween(date, widget.today);
    final hidden = HiddenAmountsScope.resolve(context, null);
    // The side figure and the kicker carry "Est."; the number itself has no
    // suffix, as in the X89 reference.
    final value = view.value == null
        ? ValueSpec.missing(l.wealthMissing)
        : ValueSpec.real(wholeMoney(view.value!));
    return <Widget>[
      StatusBanner(
        icon: AppIcons.wifiOff,
        tone: StatusBannerTone.estimate,
        title: l.x89BannerTitle(days),
        body: l.x89BannerBody,
      ),
      const VSpace(Space.card),
      ObHero(
        kicker: l.x89Kicker.toUpperCase(),
        value: value,
        hidden: hidden,
        variant: ObHeroVariant.detail,
        contextLine: l.x89LastPricesLine(
          formatDate(date, DateStyle.short),
        ),
        sideFigures: <HeroSideFigure>[
          HeroSideFigure(
            value: Text(
              l.wealthEstimated,
              style: AppText.bodyStrong.copyWith(
                color: context.tokens.stateEstimate,
              ),
            ),
            period: l.x89LastPricesLabel,
          ),
        ],
      ),
      _prices(l, view, date),
    ];
  }

  Widget _prices(AppLocalizations l, PortfolioView view, LocalDate date) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x89PricesCard,
      meta: l.x89PricesMeta,
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x89Holdings,
            line: l.x89ValuedAtLastPrices,
            chevron: false,
            stackValue: true,
            trailing: Text(
              '${view.heldCount}',
              style: AppText.numberXS.copyWith(color: tokens.textPrimary),
            ),
          ),
          SelectRow(
            name: l.x89Today,
            line: l.x89NoPricesToday,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.wealthMissing,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            ),
          ),
          SelectRow(
            name: l.x89LastPricesRow,
            chevron: false,
            stackValue: true,
            trailing: Text(
              formatDate(date, DateStyle.short),
              style: AppText.body.copyWith(color: tokens.textSecondary),
            ),
          ),
          SelectRow(
            name: l.x89Source,
            line: l.x89ManualSourceLine,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.x89ManualSource,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            ),
          ),
          SelectRow(
            name: l.x89NextUpdate,
            line: l.x89NoUpdateLine,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.x89NoUpdate,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// Whole days from [from] to [to]; zero when they are the same day.
  int _daysBetween(LocalDate from, LocalDate to) {
    final start = DateTime.utc(from.year, from.month, from.day);
    final end = DateTime.utc(to.year, to.month, to.day);
    final days = end.difference(start).inDays;
    return days < 0 ? 0 : days;
  }
}
