import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';
import '../../domain/finance/ledger_analytics_engine.dart';
import '../../domain/models/app_models.dart';

const _uuid = Uuid();

/// Reusable confirmed transaction editor used by ExpenseSnap (#42),
/// Income Tracker (#43), Duplicate Expense Detector (#54), and Calculator links (#73-#75).
Future<bool> showConfirmedTransactionDialog({
  required BuildContext context,
  required WidgetRef ref,
  TransactionType initialType = TransactionType.expense,
  int? initialCentavos,
  String? initialTitle,
  String? initialCategory,
  String? initialNotes,
}) async {
  final titleCtrl = TextEditingController(text: initialTitle ?? '');
  final amountCtrl = TextEditingController(
    text: initialCentavos != null
        ? (initialCentavos / 100).toStringAsFixed(2)
        : '',
  );
  final notesCtrl = TextEditingController(text: initialNotes ?? '');
  TransactionType type = initialType;
  String category =
      initialCategory ??
      (initialType == TransactionType.income ? 'Allowance' : 'Food');
  String method = 'Cash';
  DateTime occurredAt = DateTime.now();

  final categories = [
    'Food',
    'Transport',
    'School',
    'Health',
    'Utilities',
    'Entertainment',
    'Allowance',
    'Stipend',
    'Other',
  ];

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Confirm Record'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<TransactionType>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(
                    value: TransactionType.expense,
                    child: Text('Expense'),
                  ),
                  DropdownMenuItem(
                    value: TransactionType.income,
                    child: Text('Income / Allowance'),
                  ),
                ],
                onChanged: (v) =>
                    setS(() => type = v ?? TransactionType.expense),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Purpose / Title *',
                  hintText: 'e.g., Jeepney fare, Canteen lunch',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Amount (PHP) *',
                  hintText: '0.00',
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: categories.contains(category)
                    ? category
                    : 'Other',
                decoration: const InputDecoration(labelText: 'Category'),
                items: categories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setS(() => category = v ?? 'Other'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Payment Method'),
                items: const [
                  DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                  DropdownMenuItem(
                    value: 'GCash',
                    child: Text('GCash (Recorded)'),
                  ),
                  DropdownMenuItem(
                    value: 'Maya',
                    child: Text('Maya (Recorded)'),
                  ),
                  DropdownMenuItem(value: 'Bank', child: Text('Bank / Card')),
                ],
                onChanged: (v) => setS(() => method = v ?? 'Cash'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final m = Money.tryParse(amountCtrl.text);
              if (titleCtrl.text.trim().isEmpty ||
                  m == null ||
                  m.centavos <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Enter a valid title and positive PHP amount.',
                    ),
                  ),
                );
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Confirm & Save'),
          ),
        ],
      ),
    ),
  );

  if (saved != true || !context.mounted) return false;
  final parsed = Money.tryParse(amountCtrl.text)!;
  final now = DateTime.now().toUtc();
  final candidate = LedgerTransactionModel(
    id: _uuid.v4(),
    title: titleCtrl.text.trim(),
    type: type,
    amountCentavos: parsed.centavos,
    category: category,
    paymentMethod: method,
    occurredAt: occurredAt,
    notes: notesCtrl.text.trim(),
    isEssential: LedgerAnalyticsEngine.essentialCategories.contains(category),
    createdAt: now,
    updatedAt: now,
  );

  // #54 Duplicate Expense Detector
  final dupes = LedgerAnalyticsEngine.findLikelyDuplicates(
    candidate: candidate,
    existing: ref.read(transactionsProvider),
  );
  if (dupes.isNotEmpty && context.mounted) {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Possible Duplicate Detected'),
        content: Text(
          'Found ${dupes.length} record(s) today with ${parsed.format()} in "$category". Save anyway?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save Anyway'),
          ),
        ],
      ),
    );
    if (proceed != true) return false;
  }

  await ref.read(transactionsProvider.notifier).upsert(candidate);
  return true;
}

