// X42b (SPEC 6.6, 9.2): the gold and silver form and its save.
//
// Weight x purity x the price per unit gives the value. A missing price is
// Missing, never zero. One save writes the account, the optional anchor and
// the weight-and-price rule in one commit.

import 'dart:convert';

import 'package:contour/app/accounts_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/precious_metal_setup_controller.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

void main() {
  group('the draft', () {
    test('a name, a weight and a purity are required', () {
      final controller = PreciousMetalSetupController(
        gateway: const UnavailablePreciousMetalGateway(),
        today: LocalDate(2026, 10, 13),
      );
      expect(controller.canSave, isFalse);

      controller.setName('Gold');
      expect(controller.canSave, isFalse);

      controller.setWeight('10');
      expect(controller.canSave, isFalse);

      controller.setPurity('0.999');
      expect(controller.canSave, isTrue);
    });

    test('weight x purity x price gives the value today', () {
      final controller = PreciousMetalSetupController(
        gateway: const UnavailablePreciousMetalGateway(),
        today: LocalDate(2026, 10, 13),
      )
        ..setName('Gold')
        ..setWeight('10')
        ..setPurity('0.999')
        ..setPrice('70');

      expect(controller.valueToday!.minor, 69930);
      expect(controller.canSave, isTrue);
    });

    test('a missing price leaves the value Missing', () {
      final controller = PreciousMetalSetupController(
        gateway: const UnavailablePreciousMetalGateway(),
        today: LocalDate(2026, 10, 13),
      )
        ..setName('Silver')
        ..setWeight('100')
        ..setPurity('0.925');

      expect(controller.valueToday, isNull);
      expect(controller.canSave, isTrue);
    });

    test('a zero weight, an out-of-range purity and a bad price block Save',
        () {
      final controller = PreciousMetalSetupController(
        gateway: const UnavailablePreciousMetalGateway(),
        today: LocalDate(2026, 10, 13),
      )
        ..setName('Gold')
        ..setWeight('0')
        ..setPurity('1.5')
        ..setPrice('ten');

      expect(controller.weightInvalid, isTrue);
      expect(controller.purityInvalid, isTrue);
      expect(controller.priceInvalid, isTrue);
      expect(controller.canSave, isFalse);
    });

    test('a zero price is invalid', () {
      final controller = PreciousMetalSetupController(
        gateway: const UnavailablePreciousMetalGateway(),
        today: LocalDate(2026, 10, 13),
      )
        ..setName('Gold')
        ..setWeight('10')
        ..setPurity('0.999')
        ..setPrice('0');

      expect(controller.priceInvalid, isTrue);
      expect(controller.canSave, isFalse);
    });

    test('the unit is stored with the price basis', () {
      final controller = PreciousMetalSetupController(
        gateway: const UnavailablePreciousMetalGateway(),
        today: LocalDate(2026, 10, 13),
      )..setUnit(WeightUnit.ounce);

      expect(controller.unit, WeightUnit.ounce);
      expect(controller.unit.jsonValue, 'oz');
    });
  });

  group('the save', () {
    late Vault vault;
    late CommandRepository commands;
    late AccountRepository repository;
    late SqlAccountsGateway gateway;
    var nextId = 100;
    var nowMs = 1700000000000;
    var operation = 0;

    setUp(() async {
      vault = await Vault.openInMemory(
        cipher: const UnverifiedOpenCipher(),
        keySource: () => 'ff' * 32,
        dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
      );
      commands = CommandRepository(
        db: vault.database,
        clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        newOperationId: () => _id(80 + operation++),
      );
      repository = AccountRepository(
        db: vault.database,
        clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
      gateway = SqlAccountsGateway(
        accounts: repository,
        commands: commands,
        today: () => LocalDate(2026, 10, 13),
        newId: () => _id(nextId++),
      );
      await vault.database.customStatement(
        "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
      );
    });

    tearDown(() async {
      await commands.dispose();
      await vault.close();
    });

    test('writes the account, the anchor and the weight-and-price rule',
        () async {
      final saved = await gateway.createPreciousMetal(
        PreciousMetalSetup(
          name: 'Gold',
          currencyCode: 'USD',
          weight: Decimal.fromInt(10),
          unit: WeightUnit.gram,
          purity: Decimal.parse('0.999'),
          pricePerUnitMinor: 7000,
        ),
      );

      expect(saved.kind, AccountKind.preciousMetal);
      expect(saved.balanceMinor, 69930);

      final row = await vault.database.customSelect(
        'SELECT type, is_liquid, include_in_net_worth FROM accounts '
        'WHERE id = ?',
        variables: <Variable<Object>>[Variable<String>(saved.id)],
      ).getSingle();
      expect(row.data['type'], 'preciousMetal');
      expect(row.data['is_liquid'], 0);
      expect(row.data['include_in_net_worth'], 1);

      final anchor = await vault.database.customSelect(
        'SELECT balance_minor, date FROM balance_anchors '
        'WHERE account_id = ?',
        variables: <Variable<Object>>[Variable<String>(saved.id)],
      ).getSingle();
      expect(anchor.data['balance_minor'], 69930);
      expect(anchor.data['date'], '2026-10-13');

      final rule = await repository.ruleFor(saved.id);
      expect(rule, isNotNull);
      expect(rule!.method, 'weightPrice');
      final parameters =
          jsonDecode(rule.parametersJson) as Map<String, Object?>;
      expect(parameters['weight'], '10');
      expect(parameters['unit'], 'g');
      expect(parameters['purity'], '0.999');
      expect(parameters['pricePerUnitMinor'], 7000);
      expect(parameters['currency'], 'USD');
    });

    test('no price writes no anchor and the value stays Missing', () async {
      final saved = await gateway.createPreciousMetal(
        PreciousMetalSetup(
          name: 'Silver',
          currencyCode: 'USD',
          weight: Decimal.fromInt(100),
          unit: WeightUnit.gram,
          purity: Decimal.parse('0.925'),
        ),
      );

      expect(saved.kind, AccountKind.preciousMetal);
      expect(saved.balanceMinor, isNull);

      final anchors = await vault.database.customSelect(
        'SELECT COUNT(*) AS n FROM balance_anchors WHERE account_id = ?',
        variables: <Variable<Object>>[Variable<String>(saved.id)],
      ).getSingle();
      expect(anchors.data['n'], 0);

      final rule = await repository.ruleFor(saved.id);
      expect(rule, isNotNull);
      expect(rule!.method, 'weightPrice');
      final parameters =
          jsonDecode(rule.parametersJson) as Map<String, Object?>;
      expect(parameters.containsKey('pricePerUnitMinor'), isFalse);
    });
  });
}
