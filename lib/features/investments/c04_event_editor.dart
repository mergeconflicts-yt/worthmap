// C04 (SPEC 6.7, 9.4; SCREENS X43, X44; DECISIONS `C04-SCOPE`): one recorded
// investment event.
//
// Amount-first is the payment form's rule, not this one: an event needs a
// type, a security and a date before it has a number. The type switch is the
// one control row. Save writes one command; Close writes nothing.
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/investments/event_draft.dart';
import '../../l10n/generated/app_localizations.dart';
import '../accounts/account_date_sheet.dart';
import 'c04_event_models.dart';
import 'c04_new_security_sheet.dart';

/// C04: the event form.
class C04EventEditor extends StatefulWidget {
  const C04EventEditor({
    required this.gateway,
    required this.onClose,
    required this.onSaved,
    this.today,
    this.accountId,
    this.securityId,
    super.key,
  });

  final InvestmentEventGateway gateway;

  /// Close (X): writes nothing.
  final VoidCallback onClose;

  /// Save success: the caller reloads.
  final VoidCallback onSaved;

  /// The local today. Options carry their own when this is null.
  final LocalDate? today;

  /// A preset from the caller (X44 gives its holding).
  final String? accountId;
  final String? securityId;

  @override
  State<C04EventEditor> createState() => _C04EventEditorState();
}

