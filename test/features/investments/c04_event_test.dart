// C04 (SPEC 6.7, 9.4; DECISIONS `C04-SCOPE`): the event form.
//
// The type switch changes the fields, Save writes one draft, and a sale above
// the held shares writes nothing.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/investments/event_draft.dart';
import 'package:contour/features/investments/c04_event_editor.dart';
import 'package:contour/features/investments/c04_event_models.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeEventGateway implements InvestmentEventGateway {
  FakeEventGateway({Decimal? held, bool emptySecurities = false})
      : _held = held,
        _securities = emptySecurities
            ? <EventSecurity>[]
            : <EventSecurity>[
                const EventSecurity(
                  id: 's1',
                  symbol: 'NVDA',
                  name: 'NVIDIA',
                  exchange: 'Nasdaq',
                  currencyCode: 'USD',
                ),
              ];

  final Decimal? _held;
  final List<EventSecurity> _securities;
  final List<InvestmentEventDraft> saved = <InvestmentEventDraft>[];
  final List<NewSecurityDraft> created = <NewSecurityDraft>[];

  @override
  Future<EventOptions> loadOptions() async => EventOptions(
        accounts: const <EventAccount>[
          EventAccount(id: 'a1', name: 'Brokerage', currencyCode: 'USD'),
        ],
        securities: List<EventSecurity>.unmodifiable(_securities),
        today: LocalDate(2026, 12, 2),
      );

  @override
  Future<EventSecurity> createSecurity(NewSecurityDraft draft) async {
    created.add(draft);
    final security = EventSecurity(
      id: 's${_securities.length + 1}',
      symbol: draft.symbol,
      name: draft.name,
      exchange: draft.exchange,
      currencyCode: draft.currencyCode,
    );
    _securities.add(security);
    return security;
  }

  @override
  Future<Decimal> heldQuantity({
    required String accountId,
    required String securityId,
    required LocalDate date,
  }) async =>
      _held ?? Decimal.fromInt(5);

  @override
  Future<void> save(InvestmentEventDraft draft) async => saved.add(draft);
}

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _size(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(600, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  testWidgets('the switch changes the fields', (tester) async {
    await _size(tester);
    await tester.pumpWidget(
      _app(
        C04EventEditor(
          gateway: FakeEventGateway(),
          onClose: () {},
          onSaved: () {},
          today: LocalDate(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Purchase'), findsOneWidget);
    expect(find.text('Sale'), findsOneWidget);
    expect(find.text('Dividend'), findsOneWidget);
    expect(find.text('Shares'), findsOneWidget);
    expect(find.text('Price a share'), findsOneWidget);
    expect(find.text('Amount'), findsNothing);

    await tester.tap(find.text('Dividend'));
    await tester.pumpAndSettle();

    expect(find.text('Amount'), findsOneWidget);
    expect(find.text('Shares'), findsNothing);
    expect(find.text('Price a share'), findsNothing);
    expect(find.text('Save dividend'), findsOneWidget);
  });

  testWidgets('a purchase saves its quantity and price', (tester) async {
    await _size(tester);
    final gateway = FakeEventGateway();
    var saved = 0;
    await tester.pumpWidget(
      _app(
        C04EventEditor(
          gateway: gateway,
          onClose: () {},
          onSaved: () => saved += 1,
          today: LocalDate(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'For example 10'),
      '10',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'For example 197.47'),
      '197.47',
    );
    await tester.tap(find.text('Save purchase'));
    await tester.pumpAndSettle();

    expect(gateway.saved, hasLength(1));
    final draft = gateway.saved.single;
    expect(draft.type, InvestmentEventType.buy);
    expect(draft.quantity, Decimal.fromInt(10));
    expect(draft.price, Decimal.parse('197.47'));
    expect(draft.accountId, 'a1');
    expect(draft.securityId, 's1');
    expect(draft.cashEffect.minor, -197470);
    expect(saved, 1);
  });

  testWidgets('a sale above the held shares writes nothing', (tester) async {
    await _size(tester);
    final gateway = FakeEventGateway();
    await tester.pumpWidget(
      _app(
        C04EventEditor(
          gateway: gateway,
          onClose: () {},
          onSaved: () {},
          today: LocalDate(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sale'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'For example 10'),
      '6',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'For example 197.47'),
      '197.47',
    );
    await tester.tap(find.text('Save sale'));
    await tester.pumpAndSettle();

    expect(gateway.saved, isEmpty);
    expect(
      find.text('Enter no more shares than you hold on that date.'),
      findsOneWidget,
    );
  });

  testWidgets('the held quantity is shown for a sale', (tester) async {
    await _size(tester);
    await tester.pumpWidget(
      _app(
        C04EventEditor(
          gateway: FakeEventGateway(),
          onClose: () {},
          onSaved: () {},
          today: LocalDate(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sale'));
    await tester.pumpAndSettle();

    expect(find.textContaining('You hold 5 shares'), findsOneWidget);
  });

  testWidgets('an empty vault creates a security from the form',
      (tester) async {
    await _size(tester);
    final gateway = FakeEventGateway(emptySecurities: true);
    await tester.pumpWidget(
      _app(
        C04EventEditor(
          gateway: gateway,
          onClose: () {},
          onSaved: () {},
          today: LocalDate(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No security recorded yet'), findsOneWidget);

    await tester.tap(find.text('Security'));
    await tester.pumpAndSettle();

    // The empty row opens the new-security sheet.
    await tester.enterText(
      find.widgetWithText(TextField, 'For example NVDA'),
      'NVDA',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'For example NVIDIA'),
      'NVIDIA',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'For example Nasdaq'),
      'Nasdaq',
    );
    await tester.ensureVisible(find.text('Save security'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save security'));
    await tester.pumpAndSettle();

    expect(gateway.created, hasLength(1));
    expect(gateway.created.single.symbol, 'NVDA');
    expect(gateway.created.single.type, 'stock');
    expect(gateway.created.single.assetClass, 'stocks');
    expect(find.text('NVDA · NVIDIA'), findsOneWidget);
  });

  testWidgets('the security picker offers the new-security row',
      (tester) async {
    await _size(tester);
    await tester.pumpWidget(
      _app(
        C04EventEditor(
          gateway: FakeEventGateway(),
          onClose: () {},
          onSaved: () {},
          today: LocalDate(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Security'));
    await tester.pumpAndSettle();

    expect(find.text('New security'), findsOneWidget);
  });
}
