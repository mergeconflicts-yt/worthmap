// P4-19 (SPEC 6.2, 6.5; SCREENS X15): local search.
//
// One read over the records on this phone: payments, merchants, accounts and
// notes. The screen writes nothing and makes no network call. A Missing value
// stays Missing (SPEC 4.3).
library;

import '../../core/dates.dart';

/// One payment result.
final class SearchPayment {
  const SearchPayment({
    required this.id,
    required this.name,
    required this.date,
    required this.accountName,
    required this.amountMinor,
    required this.currencyCode,
  });

  final String id;

  /// The merchant text, the category name, or empty when neither exists.
  final String name;
  final LocalDate date;
  final String accountName;
  final int amountMinor;
  final String currencyCode;
}

/// One merchant result.
final class SearchMerchant {
  const SearchMerchant({
    required this.name,
    required this.count,
    this.categoryId,
    this.categoryName,
  });

  final String name;

  /// The number of recorded payments to this merchant.
  final int count;

  /// The most used category of the merchant's payments, or null.
  final String? categoryId;
  final String? categoryName;
}

/// One account result.
final class SearchAccountRow {
  const SearchAccountRow({required this.id, required this.name});

  final String id;
  final String name;
}

/// The result of one query.
final class SearchResults {
  const SearchResults({
    this.query = '',
    this.payments = const <SearchPayment>[],
    this.merchants = const <SearchMerchant>[],
    this.accounts = const <SearchAccountRow>[],
  });

  final String query;
  final List<SearchPayment> payments;
  final List<SearchMerchant> merchants;
  final List<SearchAccountRow> accounts;

  bool get isEmpty => payments.isEmpty && merchants.isEmpty && accounts.isEmpty;
}

/// The search port. Reads only.
abstract interface class SearchGateway {
  Future<SearchResults> search(String query);
}

/// The release default until the vault composition supplies the read.
final class UnavailableSearchGateway implements SearchGateway {
  const UnavailableSearchGateway();

  @override
  Future<SearchResults> search(String query) async =>
      SearchResults(query: query);
}
