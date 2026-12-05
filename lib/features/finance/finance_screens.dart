import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  LedgerTransactionModel? existing,
}) async {
  final effType = existing?.type ?? initialType;
  final effCentavos = existing?.amountCentavos ?? initialCentavos;
  final titleCtrl = TextEditingController(
    text: existing?.title ?? initialTitle ?? '',
  );
  final amountCtrl = TextEditingController(
    text: effCentavos != null ? (effCentavos / 100).toStringAsFixed(2) : '',
  );
  final notesCtrl = TextEditingController(
    text: existing?.notes ?? initialNotes ?? '',
  );
  TransactionType type =
      (effType == TransactionType.savingsTransferIn ||
          effType == TransactionType.savingsTransferOut)
      ? TransactionType.expense
      : effType;
  String category =
      existing?.category ??
      initialCategory ??
      (effType == TransactionType.income ? 'Allowance' : 'Food');
  String method = existing?.paymentMethod ?? 'Cash';
  DateTime occurredAt = existing?.occurredAt ?? DateTime.now();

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
      builder: (ctx, setS) {
        final isIncome = type == TransactionType.income;
        final accent = isIncome ? AppColors.emerald : AppColors.coral;
        return AlertDialog(
          title: FuturisticDialogHeader(
            icon: existing != null
                ? Icons.edit_rounded
                : (isIncome
                      ? Icons.arrow_downward_rounded
                      : Icons.receipt_long_rounded),
            title: existing != null
                ? 'Edit Transaction'
                : (isIncome ? 'Record Income / Allowance' : 'Record Expense'),
            subtitle: 'Exact centavo personal ledger entry',
            accent: accent,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<TransactionType>(
                  segments: const [
                    ButtonSegment(
                      value: TransactionType.expense,
                      label: Text('Expense'),
                      icon: Icon(Icons.north_east_rounded, size: 16),
                    ),
                    ButtonSegment(
                      value: TransactionType.income,
                      label: Text('Income'),
                      icon: Icon(Icons.south_west_rounded, size: 16),
                    ),
                  ],
                  selected: {type},
                  onSelectionChanged: (s) => setS(() => type = s.first),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Purpose / Title *',
                    hintText: 'e.g., Jeepney fare, Canteen lunch',
                    prefixIcon: Icon(Icons.edit_note_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Amount (PHP) *',
                    hintText: '0.00',
                    prefixText: '₱ ',
                  ),
                ),
                const SizedBox(height: 10),
                FuturisticFormSection(
                  label: 'Category',
                  accent: accent,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in categories)
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(c),
                          selected: category == c,
                          onSelected: (_) => setS(() => category = c),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                FuturisticFormSection(
                  label: 'Payment Method',
                  accent: AppColors.cyan,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final m in const [
                        ('Cash', 'Cash'),
                        ('GCash', 'GCash'),
                        ('Maya', 'Maya'),
                        ('Bank', 'Bank / Card'),
                      ])
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(m.$2),
                          selected: method == m.$1,
                          onSelected: (_) => setS(() => method = m.$1),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    prefixIcon: Icon(Icons.notes_rounded),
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
        );
      },
    ),
  );

  if (saved != true || !context.mounted) return false;
  final parsed = Money.tryParse(amountCtrl.text)!;
  final now = DateTime.now().toUtc();
  final candidate = LedgerTransactionModel(
    id: existing?.id ?? _uuid.v4(),
    title: titleCtrl.text.trim(),
    type: type,
    amountCentavos: parsed.centavos,
    category: category,
    paymentMethod: method,
    occurredAt: occurredAt,
    notes: notesCtrl.text.trim(),
    receiptPath: existing?.receiptPath,
    isEssential: LedgerAnalyticsEngine.essentialCategories.contains(category),
    createdAt: existing?.createdAt ?? now,
    updatedAt: now,
  );

  // #54 Duplicate Expense Detector
  final dupes = LedgerAnalyticsEngine.findLikelyDuplicates(
    candidate: candidate,
    existing: ref
        .read(transactionsProvider)
        .where((tx) => tx.id != existing?.id)
        .toList(),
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
class FinanceReportsScreen extends ConsumerStatefulWidget {
  const FinanceReportsScreen({super.key});

  @override
  ConsumerState<FinanceReportsScreen> createState() =>
      _FinanceReportsScreenState();
}

class _FinanceReportsScreenState extends ConsumerState<FinanceReportsScreen> {
  String _filter = 'all';
  String _searchQuery = '';

  static const _catColors = [
    AppColors.coral,
    AppColors.cyan,
    AppColors.amber,
    AppColors.violet,
    AppColors.emerald,
    Color(0xFF38BDF8),
  ];

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(transactionsProvider);
    final prefs = ref.watch(preferencesProvider);
    final animate = !prefs.performanceMode;
    final summary = LedgerAnalyticsEngine.summarize(txs);

    final filtered = txs.where((t) {
      final matchesFilter = switch (_filter) {
        'expense' => t.type == TransactionType.expense,
        'income' => t.type == TransactionType.income,
        'savings' =>
          t.type == TransactionType.savingsTransferIn ||
              t.type == TransactionType.savingsTransferOut,
        _ => true,
      };
      final q = _searchQuery.trim().toLowerCase();
      final matchesSearch =
          q.isEmpty ||
          t.title.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.paymentMethod.toLowerCase().contains(q);
      return matchesFilter && matchesSearch;
    }).toList();

    final categoryEntries = summary.expenseByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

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
          AnimatedReveal(
            index: 0,
            enabled: animate,
            child: FuturisticHeroBanner(
              colors: const [
                Color(0xFF0F172A),
                Color(0xFF1E1B4B),
                Color(0xFF065F46),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: AppColors.emerald,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Net Cash Balance',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${txs.length} records',
                          style: const TextStyle(
                            color: AppColors.cyan,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AnimatedPhpText(
                    centavos: summary.netCashCentavos,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.coral,
                            foregroundColor: AppColors.deepSpace,
                          ),
                          onPressed: () => showConfirmedTransactionDialog(
                            context: context,
                            ref: ref,
                            initialType: TransactionType.expense,
                          ),
                          icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                          label: const Text('+ Expense'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.emerald,
                            foregroundColor: AppColors.deepSpace,
                          ),
                          onPressed: () => showConfirmedTransactionDialog(
                            context: context,
                            ref: ref,
                            initialType: TransactionType.income,
                          ),
                          icon: const Icon(
                            Icons.arrow_downward_rounded,
                            size: 18,
                          ),
                          label: const Text('+ Income'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedReveal(
            index: 1,
            enabled: animate,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 520;
                final boxes = [
                  FuturisticStatBox(
                    label: 'Income',
                    value: AppStrings.formatPhpFromCentavos(
                      summary.incomeCentavos,
                    ),
                    icon: Icons.south_west_rounded,
                    accent: AppColors.emerald,
                  ),
                  FuturisticStatBox(
                    label: 'Expenses',
                    value: AppStrings.formatPhpFromCentavos(
                      summary.expenseCentavos,
                    ),
                    icon: Icons.north_east_rounded,
                    accent: AppColors.coral,
                  ),
                  FuturisticStatBox(
                    label: 'Savings Net',
                    value: AppStrings.formatPhpFromCentavos(
                      summary.savingsNetCentavos,
                    ),
                    icon: Icons.savings_rounded,
                    accent: AppColors.cyan,
                  ),
                ];
                if (narrow) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: boxes[0]),
                          const SizedBox(width: 10),
                          Expanded(child: boxes[1]),
                        ],
                      ),
                      const SizedBox(height: 10),
                      boxes[2],
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: boxes[0]),
                    const SizedBox(width: 10),
                    Expanded(child: boxes[1]),
                    const SizedBox(width: 10),
                    Expanded(child: boxes[2]),
                  ],
                );
              },
            ),
          ),
          if (categoryEntries.isNotEmpty) ...[
            const SizedBox(height: 12),
            AnimatedReveal(
              index: 2,
              enabled: animate,
              child: GlassCard(
                borderColor: AppColors.violet.withValues(alpha: 0.35),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.donut_large_rounded,
                          color: AppColors.violetSoft,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Expense Breakdown by Category',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        SizedBox(
                          width: 120,
                          height: 120,
                          child: PieChart(
                            PieChartData(
                              centerSpaceRadius: 28,
                              sectionsSpace: 2,
                              sections: [
                                for (int i = 0; i < categoryEntries.length; i++)
                                  PieChartSectionData(
                                    value: categoryEntries[i].value.toDouble(),
                                    color: _catColors[i % _catColors.length],
                                    radius: 26,
                                    showTitle: false,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (int i = 0; i < categoryEntries.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: _catColors[i % _catColors.length],
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          categoryEntries[i].key,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        AppStrings.formatPhpFromCentavos(
                                          categoryEntries[i].value,
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final chip in const [
                ('all', 'All'),
                ('expense', 'Expenses'),
                ('income', 'Income'),
                ('savings', 'Savings'),
              ])
                ChoiceChip(
                  label: Text(chip.$2),
                  selected: _filter == chip.$1,
                  onSelected: (_) => setState(() => _filter = chip.$1),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Search by title, category, or method...',
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            GlassCard(
              child: Text(
                txs.isEmpty
                    ? 'No financial records yet. Tap + Expense or + Income above to start.'
                    : 'No transactions match this filter.',
              ),
            )
          else
            for (int i = 0; i < filtered.length; i++)
              _buildTxTile(context, filtered[i], i, animate),
        ],
      ),
    );
  }

  Widget _buildTxTile(
    BuildContext context,
    LedgerTransactionModel t,
    int index,
    bool animate,
  ) {
    final isInc = t.type == TransactionType.income;
    final isExp = t.type == TransactionType.expense;
    final accent = isInc
        ? AppColors.emerald
        : (isExp ? AppColors.coral : AppColors.cyan);
    final sign = isInc ? '+' : (isExp ? '-' : '');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AnimatedReveal(
        index: index.clamp(0, 6),
        enabled: animate,
        child: GlassCard(
          borderColor: accent.withValues(alpha: 0.28),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Icon(
                  isInc
                      ? Icons.arrow_downward_rounded
                      : (isExp
                            ? Icons.arrow_upward_rounded
                            : Icons.savings_rounded),
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${t.category} · ${t.paymentMethod} · ${AppStrings.formatDate(t.occurredAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$sign${t.money.format()}',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Edit record',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => showConfirmedTransactionDialog(
                  context: context,
                  ref: ref,
                  existing: t,
                ),
              ),
              IconButton(
                tooltip: 'Delete record',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () =>
                    ref.read(transactionsProvider.notifier).remove(t.id),
              ),
            ],
          ),
        ),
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
          FuturisticHeroBanner(
            colors: thresholdHit
                ? const [Color(0xFF7C2D12), Color(0xFFB45309), Color(0xFF9A3412)]
                : const [Color(0xFF064E3B), Color(0xFF0F766E), Color(0xFF1E3A8A)],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Allowance Remaining ($_periodDays-day period)',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedPhpText(
                  centavos: remaining,
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: 0,
                    end: (usedPct / 100).clamp(0.0, 1.0),
                  ),
                  duration: const Duration(milliseconds: 350),
                  builder: (context, v, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: v,
                      minHeight: 9,
                      backgroundColor: Colors.black26,
                      color: thresholdHit ? AppColors.amber : AppColors.emerald,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Spent ${AppStrings.formatPhpFromCentavos(summary.expenseCentavos)} of ${AppStrings.formatPhpFromCentavos(_allowanceCentavos)} (${usedPct.toStringAsFixed(0)}%)',
                  style: const TextStyle(color: Colors.white),
                ),
                if (thresholdHit)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Notice: Spending reached $_alertThresholdPct% threshold.',
                      style: const TextStyle(
                        color: AppColors.amber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FuturisticStatBox(
                  label: 'Daily Safe Spend',
                  value: AppStrings.formatPhpFromCentavos(
                    remaining > 0 ? (remaining / _periodDays).round() : 0,
                  ),
                  icon: Icons.today_rounded,
                  accent: AppColors.cyan,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FuturisticStatBox(
                  label: 'Alert Threshold',
                  value: '$_alertThresholdPct%',
                  icon: Icons.notifications_active_rounded,
                  accent: thresholdHit ? AppColors.amber : AppColors.emerald,
                  onTap: _editBudget,
                ),
              ),
            ],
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
    final totalCentavos = receipts.fold<int>(
      0,
      (s, r) => s + r.amountCentavos,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Receipt Vault')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/snap/receipt'),
        icon: const Icon(Icons.document_scanner_rounded),
        label: const Text('Scan Receipt'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PRIVATE RECEIPT ARCHIVE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${receipts.length} Scanned Receipt(s)',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Receipts',
                        value: '${receipts.length}',
                        icon: Icons.receipt_long_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Total Value',
                        value: Money(totalCentavos).format(),
                        icon: Icons.payments_rounded,
                        accent: AppColors.emerald,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (receipts.isEmpty)
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Private receipts saved from Receipt Scanner appear here.',
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => context.push('/snap/receipt'),
                    icon: const Icon(Icons.document_scanner_rounded),
                    label: const Text('Open Receipt Scanner'),
                  ),
                ],
              ),
            )
          else
            for (final r in receipts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.receipt_rounded,
                      color: AppColors.cyan,
                    ),
                    title: Text(r.title),
                    subtitle: Text(
                      '${AppStrings.formatDate(r.occurredAt)} · ${r.notes}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          r.money.format(),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        IconButton(
                          tooltip: 'Edit receipt record',
                          icon: const Icon(Icons.edit_rounded),
                          onPressed: () => showConfirmedTransactionDialog(
                            context: context,
                            ref: ref,
                            existing: r,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete receipt record',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () =>
                              ref.read(transactionsProvider.notifier).remove(r.id),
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

class NoSpendCalendarScreen extends ConsumerWidget {
  const NoSpendCalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(transactionsProvider);
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leadingBlanks = DateTime(now.year, now.month, 1).weekday - 1;
    final discretionaryDays = <int>{};
    for (final t in txs) {
      if (t.type == TransactionType.expense &&
          !t.isEssential &&
          t.occurredAt.year == now.year &&
          t.occurredAt.month == now.month) {
        discretionaryDays.add(t.occurredAt.day);
      }
    }
    final cleanDays = List.generate(
      now.day,
      (i) => i + 1,
    ).where((d) => !discretionaryDays.contains(d)).length;
    var streak = 0;
    for (int d = now.day; d >= 1; d--) {
      if (discretionaryDays.contains(d)) break;
      streak++;
    }
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Scaffold(
      appBar: AppBar(title: const Text('No-Spend Discretionary Calendar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DISCRETIONARY STREAK ENGINE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.emerald,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$streak-Day No-Spend Streak',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Clean Days',
                        value: '$cleanDays / ${now.day}',
                        icon: Icons.verified_rounded,
                        accent: AppColors.emerald,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Impulse Days',
                        value: '${discretionaryDays.length}',
                        icon: Icons.local_mall_rounded,
                        accent: AppColors.amber,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const GlassCard(
            child: Text(
              'Optional discretionary tracker. Essential needs (Food, Transport, School, Health) never break a no-spend day.',
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (final w in weekdays)
                      Expanded(
                        child: Center(
                          child: Text(
                            w,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: leadingBlanks + daysInMonth,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemBuilder: (context, index) {
                    if (index < leadingBlanks) {
                      return const SizedBox.shrink();
                    }
                    final day = index - leadingBlanks + 1;
                    final isFuture = day > now.day;
                    final isToday = day == now.day;
                    final isSpend = discretionaryDays.contains(day);
                    final bg = isFuture
                        ? AppColors.midnight.withValues(alpha: 0.35)
                        : (isSpend
                              ? AppColors.amber.withValues(alpha: 0.25)
                              : AppColors.emerald.withValues(alpha: 0.24));
                    return Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isToday
                              ? AppColors.cyan
                              : (isFuture
                                    ? AppColors.slateMuted.withValues(
                                        alpha: 0.28,
                                      )
                                    : (isSpend
                                          ? AppColors.amber
                                          : AppColors.emerald)),
                          width: isToday ? 1.8 : 1,
                        ),
                      ),
                      child: Text(
                        '$day',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: isFuture ? AppColors.slateMuted : null,
                          fontWeight: isToday
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
