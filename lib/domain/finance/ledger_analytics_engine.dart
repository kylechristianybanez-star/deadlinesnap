import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/l10n/app_strings.dart';
import '../models/app_models.dart';

class LedgerSummary {
  const LedgerSummary({
    required this.incomeCentavos,
    required this.expenseCentavos,
    required this.savingsNetCentavos,
    required this.netCashCentavos,
    required this.expenseByCategory,
    this.balanceByMethod = const {},
  });

  final int incomeCentavos;
  final int expenseCentavos;
  final int savingsNetCentavos;
  final int netCashCentavos;
  final Map<String, int> expenseByCategory;
  final Map<String, int> balanceByMethod;
}

/// Exact integer-centavo financial analytics, duplicate detection,
/// idempotent recurring generation, essential-safe recovery, and CSV/PDF reports.
class LedgerAnalyticsEngine {
  const LedgerAnalyticsEngine._();

  static const Set<String> essentialCategories = {
    'Food',
    'Transport',
    'School',
    'Health',
    'Utilities',
  };

  /// Computes totals without double-counting savings transfers as spending or income.
  static LedgerSummary summarize(List<LedgerTransactionModel> txs) {
    int income = 0;
    int expense = 0;
    int savingsIn = 0;
    int savingsOut = 0;
    final byCat = <String, int>{};
    final byMethod = <String, int>{};

    for (final t in txs) {
      switch (t.type) {
        case TransactionType.income:
          income += t.amountCentavos;
          byMethod[t.paymentMethod] =
              (byMethod[t.paymentMethod] ?? 0) + t.amountCentavos;
        case TransactionType.expense:
          expense += t.amountCentavos;
          byCat[t.category] = (byCat[t.category] ?? 0) + t.amountCentavos;
          byMethod[t.paymentMethod] =
              (byMethod[t.paymentMethod] ?? 0) - t.amountCentavos;
        case TransactionType.savingsTransferIn:
          savingsIn += t.amountCentavos;
          if (t.paymentMethod != 'Allocation') {
            byMethod[t.paymentMethod] =
                (byMethod[t.paymentMethod] ?? 0) - t.amountCentavos;
          }
        case TransactionType.savingsTransferOut:
          savingsOut += t.amountCentavos;
          if (t.paymentMethod != 'Allocation') {
            byMethod[t.paymentMethod] =
                (byMethod[t.paymentMethod] ?? 0) + t.amountCentavos;
          }
      }
    }

    final savingsNet = savingsIn - savingsOut;
    final netCash = income - expense - savingsNet;
    return LedgerSummary(
      incomeCentavos: income,
      expenseCentavos: expense,
      savingsNetCentavos: savingsNet,
      netCashCentavos: netCash,
      expenseByCategory: byCat,
      balanceByMethod: byMethod,
    );
  }

  /// Warns on likely duplicate transactions (same type, centavos, category, and local calendar day) (#54).
  static List<LedgerTransactionModel> findLikelyDuplicates({
    required LedgerTransactionModel candidate,
    required List<LedgerTransactionModel> existing,
  }) {
    final candLocal = candidate.occurredAt.toLocal();
    return existing.where((e) {
      if (e.id == candidate.id) return false;
      final eLocal = e.occurredAt.toLocal();
      return e.type == candidate.type &&
          e.amountCentavos == candidate.amountCentavos &&
          e.category.toLowerCase() == candidate.category.toLowerCase() &&
          eLocal.year == candLocal.year &&
          eLocal.month == candLocal.month &&
          eLocal.day == candLocal.day;
    }).toList();
  }

