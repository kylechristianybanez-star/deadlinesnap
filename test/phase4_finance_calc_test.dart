import 'package:deadlinesnap/domain/calculator/safe_calculator_engine.dart';
import 'package:deadlinesnap/domain/finance/ledger_analytics_engine.dart';
import 'package:deadlinesnap/domain/models/app_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Exact Centavo Finance & Ledger Analytics', () {
    test(
      'Money.tryParse handles exact PHP centavos and rejects invalid precision',
      () {
        expect(Money.tryParse('₱1,234.50')?.centavos, 123450);
        expect(Money.tryParse('50')?.centavos, 5000);
        expect(Money.tryParse('12.345'), isNull); // >2 decimal places rejected
        expect(Money.tryParse('abc'), isNull);
      },
    );

    test('Transfers never double-count as spending or income', () {
      final now = DateTime.utc(2026, 12, 4);
      final txs = [
        LedgerTransactionModel(
          id: '1',
          title: 'Weekly Allowance',
          type: TransactionType.income,
          amountCentavos: 200000, // ₱2,000.00
          category: 'Allowance',
          paymentMethod: 'Cash',
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
        LedgerTransactionModel(
          id: '2',
          title: 'Lunch',
          type: TransactionType.expense,
          amountCentavos: 12550, // ₱125.50
          category: 'Food',
          paymentMethod: 'Cash',
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
        LedgerTransactionModel(
          id: '3',
          title: 'Save to Emergency',
          type: TransactionType.savingsTransferIn,
          amountCentavos: 50000, // ₱500.00
          category: 'Savings',
          paymentMethod: 'Allocation',
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final s = LedgerAnalyticsEngine.summarize(txs);
      expect(s.incomeCentavos, 200000);
      expect(s.expenseCentavos, 12550);
      expect(s.savingsNetCentavos, 50000);
      expect(s.netCashCentavos, 200000 - 12550 - 50000);
    });

    test('Duplicate detector flags matching amount/category/day', () {
      final now = DateTime(2026, 12, 4, 12, 0);
      final existing = [
        LedgerTransactionModel(
          id: 'e1',
          title: 'Jeepney',
          type: TransactionType.expense,
          amountCentavos: 1300,
          category: 'Transport',
          paymentMethod: 'Cash',
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final candidate = LedgerTransactionModel(
        id: 'e2',
        title: 'Jeepney 2',
        type: TransactionType.expense,
        amountCentavos: 1300,
        category: 'Transport',
        paymentMethod: 'Cash',
        occurredAt: now.add(const Duration(hours: 1)),
        createdAt: now,
        updatedAt: now,
      );
      expect(
        LedgerAnalyticsEngine.findLikelyDuplicates(
          candidate: candidate,
          existing: existing,
        ).length,
        1,
      );
    });

    test('CSV export neutralizes formula-injection cells', () {
      expect(
        LedgerAnalyticsEngine.sanitizeCsvCell('=SUM(A1:A2)'),
        "'=SUM(A1:A2)",
      );
      expect(LedgerAnalyticsEngine.sanitizeCsvCell('+cmd'), "'+cmd");
      expect(LedgerAnalyticsEngine.sanitizeCsvCell('@alert'), "'@alert");
      expect(
        LedgerAnalyticsEngine.sanitizeCsvCell('Normal Lunch'),
        'Normal Lunch',
      );
    });

    test('Budget recovery protects essential categories', () {
      final suggestions = LedgerAnalyticsEngine.suggestBudgetRecovery(
        overBudgetCentavos: 10000,
        expenseByCategory: {'Food': 80000, 'Transport': 40000},
      );
      expect(suggestions.first.toLowerCase(), contains('essential'));
    });
  });

  group('Safe Calculator, Unit Converter & Expense Split', () {
    test('Calculator honors precedence, parentheses, scientific trig/logs, and errors', () {
      expect(SafeCalculatorEngine.evaluate('2 + 3 * 4').value, 14);
      expect(SafeCalculatorEngine.evaluate('(2 + 3) * 4').value, 20);
      expect(SafeCalculatorEngine.evaluate('2^3^2').value, 512);
      expect(SafeCalculatorEngine.evaluate('5!').value, 120);
      expect(
        SafeCalculatorEngine.evaluate('sin(30)', degrees: true).value,
        closeTo(0.5, 1e-9),
      );
      expect(
        SafeCalculatorEngine.evaluate('log(1000)').value,
        closeTo(3, 1e-9),
      );
      expect(SafeCalculatorEngine.evaluate('sqrt(16)').value, 4);

      expect(SafeCalculatorEngine.evaluate('10 / 0').isOk, isFalse);
      expect(SafeCalculatorEngine.evaluate('sqrt(-4)').isOk, isFalse);
      expect(SafeCalculatorEngine.evaluate('ln(0)').isOk, isFalse);
      expect(SafeCalculatorEngine.evaluate('2 + (3').isOk, isFalse);
    });

    test('Split & Save extracts additive items cleanly', () {
      final items = SafeCalculatorEngine.splitAdditiveCentavos(
        '120 + 45.50 + 30',
      );
      expect(items?.map((m) => m.centavos).toList(), [12000, 4550, 3000]);
    });

    test('ExpenseSplitCalculator preserves exact centavo sum invariance', () {
      final shares = ExpenseSplitCalculator.splitEqual(
        totalCentavos: 10000, // ₱100.00 / 3
        peopleCount: 3,
      );
      expect(shares, [3334, 3333, 3333]);
      expect(shares.fold<int>(0, (a, b) => a + b), 10000);
    });

    test('UnitConverter converts temperature and length accurately', () {
      expect(
        UnitConverterEngine.convert(
          category: 'Temperature',
          fromUnit: 'C',
          toUnit: 'F',
          value: 100,
        ),
        closeTo(212, 1e-6),
      );
      expect(
        UnitConverterEngine.convert(
          category: 'Length',
          fromUnit: 'km',
          toUnit: 'm',
          value: 2.5,
        ),
        closeTo(2500, 1e-6),
      );
    });
  });
}
