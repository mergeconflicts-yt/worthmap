// C04 (SPEC 9.4; DECISIONS `C04-NEW-SECURITY`): one new security.
//
// A fresh vault has no security, so the event form cannot start. This sheet
// writes the five authored facts the schema needs: symbol, exchange, name,
// currency, type and asset class. Save writes one security; Cancel writes
// nothing.
library;

import 'package:flutter/material.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import '../accounts/account_currency_sheet.dart';
import 'c04_event_models.dart';

/// The sheet content. It is public so a golden can render it directly.
class C04NewSecuritySheet extends StatefulWidget {
  const C04NewSecuritySheet({
    required this.currencyCode,
    required this.onSave,
    required this.onCancel,
    super.key,
  });

  final String currencyCode;
  final ValueChanged<NewSecurityDraft> onSave;
  final VoidCallback onCancel;

  @override
  State<C04NewSecuritySheet> createState() => _C04NewSecuritySheetState();
}

class _C04NewSecuritySheetState extends State<C04NewSecuritySheet> {
  final TextEditingController _symbol = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _exchange = TextEditingController();
  late String _currency = widget.currencyCode;
  String _type = securityTypes.first;
  String _assetClass = defaultAssetClass(securityTypes.first);

  @override
  void dispose() {
    _symbol.dispose();
    _name.dispose();
    _exchange.dispose();
    super.dispose();
  }

  bool get _touched =>
      _symbol.text.trim().isNotEmpty ||
      _name.text.trim().isNotEmpty ||
      _exchange.text.trim().isNotEmpty;

  NewSecurityDraft get _draft => NewSecurityDraft(
        symbol: _symbol.text.trim(),
        name: _name.text.trim(),
        exchange: _exchange.text.trim(),
        currencyCode: _currency,
        type: _type,
        assetClass: _assetClass,
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AppField(
          label: l.c04Symbol,
          semanticLabel: l.c04Symbol,
          hint: l.c04SymbolHint,
          controller: _symbol,
          onChanged: (_) => setState(() {}),
        ),
        const VSpace(Space.l),
        AppField(
          label: l.c04Name,
          semanticLabel: l.c04Name,
          hint: l.c04NameHint,
          controller: _name,
          onChanged: (_) => setState(() {}),
        ),
        const VSpace(Space.l),
        AppField(
          label: l.c04Exchange,
          semanticLabel: l.c04Exchange,
          hint: l.c04ExchangeHint,
          controller: _exchange,
          onChanged: (_) => setState(() {}),
        ),
        const VSpace(Space.l),
        SelectRow(
          name: l.c04Currency,
          value: _currency,
          onTap: _pickCurrency,
          semanticLabel: l.c04Currency,
        ),
        SelectRow(
          name: l.c04SecurityType,
          value: _typeName(l, _type),
          onTap: () => _pickType(l),
          semanticLabel: l.c04SecurityType,
        ),
        SelectRow(
          name: l.c04AssetClass,
          value: _className(l, _assetClass),
          onTap: () => _pickClass(l),
          semanticLabel: l.c04AssetClass,
        ),
        if (_touched && !_draft.isValid) ...<Widget>[
          const VSpace(Space.s),
          Text(
            l.c04NewSecurityInvalid,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
        const VSpace(Space.l),
        AppButton(
          label: l.c04NewSecuritySave,
          onPressed: _draft.isValid ? () => widget.onSave(_draft) : null,
        ),
        const VSpace(Space.s),
        AppButton(
          label: l.c04Cancel,
          variant: AppButtonVariant.ghost,
          onPressed: widget.onCancel,
        ),
      ],
    );
  }

  Future<void> _pickCurrency() async {
    final chosen = await showAccountCurrencySheet(
      context,
      current: _currency,
    );
    if (chosen != null && mounted) {
      setState(() => _currency = chosen);
    }
  }

  Future<void> _pickType(AppLocalizations l) async {
    final chosen = await showAppSheet<String>(
      context,
      title: l.c04SecurityType,
      semanticLabel: l.c04SecurityType,
      children: <Widget>[
        for (final type in securityTypes)
          SelectRow(
            name: _typeName(l, type),
            onTap: () => Navigator.of(context).pop(type),
            semanticLabel: _typeName(l, type),
          ),
      ],
    );
    if (chosen != null && mounted) {
      setState(() {
        _type = chosen;
        // A chosen type moves the class to its default; the person can then
        // change the class (DECISIONS `C04-NEW-SECURITY`).
        _assetClass = defaultAssetClass(chosen);
      });
    }
  }

  Future<void> _pickClass(AppLocalizations l) async {
    final chosen = await showAppSheet<String>(
      context,
      title: l.c04AssetClass,
      semanticLabel: l.c04AssetClass,
      children: <Widget>[
        for (final assetClass in securityAssetClasses)
          SelectRow(
            name: _className(l, assetClass),
            onTap: () => Navigator.of(context).pop(assetClass),
            semanticLabel: _className(l, assetClass),
          ),
      ],
    );
    if (chosen != null && mounted) {
      setState(() => _assetClass = chosen);
    }
  }
}

/// Opens the new-security sheet and returns the draft, or null on Cancel.
Future<NewSecurityDraft?> showC04NewSecurity(
  BuildContext context, {
  required String currencyCode,
}) {
  final l = AppLocalizations.of(context);
  return showAppSheet<NewSecurityDraft>(
    context,
    title: l.c04NewSecurityTitle,
    semanticLabel: l.c04NewSecurityTitle,
    children: <Widget>[
      C04NewSecuritySheet(
        currencyCode: currencyCode,
        onSave: (draft) => Navigator.of(context).pop(draft),
        onCancel: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

/// The visible word for a stored security type (SPEC 9.4).
String _typeName(AppLocalizations l, String type) => switch (type) {
      'stock' => l.c04TypeStock,
      'etf' => l.c04TypeEtf,
      'fund' => l.c04TypeFund,
      'bond' => l.c04TypeBond,
      'gold' => l.c04TypeGold,
      'crypto' => l.c04TypeCrypto,
      'cash' => l.c04TypeCash,
      _ => l.c04TypeOther,
    };

/// The visible word for a stored asset class (SPEC 9.4).
String _className(AppLocalizations l, String assetClass) =>
    switch (assetClass) {
      'stocks' => l.c04ClassStocks,
      'equityEtfs' => l.c04ClassEquityEtfs,
      'mutualFunds' => l.c04ClassMutualFunds,
      'bonds' => l.c04ClassBonds,
      'gold' => l.c04ClassGold,
      'cash' => l.c04ClassCash,
      _ => l.c04ClassOther,
    };