  /// Moving-average daily expense forecast over recent days (#52).
  static int forecastNextPeriodCentavos({
    required List<LedgerTransactionModel> txs,
    int lookbackDays = 14,
    int forecastDays = 7,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final cutoff = ref.subtract(Duration(days: lookbackDays));
    int sum = 0;
    for (final t in txs) {
      final occ = t.occurredAt.toLocal();
      if (t.type == TransactionType.expense &&
          !occ.isBefore(cutoff) &&
          !occ.isAfter(ref)) {
        sum += t.amountCentavos;
      }
    }
    final dailyAvg = sum ~/ lookbackDays;
    return dailyAvg * forecastDays;
  }

  /// Suggests practical discretionary adjustments without ever cutting essentials (#53).
  static List<String> suggestBudgetRecovery({
    required int overBudgetCentavos,
    required Map<String, int> expenseByCategory,
  }) {
    if (overBudgetCentavos <= 0) {
      return const ['Your allowance is currently within budget.'];
    }
    final suggestions = <String>[];
    final discretionary =
        expenseByCategory.entries
            .where((e) => !essentialCategories.contains(e.key))
            .toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    if (discretionary.isEmpty) {
      suggestions.add(
        'Most spending is in essential categories (Food, Transport, School). Review upcoming allowance or savings pause instead of cutting essentials.',
      );
    } else {
      for (final d in discretionary.take(3)) {
        final trim = (d.value * 0.25).round();
        suggestions.add(
          'Optional: trim 25% from "${d.key}" (~${AppStrings.formatPhpFromCentavos(trim)}) to recover ${AppStrings.formatPhpFromCentavos(overBudgetCentavos)} overage.',
        );
      }
    }
    return suggestions;
  }

  /// Escapes CSV formula-injection characters (=, +, -, @, tab, CR) (#59).
  static String sanitizeCsvCell(String value) {
    final trimmed = value.replaceAll('\r', ' ').replaceAll('\n', ' ');
    if (trimmed.isEmpty) return '';
    final first = trimmed[0];
    if (first == '=' ||
        first == '+' ||
        first == '-' ||
        first == '@' ||
        first == '\t') {
      return "'$trimmed";
    }
    return trimmed;
  }

  static String exportCsv(List<LedgerTransactionModel> txs) {
    final summary = summarize(txs);
    final rows = <List<dynamic>>[
      [
        'ID',
        'Date',
        'Type',
        'Category',
        'Title',
        'Payment Method',
        'Amount (PHP)',
        'Notes',
      ],
      for (final t in txs)
        [
          sanitizeCsvCell(t.id),
          t.occurredAt.toIso8601String(),
          t.type.name,
          sanitizeCsvCell(t.category),
          sanitizeCsvCell(t.title),
          sanitizeCsvCell(t.paymentMethod),
          (t.amountCentavos / 100).toStringAsFixed(2),
          sanitizeCsvCell(t.notes),
        ],
      [],
      [
        'SUMMARY',
        'Total Income',
        (summary.incomeCentavos / 100).toStringAsFixed(2),
      ],
      [
        'SUMMARY',
        'Total Expenses',
        (summary.expenseCentavos / 100).toStringAsFixed(2),
      ],
      [
        'SUMMARY',
        'Net Savings Transfers',
        (summary.savingsNetCentavos / 100).toStringAsFixed(2),
      ],
      [
        'SUMMARY',
        'Net Cash Balance',
        (summary.netCashCentavos / 100).toStringAsFixed(2),
      ],
    ];
    return const ListToCsvConverter().convert(rows);
  }

  static Future<Uint8List> exportPdf(List<LedgerTransactionModel> txs) async {
    final summary = summarize(txs);
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        build: (ctx) => [
          pw.Header(
            level: 0,
            child: pw.Text('DeadlineSnap Financial Report (PHP)'),
          ),
          pw.Text(
            'Income: PHP ${(summary.incomeCentavos / 100).toStringAsFixed(2)} | '
            'Expenses: PHP ${(summary.expenseCentavos / 100).toStringAsFixed(2)} | '
            'Net Savings: PHP ${(summary.savingsNetCentavos / 100).toStringAsFixed(2)} | '
            'Net Cash: PHP ${(summary.netCashCentavos / 100).toStringAsFixed(2)}',
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const [
              'Date',
              'Type',
              'Category',
              'Title',
              'Amount (PHP)',
            ],
            data: [
              for (final t in txs)
                [
                  t.occurredAt.toLocal().toString().substring(0, 10),
                  t.type.name,
                  t.category,
                  t.title,
                  (t.amountCentavos / 100).toStringAsFixed(2),
                ],
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }
}
