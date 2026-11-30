import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../app/main_currency.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';

/// SPEC 6.1 X01: the Welcome start screen. One required choice (the main
/// currency), Start. No tab bar, no header. No amounts.
///
/// The currency row opens the chooser. Start saves the choice and opens the
/// first-run Home. Without [onStart] (tests and the demo) the debug jump to
/// X03 stays.
class X01Welcome extends StatefulWidget {
  const X01Welcome({
    this.currencyCode = 'USD',
    this.onStart,
    super.key,
  });

  /// The stored or device-region main currency.
  final String currencyCode;

  /// Saves the choice and opens Home. Null keeps the debug jump.
  final Future<void> Function(String code)? onStart;

  @override
  State<X01Welcome> createState() => _X01WelcomeState();
}

class _X01WelcomeState extends State<X01Welcome> {
  late String _code = widget.currencyCode;

  String _name(AppLocalizations l, String code) => switch (code) {
        'EUR' => l.currencyEur,
        'GBP' => l.currencyGbp,
        'JPY' => l.currencyJpy,
        'INR' => l.currencyInr,
        'TWD' => l.currencyTwd,
        _ => l.currencyUsd,
      };

  Future<void> _chooseCurrency() async {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    final role = tokens.role(context.section);
    final chosen = await showAppSheet<String>(
      context,
      title: l.x01CurrencySheetTitle,
      semanticLabel: l.x01CurrencySheetSpoken,
      children: <Widget>[
        for (final code in mainCurrencies)
          Builder(
            builder: (BuildContext sheetContext) => SelectRow(
              name: _name(l, code),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    code,
                    style: AppText.body.copyWith(color: tokens.textSecondary),
                  ),
                  if (code == _code) ...<Widget>[
                    const HSpace(Space.s),
                    AppIcon(
                      data: AppIcons.check,
                      size: SizeTokens.iconM,
                      color: role.text,
                    ),
                  ],
                ],
              ),
              semanticLabel: code == _code
                  ? '${_name(l, code)}. ${l.x01CurrencySelected}'
                  : '${_name(l, code)}. $code',
              onTap: () => Navigator.of(sheetContext).pop(code),
            ),
          ),
      ],
    );
    if (chosen != null && mounted) {
      setState(() => _code = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    final role = tokens.role(context.section);
    final currencyName = '${_name(l, _code)} ($_code)';
    return PageBackground(
      child: ListView(
        padding: EdgeInsets.only(
          // The page owns the status-bar inset (DESIGN 5 safe area).
          top: Space.xxl + MediaQuery.paddingOf(context).top,
          left: Space.page,
          right: Space.page,
          bottom: Space.xxl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // Hero without number (DESIGN 6.7): kicker, title, line.
          Text(
            l.x01Kicker,
            style: AppText.labelCaps.copyWith(color: role.text),
          ),
          const VSpace(Space.s),
          Text(l.x01Title, style: AppText.titleScreen),
          const VSpace(Space.s),
          Text(
            l.x01Line,
            style: AppText.line.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.xl),
          const BrandMark(point: 64),
          const VSpace(Space.xl),
          GlassCard(
            child: Column(
              children: [
                SelectRow(
                  name: l.x01PhoneRowName,
                  line: l.x01PhoneRowLine,
                  chevron: false,
                  leading: const IconTile(icon: AppIcons.phone),
                ),
                SelectRow(
                  name: l.x01EyeRowName,
                  line: l.x01EyeRowLine,
                  chevron: false,
                  leading: const IconTile(icon: AppIcons.show),
                ),
                SelectRow(
                  name: l.x01ShieldRowName,
                  line: l.x01ShieldRowLine,
                  chevron: false,
                  leading: const IconTile(icon: AppIcons.shield),
                ),
              ],
            ),
          ),
          const VSpace(Space.card),
          GlassCard(
            title: l.x01CurrencyCardTitle,
            meta: l.x01CurrencyCardMeta,
            child: SelectRow(
              name: currencyName,
              line: l.x01CurrencyLine,
              value: _code,
              semanticLabel: l.x01CurrencySpoken(currencyName),
              onTap: _chooseCurrency,
            ),
          ),
          const VSpace(Space.card),
          AppButton(
            label: l.x01Start,
            onPressed: () async {
              final onStart = widget.onStart;
              if (onStart != null) {
                await onStart(_code);
                return;
              }
              // Tests and the demo: no settings commit, jump to X03.
              if (kDebugMode) {
                GoRouter.of(context).go('/x03');
              }
            },
          ),
          const VSpace(Space.s),
          Text(
            l.x01Caption,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }
}
