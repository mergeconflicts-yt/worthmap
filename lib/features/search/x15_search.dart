// X15 (SPEC 6.2, 6.5; SCREENS X15): local search.
//
// One field and one result-type row. Results come from this phone only; the
// screen writes nothing and makes no network call. A payment opens X39 when
// the caller supplies the handler.
library;

import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'search_models.dart';

/// X15: the search field, the type chips and the results.
class X15Search extends StatefulWidget {
  const X15Search({
    required this.gateway,
    required this.onBack,
    this.initialQuery = '',
    this.onOpenPayment,
    this.onOpenMerchant,
    this.onOpenAccount,
    super.key,
  });

  final SearchGateway gateway;
  final VoidCallback onBack;
  final String initialQuery;
  final ValueChanged<String>? onOpenPayment;

  /// Opens X36 for the category of a merchant result.
  final ValueChanged<String>? onOpenMerchant;

  /// Opens X41 for an account result.
  final ValueChanged<String>? onOpenAccount;

  @override
  State<X15Search> createState() => _X15SearchState();
}

enum _ResultType { all, payments, merchants, accounts, notes }

class _X15SearchState extends State<X15Search> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialQuery);
  _ResultType _type = _ResultType.all;
  SearchResults _results = const SearchResults();
  var _loading = true;
  var _token = 0;

  @override
  void initState() {
    super.initState();
    _search(widget.initialQuery);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    final token = ++_token;
    setState(() => _loading = true);
    SearchResults results;
    try {
      results = await widget.gateway.search(text);
    } on Object {
      results = SearchResults(query: text);
    }
    if (!mounted || token != _token) {
      return;
    }
    setState(() {
      _results = results;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    return DetailScreen(
      header: ScreenHeader(
        leading: AppIconButton(
          icon: AppIcons.back,
          semanticLabel: l.paymentsBack,
          onPressed: widget.onBack,
        ),
        title: l.x15Title,
        dateLine: _controller.text.trim().isEmpty ? null : _controller.text,
      ),
      children: <Widget>[
        AppField(
          label: l.x15SearchLabel,
          semanticLabel: l.x15SearchLabel,
          hint: l.x15SearchLabel,
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _search,
        ),
        const VSpace(Space.m),
        _chips(l),
        const VSpace(Space.card),
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (_results.isEmpty)
          GlassCard(
            child: Text(
              l.x15Empty,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            ),
          )
        else
          ..._body(l),
        const VSpace(Space.m),
        Text(
          l.x15Caption,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
      ],
    );
  }

  Widget _chips(AppLocalizations l) {
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    return ChipRow(
      wrap: largeText,
      items: <ChipItem>[
        for (final type in _ResultType.values)
          ChipItem(
            label: _typeLabel(l, type),
            semanticLabel: _typeLabel(l, type),
            selected: type == _type,
            onPressed: () => setState(() => _type = type),
          ),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l) {
    final tokens = context.tokens;
    final showPayments = _type == _ResultType.all ||
        _type == _ResultType.payments ||
        _type == _ResultType.notes;
    final showMerchants =
        _type == _ResultType.all || _type == _ResultType.merchants;
    final showAccounts =
        _type == _ResultType.all || _type == _ResultType.accounts;
    return <Widget>[
      if (showMerchants && _results.merchants.isNotEmpty) ...<Widget>[
        GlassCard(
          variant: GlassCardVariant.list,
          title: l.x15MerchantsTitle,
          meta: '${_results.merchants.length}',
          child: Column(
            children: <Widget>[
              for (final merchant in _results.merchants)
                SelectRow(
                  name: merchant.name,
                  line: merchant.categoryName == null
                      ? l.x15MerchantLine(merchant.count)
                      : '${merchant.categoryName} · '
                          '${l.x15MerchantLine(merchant.count)}',
                  chevron: widget.onOpenMerchant != null &&
                      merchant.categoryId != null,
                  semanticLabel: '${merchant.name}. '
                      '${merchant.categoryName ?? ''}',
                  onTap: widget.onOpenMerchant == null ||
                          merchant.categoryId == null
                      ? null
                      : () => widget.onOpenMerchant!(merchant.categoryId!),
                ),
            ],
          ),
        ),
        const VSpace(Space.card),
      ],
      if (showPayments && _results.payments.isNotEmpty) ...<Widget>[
        GlassCard(
          variant: GlassCardVariant.list,
          title: l.x15PaymentsTitle,
          meta: '${_results.payments.length} latest',
          child: Column(
            children: <Widget>[
              for (final payment in _results.payments)
                SelectRow(
                  name:
                      payment.name.isEmpty ? l.x15PaymentsTitle : payment.name,
                  line: '${formatDate(payment.date, DateStyle.short)} · '
                      '${payment.accountName}',
                  chevron: false,
                  trailing: Text(
                    formatMoney(
                      Money.fromMinor(
                        payment.amountMinor,
                        Currency.of(payment.currencyCode),
                      ),
                      sign: SignStyle.negativeOnly,
                      trimZeroFraction: true,
                    ),
                    style: AppText.bodyS.copyWith(color: tokens.textPrimary),
                  ),
                  onTap: widget.onOpenPayment == null
                      ? null
                      : () => widget.onOpenPayment!(payment.id),
                  semanticLabel: widget.onOpenPayment == null
                      ? null
                      : '${payment.name}, ${payment.accountName}',
                ),
            ],
          ),
        ),
        const VSpace(Space.card),
      ],
      if (showAccounts && _results.accounts.isNotEmpty)
        GlassCard(
          variant: GlassCardVariant.list,
          title: l.x15AccountsTitle,
          meta: '${_results.accounts.length}',
          child: Column(
            children: <Widget>[
              for (final account in _results.accounts)
                SelectRow(
                  name: account.name,
                  chevron: widget.onOpenAccount != null,
                  semanticLabel: account.name,
                  onTap: widget.onOpenAccount == null
                      ? null
                      : () => widget.onOpenAccount!(account.id),
                ),
            ],
          ),
        ),
    ];
  }

  String _typeLabel(AppLocalizations l, _ResultType type) => switch (type) {
        _ResultType.all => l.x15ChipAll,
        _ResultType.payments => l.x15ChipPayments,
        _ResultType.merchants => l.x15ChipMerchants,
        _ResultType.accounts => l.x15ChipAccounts,
        _ResultType.notes => l.x15ChipNotes,
      };
}