/// #42 ExpenseSnap, #43 Income Tracker, #59 Financial Reports (CSV/PDF).
class FinanceReportsScreen extends ConsumerWidget {
  const FinanceReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(transactionsProvider);
    final summary = LedgerAnalyticsEngine.summarize(txs);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ledger & Financial Reports'),
        actions: [
          IconButton(
            tooltip: 'Export Formula-Safe CSV',
            onPressed: () async {
              final csv = LedgerAnalyticsEngine.exportCsv(txs);
              await Share.share(csv, subject: 'DeadlineSnap Ledger CSV');
            },
            icon: const Icon(Icons.table_view_rounded),
          ),
          IconButton(
            tooltip: 'Preview / Export PDF',
            onPressed: () async {
              final bytes = await LedgerAnalyticsEngine.exportPdf(txs);
              await Printing.layoutPdf(onLayout: (_) async => bytes);
            },
            icon: const Icon(Icons.picture_as_pdf_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            showConfirmedTransactionDialog(context: context, ref: ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Record PHP'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exact Centavo Ledger Summary',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Income: ${AppStrings.formatPhpFromCentavos(summary.incomeCentavos)}',
                ),
                Text(
                  'Expenses: ${AppStrings.formatPhpFromCentavos(summary.expenseCentavos)}',
                ),
                Text(
                  'Net Savings Allocations: ${AppStrings.formatPhpFromCentavos(summary.savingsNetCentavos)}',
                ),
                Text(
                  'Net Cash Balance: ${AppStrings.formatPhpFromCentavos(summary.netCashCentavos)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (txs.isEmpty)
            const GlassCard(child: Text('No financial records yet.'))
          else
            for (final t in txs)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      t.type == TransactionType.income
                          ? Icons.arrow_downward_rounded
                          : t.type == TransactionType.expense
                          ? Icons.arrow_upward_rounded
                          : Icons.savings_rounded,
                      color: t.type == TransactionType.income
                          ? AppColors.emerald
                          : t.type == TransactionType.expense
                          ? AppColors.coral
                          : AppColors.cyan,
                    ),
                    title: Text(t.title),
                    subtitle: Text(
                      '${t.category} · ${t.paymentMethod} · ${AppStrings.formatDate(t.occurredAt)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t.money.format()),
                        IconButton(
                          tooltip: 'Delete record',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => ref
                              .read(transactionsProvider.notifier)
                              .remove(t.id),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// #44 Allowance Manager, #48 SmartBudget, #49 Spending Alerts,
/// #53 Budget Recovery, #56 Allowance Countdown.
class BudgetAllowanceScreen extends ConsumerStatefulWidget {
  const BudgetAllowanceScreen({super.key});

  @override
  ConsumerState<BudgetAllowanceScreen> createState() =>
      _BudgetAllowanceScreenState();
}

class _BudgetAllowanceScreenState extends ConsumerState<BudgetAllowanceScreen> {
  int _allowanceCentavos = 200000; // ₱2,000.00 default editable
  int _periodDays = 7;
  int _alertThresholdPct = 80;

  @override
  void initState() {
    super.initState();
    _loadBudget();
  }

  Future<void> _loadBudget() async {
    final rec = await ref
        .read(appDatabaseProvider)
        .getRecord(StorageStores.budgets, 'allowance_main');
    if (rec != null && mounted) {
      setState(() {
        _allowanceCentavos =
            (rec['allowanceCentavos'] as num?)?.toInt() ?? 200000;
        _periodDays = (rec['periodDays'] as num?)?.toInt() ?? 7;
        _alertThresholdPct = (rec['alertThresholdPct'] as num?)?.toInt() ?? 80;
      });
    }
  }

  Future<void> _saveBudget() async {
    await ref.read(appDatabaseProvider).putRecord(
      StorageStores.budgets,
      'allowance_main',
      {
        'id': 'allowance_main',
        'allowanceCentavos': _allowanceCentavos,
        'periodDays': _periodDays,
        'alertThresholdPct': _alertThresholdPct,
      },
    );
  }

  Future<void> _editBudget() async {
    final amtCtrl = TextEditingController(
      text: (_allowanceCentavos / 100).toStringAsFixed(2),
    );
    final daysCtrl = TextEditingController(text: '$_periodDays');
    final threshCtrl = TextEditingController(text: '$_alertThresholdPct');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Configure Allowance & Alert'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Allowance (PHP)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: daysCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Period Days'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: threshCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Alert Threshold (%)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final m = Money.tryParse(amtCtrl.text);
      if (m != null && m.centavos > 0) {
        setState(() {
          _allowanceCentavos = m.centavos;
          _periodDays = (int.tryParse(daysCtrl.text) ?? 7).clamp(1, 90);
          _alertThresholdPct = (int.tryParse(threshCtrl.text) ?? 80).clamp(
            10,
            100,
          );
        });
        await _saveBudget();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(transactionsProvider);
    final summary = LedgerAnalyticsEngine.summarize(txs);
    final remaining = _allowanceCentavos - summary.expenseCentavos;
    final usedPct = _allowanceCentavos <= 0
        ? 0.0
        : (summary.expenseCentavos / _allowanceCentavos) * 100;
    final thresholdHit = usedPct >= _alertThresholdPct;
    final recovery = LedgerAnalyticsEngine.suggestBudgetRecovery(
      overBudgetCentavos: remaining < 0 ? -remaining : 0,
      expenseByCategory: summary.expenseByCategory,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Allowance & SmartBudget'),
        actions: [
          IconButton(
            tooltip: 'Edit Allowance Settings',
            onPressed: _editBudget,
            icon: const Icon(Icons.edit_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            borderColor: thresholdHit ? AppColors.amber : AppColors.emerald,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Allowance Remaining ($_periodDays-day period)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  AppStrings.formatPhpFromCentavos(remaining),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: (usedPct / 100).clamp(0.0, 1.0)),
                const SizedBox(height: 8),
                Text(
                  'Spent ${AppStrings.formatPhpFromCentavos(summary.expenseCentavos)} of ${AppStrings.formatPhpFromCentavos(_allowanceCentavos)} (${usedPct.toStringAsFixed(0)}%)',
                ),
                if (thresholdHit)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Notice: Spending reached $_alertThresholdPct% threshold.',
                      style: const TextStyle(color: AppColors.amber),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Budget Recovery (Protects Essentials)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final r in recovery)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• $r'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #50 SchoolPay Radar & #51 Recurring Expenses.
class SchoolPayAndRecurringScreen extends ConsumerStatefulWidget {
  const SchoolPayAndRecurringScreen({super.key, this.recurringMode = false});

  final bool recurringMode;

  @override
  ConsumerState<SchoolPayAndRecurringScreen> createState() =>
      _SchoolPayAndRecurringScreenState();
}

class _SchoolPayAndRecurringScreenState
    extends ConsumerState<SchoolPayAndRecurringScreen> {
  List<Map<String, dynamic>> _recurring = [];

  @override
  void initState() {
    super.initState();
    _loadRecurring();
  }

  Future<void> _loadRecurring() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.recurringExpenses);
    if (mounted) setState(() => _recurring = rows);
  }

  Future<void> _addRecurring() async {
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Recurring Expense'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'e.g., Weekly Load / Dorm Wi-Fi',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (PHP)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final m = Money.tryParse(amtCtrl.text);
      if (m != null && m.centavos > 0 && titleCtrl.text.trim().isNotEmpty) {
        final id = _uuid.v4();
        await ref.read(appDatabaseProvider).putRecord(
          StorageStores.recurringExpenses,
          id,
          {
            'id': id,
            'title': titleCtrl.text.trim(),
            'amountCentavos': m.centavos,
            'lastGeneratedDate': '',
          },
        );
        await _loadRecurring();
      }
    }
  }

  Future<void> _postDueIdempotent(Map<String, dynamic> rec) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (rec['lastGeneratedDate'] == today) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Already generated for today (duplicate prevented).'),
          ),
        );
      }
      return;
    }
    final now = DateTime.now().toUtc();
    await ref
        .read(transactionsProvider.notifier)
        .upsert(
          LedgerTransactionModel(
            id: _uuid.v4(),
            title: rec['title'] as String,
            type: TransactionType.expense,
            amountCentavos: (rec['amountCentavos'] as num).toInt(),
            category: 'Utilities',
            paymentMethod: 'Cash',
            occurredAt: now,
            idempotencyKey: 'rec_${rec['id']}_$today',
            createdAt: now,
            updatedAt: now,
          ),
        );
    final updated = Map<String, dynamic>.from(rec);
    updated['lastGeneratedDate'] = today;
    await ref
        .read(appDatabaseProvider)
        .putRecord(
          StorageStores.recurringExpenses,
          rec['id'] as String,
          updated,
        );
    await _loadRecurring();
  }

  @override
  Widget build(BuildContext context) {
    final announcements = ref.watch(announcementsProvider);
    final schoolPay = announcements
        .where((a) => a.detectedAmountsCentavos.isNotEmpty)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.recurringMode ? 'Recurring Expenses' : 'SchoolPay Radar',
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addRecurring,
        icon: const Icon(Icons.repeat_rounded),
        label: const Text('Add Recurring'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SchoolPay Radar (From Scanned Announcements)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (schoolPay.isEmpty)
                  const Text(
                    'No payment amounts detected in announcements yet. Scan announcements in Snap.',
                  )
                else
                  for (final a in schoolPay)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(a.title),
                      subtitle: Text(
                        a.detectedAmountsCentavos
                            .map(AppStrings.formatPhpFromCentavos)
                            .join(', '),
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () => showConfirmedTransactionDialog(
                          context: context,
                          ref: ref,
                          initialTitle: a.title,
                          initialCentavos: a.detectedAmountsCentavos.first,
                          initialCategory: 'School',
                        ),
                        child: const Text('Record'),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recurring Bills (Idempotent)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (_recurring.isEmpty)
                  const Text('No recurring expenses added yet.')
                else
                  for (final r in _recurring)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(r['title'] as String),
                      subtitle: Text(
                        AppStrings.formatPhpFromCentavos(
                          (r['amountCentavos'] as num).toInt(),
                        ),
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () => _postDueIdempotent(r),
                        child: const Text('Log Today'),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #55 Receipt Vault, #57 Financial Analytics, #52 Expense Forecast.
class FinanceAnalyticsScreen extends ConsumerWidget {
  const FinanceAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(transactionsProvider);
    final summary = LedgerAnalyticsEngine.summarize(txs);
    final forecast7d = LedgerAnalyticsEngine.forecastNextPeriodCentavos(
      txs: txs,
    );

    final palette = [
      AppColors.violet,
      AppColors.cyan,
      AppColors.emerald,
      AppColors.amber,
      AppColors.coral,
    ];
    final entries = summary.expenseByCategory.entries.toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Financial Analytics & Forecast')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Spending by Category',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (entries.isEmpty)
                  const Text('Record expenses to visualize category breakdown.')
                else
                  SizedBox(
                    height: 180,
                    child: PieChart(
                      PieChartData(
                        sections: [
                          for (int i = 0; i < entries.length; i++)
                            PieChartSectionData(
                              value: entries[i].value / 100,
                              color: palette[i % palette.length],
                              title: entries[i].key,
                              radius: 60,
                              titleStyle: const TextStyle(
                                fontSize: 11,
                                color: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '7-Day Historical Expense Estimate',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  AppStrings.formatPhpFromCentavos(forecast7d),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  'Arithmetic estimate from your past 14 days of records (not financial advice).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #55 Receipt Vault & #58 No-Spend Calendar.
class ReceiptVaultScreen extends ConsumerWidget {
  const ReceiptVaultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receipts = ref
        .watch(transactionsProvider)
        .where((t) => t.receiptPath != null || t.notes.contains('Receipt'))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt Vault')),
      body: receipts.isEmpty
          ? const Center(
              child: Text('Private receipts from Receipt Scanner appear here.'),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: receipts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final r = receipts[i];
                return GlassCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(r.title),
                    subtitle: Text(
                      '${AppStrings.formatDate(r.occurredAt)} · ${r.notes}',
                    ),
                    trailing: Text(r.money.format()),
                  ),
                );
              },
            ),
    );
  }
}

class NoSpendCalendarScreen extends ConsumerWidget {
  const NoSpendCalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(transactionsProvider);
    final now = DateTime.now();
    final discretionaryDays = <int>{};
    for (final t in txs) {
      if (t.type == TransactionType.expense &&
          !t.isEssential &&
          t.occurredAt.year == now.year &&
          t.occurredAt.month == now.month) {
        discretionaryDays.add(t.occurredAt.day);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('No-Spend Discretionary Calendar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const GlassCard(
            child: Text(
              'Optional discretionary tracker. Essential needs (Food, Transport, School, Health) never break a no-spend day.',
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int day = 1; day <= now.day; day++)
                Chip(
                  backgroundColor: discretionaryDays.contains(day)
                      ? AppColors.amber.withValues(alpha: 0.25)
                      : AppColors.emerald.withValues(alpha: 0.22),
                  label: Text('Day $day'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
