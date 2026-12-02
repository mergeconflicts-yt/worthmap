// P4-19 (SPEC 6.2, 6.5; SCREENS X15): the local search read.
//
// One query over the authored rows on this phone. It reads no network and
// writes nothing. Personal text stays in the result objects; nothing is logged
// (AGENTS 2.6).
library;

import 'package:drift/drift.dart';

import '../core/dates.dart';
import '../data/db/app_database.dart';
import '../features/search/search_models.dart';

/// X15: payments, merchants and accounts that match one query.
final class SqlSearchGateway implements SearchGateway {
  SqlSearchGateway({required AppDatabase db, required this.today}) : _db = db;

  final AppDatabase _db;
  final LocalDate Function() today;

  @override
  Future<SearchResults> search(String query) async {
    final text = query.trim();
    final payments = await _payments(text);
    if (text.isEmpty) {
      return SearchResults(query: text, payments: payments);
    }
    return SearchResults(
      query: text,
      payments: payments,
      merchants: await _merchants(text),
      accounts: await _accounts(text),
    );
  }

  Future<List<SearchPayment>> _payments(String text) async {
    final empty = text.isEmpty;
    final like = '%${text.toLowerCase()}%';
    final where = empty
        ? ''
        : " AND (lower(coalesce(t.merchant_name, '')) LIKE ? "
            "OR lower(coalesce(t.note, '')) LIKE ? "
            'OR lower(a.name) LIKE ? '
            "OR lower(coalesce(c.name, '')) LIKE ?)";
    final rows = await _db.customSelect(
      'SELECT t.id, t.date, t.amount_minor, t.currency, t.merchant_name, '
      'a.name AS account_name, c.name AS category_name '
      'FROM transactions t '
      'JOIN accounts a ON a.id = t.account_id '
      'LEFT JOIN categories c ON c.id = t.category_id '
      'WHERE t.deleted_at IS NULL$where '
      'ORDER BY t.date DESC, t.id DESC LIMIT ?',
      variables: <Variable<Object>>[
        if (!empty) ...[
          Variable<String>(like),
          Variable<String>(like),
          Variable<String>(like),
          Variable<String>(like),
        ],
        Variable<int>(empty ? 5 : 20),
      ],
    ).get();
    final fallback = today();
    return <SearchPayment>[
      for (final row in rows)
        SearchPayment(
          id: row.read<String>('id'),
          name: _name(row),
          date: LocalDate.tryParse(row.read<String>('date')) ?? fallback,
          accountName: row.read<String>('account_name'),
          amountMinor: row.read<int>('amount_minor'),
          currencyCode: row.read<String>('currency'),
        ),
    ];
  }

  String _name(QueryRow row) {
    final merchant = row.readNullable<String>('merchant_name')?.trim() ?? '';
    if (merchant.isNotEmpty) {
      return merchant;
    }
    return row.readNullable<String>('category_name') ?? '';
  }

  /// The merchants of the query, with their most used category (SCREENS X15).
  ///
  /// The count covers every recorded payment to the merchant, not only the
  /// list above. A merchant with no category keeps a null category.
  Future<List<SearchMerchant>> _merchants(String text) async {
    final like = '%${text.toLowerCase()}%';
    final rows = await _db.customSelect(
      'SELECT trim(t.merchant_name) AS name, t.category_id AS category_id, '
      'c.name AS category_name, COUNT(*) AS count '
      'FROM transactions t '
      'JOIN accounts a ON a.id = t.account_id '
      'LEFT JOIN categories c ON c.id = t.category_id '
      'WHERE t.deleted_at IS NULL '
      'AND trim(coalesce(t.merchant_name, \'\')) <> \'\' '
      'AND lower(t.merchant_name) LIKE ? '
      'GROUP BY lower(trim(t.merchant_name)), t.category_id '
      'ORDER BY count DESC, lower(trim(t.merchant_name))',
      variables: <Variable<Object>>[Variable<String>(like)],
    ).get();
    final names = <String, String>{};
    final counts = <String, int>{};
    final categories = <String, ({String? id, String? name, int count})>{};
    for (final row in rows) {
      final name = row.read<String>('name');
      final key = name.toLowerCase();
      final count = row.read<int>('count');
      names.putIfAbsent(key, () => name);
      counts[key] = (counts[key] ?? 0) + count;
      final categoryId = row.readNullable<String>('category_id');
      final categoryName = row.readNullable<String>('category_name');
      if (categoryId == null) {
        continue;
      }
      final current = categories[key];
      if (current == null || count > current.count) {
        categories[key] = (id: categoryId, name: categoryName, count: count);
      }
    }
    final merchants = <SearchMerchant>[
      for (final entry in counts.entries)
        SearchMerchant(
          name: names[entry.key]!,
          count: entry.value,
          categoryId: categories[entry.key]?.id,
          categoryName: categories[entry.key]?.name,
        ),
    ]..sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        return byCount != 0 ? byCount : a.name.compareTo(b.name);
      });
    return merchants.take(5).toList(growable: false);
  }

  Future<List<SearchAccountRow>> _accounts(String text) async {
    final rows = await _db.customSelect(
      'SELECT id, name FROM accounts '
      'WHERE deleted_at IS NULL AND lower(name) LIKE ? '
      'ORDER BY name LIMIT 10',
      variables: <Variable<Object>>[
        Variable<String>('%${text.toLowerCase()}%'),
      ],
    ).get();
    return <SearchAccountRow>[
      for (final row in rows)
        SearchAccountRow(
          id: row.read<String>('id'),
          name: row.read<String>('name'),
        ),
    ];
  }
}