class _C04EventEditorState extends State<C04EventEditor> {
  InvestmentEventType _type = InvestmentEventType.buy;
  EventOptions? _options;
  EventAccount? _account;
  EventSecurity? _security;
  late LocalDate _date = widget.today ?? _localToday();
  final TextEditingController _quantity = TextEditingController();
  final TextEditingController _price = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _fee = TextEditingController();
  final TextEditingController _tax = TextEditingController();
  bool _saving = false;
  InvestmentEventProblem? _problem;
  Decimal? _held;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _quantity.dispose();
    _price.dispose();
    _amount.dispose();
    _fee.dispose();
    _tax.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final options = await widget.gateway.loadOptions();
      if (!mounted) {
        return;
      }
      setState(() {
        _options = options;
        _date = widget.today ?? options.today;
        _account = _initialAccount(options.accounts, widget.accountId);
        _security = _initialSecurity(options.securities, widget.securityId);
      });
      await _refreshHeld();
    } on Object {
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  static EventAccount? _initialAccount(List<EventAccount> values, String? id) {
    if (values.isEmpty) {
      return null;
    }
    for (final value in values) {
      if (value.id == id) {
        return value;
      }
    }
    return values.first;
  }

  static EventSecurity? _initialSecurity(
    List<EventSecurity> values,
    String? id,
  ) {
    if (values.isEmpty) {
      return null;
    }
    for (final value in values) {
      if (value.id == id) {
        return value;
      }
    }
    return values.first;
  }

  Future<void> _refreshHeld() async {
    final account = _account;
    final security = _security;
    if (account == null || security == null) {
      return;
    }
    try {
      final held = await widget.gateway.heldQuantity(
        accountId: account.id,
        securityId: security.id,
        date: _date,
      );
      if (mounted) {
        setState(() => _held = held);
      }
    } on Object {
      // A failed read leaves the held quantity unknown; Save then refuses a
      // sell with a factual message.
      if (mounted) {
        setState(() => _held = null);
      }
    }
  }

  Currency get _currency =>
      Currency.of(_security?.currencyCode ?? _account?.currencyCode ?? 'USD');

  InvestmentEventDraft get _draft => InvestmentEventDraft(
        type: _type,
        accountId: _account?.id ?? '',
        securityId: _security?.id ?? '',
        currency: _currency,
        date: _date,
        quantity: _parseDecimal(_quantity.text) ?? Decimal.zero,
        price: _parseDecimal(_price.text),
        amount: _parseMoney(_amount.text),
        fee: _parseMoney(_fee.text),
        tax: _parseMoney(_tax.text),
      );

  Decimal? _parseDecimal(String text) {
    if (text.trim().isEmpty) {
      return null;
    }
    try {
      return Decimal.parse(text.trim());
    } on Object {
      return null;
    }
  }

  Money? _parseMoney(String text) {
    final value = _parseDecimal(text);
    if (value == null) {
      return null;
    }
    return Money.fromDecimal(value, _currency);
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    setState(() {
      _saving = true;
      _failed = false;
    });
    final draft = _draft;
    final held = _held ?? Decimal.zero;
    final check = checkInvestmentEvent(
      draft: draft,
      today: widget.today ?? _options?.today ?? _localToday(),
      heldOnDate: held,
    );
    if (!check.isValid) {
      setState(() {
        _saving = false;
        _problem = check.problem;
      });
      return;
    }
    try {
      await widget.gateway.save(draft);
      if (mounted) {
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
    final tokens = context.tokens;
    final options = _options;
    return FormScreen(
      close: AppIconButton(
        icon: AppIcons.close,
        variant: AppIconButtonVariant.onPage,
        semanticLabel: l.c04Close,
        onPressed: widget.onClose,
      ),
      primaryAction: AppButton(
        label: _saveLabel(l),
        onPressed: _saving ? null : _save,
      ),
      children: <Widget>[
        Text(l.c04Title, style: AppText.titleScreen),
        SegmentedControl(
          segments: <String>[l.c04Purchase, l.c04Sale, l.c04Dividend],
          selectedIndex: _type.index,
          semanticLabel: l.c04TypeLabel,
          onChanged: (int index) => setState(() {
            _type = InvestmentEventType.values[index];
            _problem = null;
          }),
        ),
        if (options == null)
          Text(l.c04Loading, style: AppText.caption)
        else ...<Widget>[
          _targets(context, l),
          _numbers(context, l),
          if (_type == InvestmentEventType.sell && _held != null)
            Text(
              l.c04Held(_held!.toString(), formatDate(_date, DateStyle.short)),
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          if (_problem != null)
            Text(
              _problemText(l, _problem!),
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          if (_failed)
            Text(
              l.c04SaveFailed,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
        ],
      ],
    );
  }

  Widget _targets(BuildContext context, AppLocalizations l) {
    return GlassCard(
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.c04Account,
            value: _account?.name ?? l.c04NoAccount,
            onTap: _account == null ? null : () => _pickAccount(l),
            semanticLabel: l.c04Account,
          ),
          SelectRow(
            name: l.c04Security,
            value: _security == null
                ? l.c04NoSecurity
                : '${_security!.symbol} · ${_security!.name}',
            // SPEC 9.4, DECISIONS `C04-NEW-SECURITY`: with no security the row
            // opens the new-security sheet, so a fresh vault can start.
            onTap: _security == null
                ? () => _createSecurity(l)
                : () => _pickSecurity(l),
            semanticLabel: l.c04Security,
          ),
          SelectRow(
            name: l.c04Date,
            value: formatDate(_date, DateStyle.monthYear),
            onTap: _pickDate,
            semanticLabel: l.c04Date,
          ),
          SelectRow(
            name: l.c04Currency,
            value: _currency.code,
            chevron: false,
          ),
        ],
      ),
    );
  }

  Widget _numbers(BuildContext context, AppLocalizations l) {
    if (_type == InvestmentEventType.dividend) {
      return GlassCard(
        child: Column(
          children: <Widget>[
            AppField(
              label: l.c04Amount,
              semanticLabel: l.c04Amount,
              hint: l.c04AmountHint,
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() => _problem = null),
            ),
            const VSpace(Space.l),
            _taxField(l),
          ],
        ),
      );
    }
    return GlassCard(
      child: Column(
        children: <Widget>[
          AppField(
            label: l.c04Quantity,
            semanticLabel: l.c04Quantity,
            hint: l.c04QuantityHint,
            controller: _quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _problem = null),
          ),
          const VSpace(Space.l),
          AppField(
            label: l.c04Price,
            semanticLabel: l.c04Price,
            hint: l.c04PriceHint,
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _problem = null),
          ),
          const VSpace(Space.l),
          AppField(
            label: l.c04Fee,
            semanticLabel: l.c04Fee,
            hint: l.c04ZeroHint,
            controller: _fee,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _problem = null),
          ),
          const VSpace(Space.l),
          _taxField(l),
        ],
      ),
    );
  }

  Widget _taxField(AppLocalizations l) {
    return AppField(
      label: l.c04Tax,
      semanticLabel: l.c04Tax,
      hint: l.c04ZeroHint,
      controller: _tax,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() => _problem = null),
    );
  }

  String _saveLabel(AppLocalizations l) => switch (_type) {
        InvestmentEventType.buy => l.c04SavePurchase,
        InvestmentEventType.sell => l.c04SaveSale,
        InvestmentEventType.dividend => l.c04SaveDividend,
      };

  String _problemText(AppLocalizations l, InvestmentEventProblem problem) =>
      switch (problem) {
        InvestmentEventProblem.missingAccount => l.c04ProblemAccount,
        InvestmentEventProblem.missingSecurity => l.c04ProblemSecurity,
        InvestmentEventProblem.futureDate => l.c04ProblemFuture,
        InvestmentEventProblem.quantityNotPositive => l.c04ProblemQuantity,
        InvestmentEventProblem.priceNotPositive => l.c04ProblemPrice,
        InvestmentEventProblem.amountNotPositive => l.c04ProblemAmount,
        InvestmentEventProblem.negativeFee => l.c04ProblemFee,
        InvestmentEventProblem.negativeTax => l.c04ProblemTax,
        InvestmentEventProblem.feesAboveProceeds => l.c04ProblemFeesAbove,
        InvestmentEventProblem.taxAboveAmount => l.c04ProblemTaxAbove,
        InvestmentEventProblem.sellAboveHeld => l.c04ProblemHeld,
      };

  Future<void> _pickAccount(AppLocalizations l) async {
    final options = _options;
    if (options == null) {
      return;
    }
    final chosen = await showAppSheet<EventAccount>(
      context,
      title: l.c04Account,
      semanticLabel: l.c04Account,
      children: <Widget>[
        for (final account in options.accounts)
          SelectRow(
            name: account.name,
            value: account.currencyCode,
            onTap: () => Navigator.of(context).pop(account),
            semanticLabel: account.name,
          ),
      ],
    );
    if (chosen != null && mounted) {
      setState(() {
        _account = chosen;
        _problem = null;
      });
      await _refreshHeld();
    }
  }

  Future<void> _pickSecurity(AppLocalizations l) async {
    final options = _options;
    if (options == null) {
      return;
    }
    final chosen = await showAppSheet<Object>(
      context,
      title: l.c04Security,
      semanticLabel: l.c04Security,
      children: <Widget>[
        for (final security in options.securities)
          SelectRow(
            name: security.symbol,
            line: security.name,
            value: security.currencyCode,
            onTap: () => Navigator.of(context).pop(security),
            semanticLabel: '${security.symbol}. ${security.name}',
          ),
        SelectRow(
          name: l.c04NewSecurityRow,
          onTap: () => Navigator.of(context).pop(_newSecurityMarker),
          semanticLabel: l.c04NewSecurityRow,
        ),
      ],
    );
    if (chosen == null || !mounted) {
      return;
    }
    if (chosen == _newSecurityMarker) {
      await _createSecurity(l);
      return;
    }
    if (chosen is EventSecurity) {
      setState(() {
        _security = chosen;
        _problem = null;
      });
      await _refreshHeld();
    }
  }

  /// Writes one security through the gateway, then reloads the options and
  /// selects it. Cancel writes nothing.
  Future<void> _createSecurity(AppLocalizations l) async {
    final draft = await showC04NewSecurity(
      context,
      currencyCode: _currency.code,
    );
    if (draft == null || !mounted) {
      return;
    }
    try {
      final created = await widget.gateway.createSecurity(draft);
      final options = await widget.gateway.loadOptions();
      if (!mounted) {
        return;
      }
      setState(() {
        _options = options;
        _security = created;
        _problem = null;
      });
      await _refreshHeld();
    } on Object {
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _pickDate() async {
    final chosen = await showAccountDateSheet(
      context,
      initial: _date,
      title: AppLocalizations.of(context).c04Date,
    );
    if (chosen != null && mounted) {
      setState(() {
        _date = chosen;
        _problem = null;
      });
      await _refreshHeld();
    }
  }
}

LocalDate _localToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}

/// A sheet result that asks for the new-security sheet.
const Object _newSecurityMarker = Object();
