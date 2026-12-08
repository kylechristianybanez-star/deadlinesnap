import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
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

({
  DateTime cutoff,
  int daysElapsed,
  int daysRemaining,
  int spentCentavos,
  int remainingCentavos,
  int dailySafeCentavos,
  double usedPct,
  bool isExpired,
  Map<String, int> expenseByCategory,
})
_computeBudgetWindow(
  BudgetConfig cfg,
  List<LedgerTransactionModel> txs,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final start = DateTime(
    cfg.periodStart.year,
    cfg.periodStart.month,
    cfg.periodStart.day,
  );
  final rawElapsed = today.difference(start).inDays;
  final isExpired = rawElapsed >= cfg.periodDays;
  final elapsed = rawElapsed.clamp(0, cfg.periodDays - 1);
  final daysLeft = isExpired ? 0 : (cfg.periodDays - elapsed);
  final divisor = daysLeft <= 0 ? 1 : daysLeft;
  final periodTxs = txs
      .where((t) => !t.occurredAt.toLocal().isBefore(start))
      .toList();
  final summary = LedgerAnalyticsEngine.summarize(periodTxs);
  final remaining = cfg.allowanceCentavos - summary.expenseCentavos;
  final usedPct = cfg.allowanceCentavos <= 0
      ? 0.0
      : (summary.expenseCentavos / cfg.allowanceCentavos) * 100;
  final dailySafe = remaining > 0 ? (remaining / divisor).round() : 0;
  return (
    cutoff: start,
    daysElapsed: elapsed,
    daysRemaining: daysLeft,
    spentCentavos: summary.expenseCentavos,
    remainingCentavos: remaining,
    dailySafeCentavos: dailySafe,
    usedPct: usedPct,
    isExpired: isExpired,
    expenseByCategory: summary.expenseByCategory,
  );
}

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
  String? initialReceiptPath,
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
  final bool isSavingsTransfer =
      effType == TransactionType.savingsTransferIn ||
      effType == TransactionType.savingsTransferOut;
  TransactionType type = effType;

  const expenseCategories = [
    'Food',
    'Transport',
    'School',
    'Health',
    'Utilities',
    'Entertainment',
    'Shopping',
    'Other',
  ];
  const incomeCategories = [
    'Allowance',
    'Stipend',
    'Scholarship',
    'Side Hustle',
    'Gift',
    'Refund',
    'Other',
  ];

  String category =
      existing?.category ??
      initialCategory ??
      (effType == TransactionType.income ? 'Allowance' : 'Food');
  String method = existing?.paymentMethod ?? 'Cash';
  DateTime occurredAt = existing?.occurredAt ?? DateTime.now();
  String? errorMsg;

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final isIncome = type == TransactionType.income;
        final accent = isIncome ? AppColors.emerald : AppColors.coral;
        final baseCats = isIncome ? incomeCategories : expenseCategories;
        final categories = baseCats.contains(category)
            ? baseCats
            : [category, ...baseCats];
        final templates = isIncome
            ? const [
                ('Weekly Allowance', '1000', 'Allowance'),
                ('Scholarship Stipend', '500', 'Stipend'),
                ('Part-time / Gig', '300', 'Side Hustle'),
              ]
            : const [
                ('Jeepney / Commute', '15', 'Transport'),
                ('Canteen Lunch', '95', 'Food'),
                ('Printing / Photocopy', '30', 'School'),
                ('Mobile Load / Data', '50', 'Utilities'),
              ];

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
                if (!isSavingsTransfer)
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
                    onSelectionChanged: (s) => setS(() {
                      type = s.first;
                      final valid = type == TransactionType.income
                          ? incomeCategories
                          : expenseCategories;
                      if (!valid.contains(category)) {
                        category = valid.first;
                      }
                    }),
                  )
                else
                  Chip(
                    avatar: const Icon(Icons.savings_rounded, size: 16),
                    label: Text(
                      effType == TransactionType.savingsTransferIn
                          ? 'Savings Deposit Transfer'
                          : 'Savings Withdrawal Transfer',
                    ),
                  ),
                if (existing == null && !isSavingsTransfer) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tpl in templates)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(Icons.bolt_rounded, size: 14, color: accent),
                          label: Text('${tpl.$1} ₱${tpl.$2}'),
                          onPressed: () => setS(() {
                            titleCtrl.text = tpl.$1;
                            amountCtrl.text = tpl.$2;
                            category = tpl.$3;
                            errorMsg = null;
                          }),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event_rounded, size: 16),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: occurredAt,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setS(
                        () => occurredAt = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          occurredAt.hour,
                          occurredAt.minute,
                        ),
                      );
                    }
                  },
                  label: Text('Date: ${AppStrings.formatDate(occurredAt)}'),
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
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [20, 50, 100, 150, 200, 500, 1000])
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('₱$preset'),
                        onPressed: () => setS(() {
                          amountCtrl.text = '$preset';
                          errorMsg = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                FuturisticFormSection(
                  label: isIncome ? 'Income Source' : 'Expense Category',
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
                  label: 'Wallet / Method',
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
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.coral.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.coral.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      errorMsg!,
                      style: const TextStyle(color: AppColors.coral, fontSize: 12),
                    ),
                  ),
                ],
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
                  setS(
                    () => errorMsg =
                        'Enter a valid title and positive PHP amount.',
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
    receiptPath: existing?.receiptPath ?? initialReceiptPath,
    savingsGoalId: existing?.savingsGoalId,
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
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.warning_amber_rounded,
          title: 'Possible Duplicate Detected',
          accent: AppColors.amber,
        ),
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

  // Keep linked SaveSnap goal balance synchronized when editing savings transfer amount.
  if (existing != null &&
      isSavingsTransfer &&
      existing.savingsGoalId != null &&
      parsed.centavos != existing.amountCentavos) {
    final goal = ref
        .read(savingsGoalsProvider)
        .where((g) => g.id == existing.savingsGoalId)
        .firstOrNull;
    if (goal != null) {
      final delta = parsed.centavos - existing.amountCentavos;
      final candidateSaved = existing.type == TransactionType.savingsTransferIn
          ? goal.savedCentavos + delta
          : goal.savedCentavos - delta;
      if (candidateSaved < 0) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Cannot save: change would drop "${goal.name}" balance below ₱0.00.',
              ),
            ),
          );
        }
        return false;
      }
      await ref
          .read(savingsGoalsProvider.notifier)
          .upsert(
            goal.copyWith(
              savedCentavos: candidateSaved.clamp(0, Money.maxCentavos),
              updatedAt: now,
            ),
          );
    }
  }

  if (ref.read(preferencesProvider).hapticsEnabled) {
    HapticFeedback.lightImpact();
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
  String _period = 'month'; // today, week, month, all
  String _filter = 'all';
  String? _walletFilter;
  String _searchQuery = '';

  static const _catColors = [
    AppColors.coral,
    AppColors.cyan,
    AppColors.amber,
    AppColors.violet,
    AppColors.emerald,
    Color(0xFF38BDF8),
  ];

  static const _wallets = [
    ('Cash', 'Cash', Icons.payments_rounded, AppColors.emerald),
    ('GCash', 'GCash', Icons.account_balance_wallet_rounded, Color(0xFF38BDF8)),
    ('Maya', 'Maya', Icons.qr_code_2_rounded, AppColors.cyan),
    ('Bank', 'Bank', Icons.account_balance_rounded, AppColors.violetSoft),
  ];

  List<LedgerTransactionModel> _txsForPeriod(
    List<LedgerTransactionModel> txs,
    DateTime now,
  ) {
    final todayMidnight = DateTime(now.year, now.month, now.day);
    return switch (_period) {
      'today' => txs
          .where((t) => !t.occurredAt.toLocal().isBefore(todayMidnight))
          .toList(),
      'week' => txs
          .where(
            (t) => !t.occurredAt.toLocal().isBefore(
              todayMidnight.subtract(Duration(days: now.weekday - 1)),
            ),
          )
          .toList(),
      'month' => txs.where((t) {
          final l = t.occurredAt.toLocal();
          return l.year == now.year && l.month == now.month;
        }).toList(),
      _ => txs,
    };
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(transactionsProvider);
    final budgetCfg = ref.watch(budgetProvider);
    final prefs = ref.watch(preferencesProvider);
    final animate = !prefs.performanceMode;
    final now = DateTime.now();

    final allTimeSummary = LedgerAnalyticsEngine.summarize(txs);
    final periodTxs = _txsForPeriod(txs, now);
    final periodSummary = LedgerAnalyticsEngine.summarize(periodTxs);
    final budgetWin =
        budgetCfg != null ? _computeBudgetWindow(budgetCfg, txs, now) : null;

    final filtered = periodTxs.where((t) {
      final matchesFilter = switch (_filter) {
        'expense' => t.type == TransactionType.expense,
        'income' => t.type == TransactionType.income,
        'savings' =>
          t.type == TransactionType.savingsTransferIn ||
              t.type == TransactionType.savingsTransferOut,
        _ => true,
      };
      final matchesWallet =
          _walletFilter == null || t.paymentMethod == _walletFilter;
      final q = _searchQuery.trim().toLowerCase();
      final matchesSearch =
          q.isEmpty ||
          t.title.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.paymentMethod.toLowerCase().contains(q);
      return matchesFilter && matchesWallet && matchesSearch;
    }).toList();

    final categoryEntries = periodSummary.expenseByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ledger & Financial Reports'),
        actions: [
          IconButton(
            tooltip: 'Allowance & SmartBudget',
            onPressed: () => context.push('/finance/budget'),
            icon: const Icon(Icons.pie_chart_rounded),
          ),
          IconButton(
            tooltip: 'Receipt Vault',
            onPressed: () => context.push('/finance/receipts'),
            icon: const Icon(Icons.receipt_long_rounded),
          ),
          IconButton(
            tooltip: 'No-Spend Calendar',
            onPressed: () => context.push('/finance/nospend'),
            icon: const Icon(Icons.event_available_rounded),
          ),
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
                        'Net Cash Balance (All Wallets)',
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
                    centavos: allTimeSummary.netCashCentavos,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  if (budgetWin != null) ...[
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () => context.push('/finance/budget'),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white24,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Allowance Left: ${AppStrings.formatPhpFromCentavos(budgetWin.remainingCentavos)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                  ),
                                ),
                                Text(
                                  budgetWin.isExpired
                                      ? 'Period ended · Tap to reset'
                                      : 'Safe/day: ${AppStrings.formatPhpFromCentavos(budgetWin.dailySafeCentavos)} (${budgetWin.daysRemaining}d left)',
                                  style: const TextStyle(
                                    color: AppColors.cyan,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: (budgetWin.usedPct / 100).clamp(
                                  0.0,
                                  1.0,
                                ),
                                minHeight: 6,
                                backgroundColor: Colors.white12,
                                color: budgetWin.remainingCentavos <= 0
                                    ? AppColors.coral
                                    : AppColors.emerald,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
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
          // Per-Wallet Running Balance Strip (Cash, GCash, Maya, Bank)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final w in _wallets)
                  Builder(
                    builder: (context) {
                      final bal = allTimeSummary.balanceByMethod[w.$1] ?? 0;
                      final selected = _walletFilter == w.$1;
                      return GestureDetector(
                        onTap: () => setState(() {
                          _walletFilter = selected ? null : w.$1;
                        }),
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: animate ? 180 : 0),
                          margin: const EdgeInsets.only(right: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: selected
                                ? w.$4.withValues(alpha: 0.22)
                                : AppColors.midnightElevated.withValues(
                                    alpha: 0.5,
                                  ),
                            border: Border.all(
                              color: selected
                                  ? w.$4
                                  : w.$4.withValues(alpha: 0.35),
                              width: selected ? 1.6 : 1.0,
                            ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: w.$4.withValues(alpha: 0.3),
                                      blurRadius: 10,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(w.$3, color: w.$4, size: 18),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    w.$2,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: selected
                                          ? Colors.white
                                          : AppColors.slateMuted,
                                    ),
                                  ),
                                  Text(
                                    AppStrings.formatPhpFromCentavos(bal),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: bal < 0 ? AppColors.coral : w.$4,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'today', label: Text('Today')),
              ButtonSegment(value: 'week', label: Text('Week')),
              ButtonSegment(value: 'month', label: Text('Month')),
              ButtonSegment(value: 'all', label: Text('All Time')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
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
                      periodSummary.incomeCentavos,
                    ),
                    icon: Icons.south_west_rounded,
                    accent: AppColors.emerald,
                  ),
                  FuturisticStatBox(
                    label: 'Expenses',
                    value: AppStrings.formatPhpFromCentavos(
                      periodSummary.expenseCentavos,
                    ),
                    icon: Icons.north_east_rounded,
                    accent: AppColors.coral,
                  ),
                  FuturisticStatBox(
                    label: 'Savings Net',
                    value: AppStrings.formatPhpFromCentavos(
                      periodSummary.savingsNetCentavos,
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
            AnimatedSwitcher(
              duration: Duration(milliseconds: animate ? 220 : 0),
              child: GlassCard(
                key: ValueKey('pie-$_period-${categoryEntries.length}'),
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
                                          color:
                                              _catColors[i % _catColors.length],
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
              if (_walletFilter != null)
                ActionChip(
                  avatar: const Icon(Icons.filter_alt_off_rounded, size: 15),
                  label: Text('Wallet: $_walletFilter ×'),
                  onPressed: () => setState(() => _walletFilter = null),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Search by title, category, or wallet...',
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            GlassCard(
              child: Text(
                txs.isEmpty
                    ? 'No financial records yet. Tap + Expense or + Income above to start.'
                    : 'No transactions match this period/filter.',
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
                constraints: const BoxConstraints(maxWidth: 110),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$sign${t.money.format()}',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Edit record',
                icon: const Icon(Icons.edit_rounded, size: 19),
                onPressed: () => showConfirmedTransactionDialog(
                  context: context,
                  ref: ref,
                  existing: t,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Delete record',
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                onPressed: () async {
                  final ok = await showConfirmDeleteDialog(
                    context,
                    title: 'Delete Transaction?',
                    message: 'Remove "${t.title}" (${t.money.format()})?',
                  );
                  if (ok) {
                    if ((t.type == TransactionType.savingsTransferIn ||
                            t.type == TransactionType.savingsTransferOut) &&
                        t.savingsGoalId != null) {
                      final goal = ref
                          .read(savingsGoalsProvider)
                          .where((g) => g.id == t.savingsGoalId)
                          .firstOrNull;
                      if (goal != null) {
                        final reversed =
                            t.type == TransactionType.savingsTransferIn
                            ? goal.savedCentavos - t.amountCentavos
                            : goal.savedCentavos + t.amountCentavos;
                        if (reversed < 0) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Cannot delete deposit: "${goal.name}" has prior withdrawals depending on it.',
                                ),
                              ),
                            );
                          }
                          return;
                        }
                        await ref
                            .read(savingsGoalsProvider.notifier)
                            .upsert(
                              goal.copyWith(
                                savedCentavos: reversed.clamp(
                                  0,
                                  Money.maxCentavos,
                                ),
                                updatedAt: DateTime.now().toUtc(),
                              ),
                            );
                      }
                    }
                    await ref.read(transactionsProvider.notifier).remove(t.id);
                  }
                },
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
  Future<void> _editBudget(BudgetConfig? existing) async {
    final now = DateTime.now();
    final base =
        existing ??
        BudgetConfig(
          allowanceCentavos: 200000,
          periodDays: 7,
          alertThresholdPct: 80,
          periodStart: DateTime(now.year, now.month, now.day),
        );
    final amtCtrl = TextEditingController(
      text: (base.allowanceCentavos / 100).toStringAsFixed(2),
    );
    final daysCtrl = TextEditingController(text: '${base.periodDays}');
    final threshCtrl = TextEditingController(text: '${base.alertThresholdPct}');
    bool recordToLedger = existing == null;
    bool startFreshToday = existing == null;
    String walletMethod = 'Cash';
    String? errorMsg;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          title: const FuturisticDialogHeader(
            icon: Icons.pie_chart_rounded,
            title: 'Configure Allowance & Alert',
            subtitle: 'Syncs with your Ledger & calculates exact daily safe spend',
            accent: AppColors.violet,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Allowance (PHP) *',
                    prefixText: '₱ ',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: daysCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Period Days (1–90)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: threshCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Alert Threshold (10–100%)',
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: startFreshToday,
                  onChanged: (v) => setDlg(() => startFreshToday = v ?? true),
                  title: const Text('Start fresh period today'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: recordToLedger,
                  onChanged: (v) => setDlg(() => recordToLedger = v ?? false),
                  title: const Text('Also record as Income in Ledger'),
                ),
                if (recordToLedger)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final m in const ['Cash', 'GCash', 'Maya', 'Bank'])
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(m),
                          selected: walletMethod == m,
                          onSelected: (_) => setDlg(() => walletMethod = m),
                        ),
                    ],
                  ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    errorMsg!,
                    style: const TextStyle(color: AppColors.coral, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.check_rounded),
              onPressed: () {
                final m = Money.tryParse(amtCtrl.text);
                if (m == null || m.centavos <= 0) {
                  setDlg(
                    () => errorMsg = 'Enter a positive PHP allowance amount.',
                  );
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final m = Money.tryParse(amtCtrl.text);
      if (m != null && m.centavos > 0) {
        final nowLocal = DateTime.now();
        final cfg = BudgetConfig(
          allowanceCentavos: m.centavos,
          periodDays: (int.tryParse(daysCtrl.text) ?? 7).clamp(1, 90),
          alertThresholdPct: (int.tryParse(threshCtrl.text) ?? 80).clamp(
            10,
            100,
          ),
          periodStart: startFreshToday
              ? DateTime(nowLocal.year, nowLocal.month, nowLocal.day)
              : base.periodStart,
        );
        await ref.read(budgetProvider.notifier).save(cfg);
        if (recordToLedger) {
          final utcNow = DateTime.now().toUtc();
          await ref
              .read(transactionsProvider.notifier)
              .upsert(
                LedgerTransactionModel(
                  id: _uuid.v4(),
                  title: 'Allowance (${cfg.periodDays}-day budget)',
                  type: TransactionType.income,
                  amountCentavos: cfg.allowanceCentavos,
                  category: 'Allowance',
                  paymentMethod: walletMethod,
                  occurredAt: utcNow,
                  isEssential: false,
                  createdAt: utcNow,
                  updatedAt: utcNow,
                ),
              );
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                recordToLedger
                    ? 'Allowance saved & added to $walletMethod balance.'
                    : 'Allowance settings updated.',
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(transactionsProvider);
    final cfg = ref.watch(budgetProvider);
    final now = DateTime.now();

    if (cfg == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Allowance & SmartBudget')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FuturisticHeroBanner(
              colors: const [
                Color(0xFF064E3B),
                Color(0xFF0F766E),
                Color(0xFF1E3A8A),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SMART ALLOWANCE PLANNER',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.cyan,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No Allowance Configured Yet',
                    style: Theme.of(
                      context,
                    ).textTheme.headlineSmall?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Set your weekly or monthly allowance to calculate daily safe spending, threshold alerts, and optionally log it into your cash wallet.',
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => _editBudget(null),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Configure Allowance'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final win = _computeBudgetWindow(cfg, txs, now);
    final thresholdHit = win.usedPct >= cfg.alertThresholdPct;
    final recovery = LedgerAnalyticsEngine.suggestBudgetRecovery(
      overBudgetCentavos:
          win.remainingCentavos < 0 ? -win.remainingCentavos : 0,
      expenseByCategory: win.expenseByCategory,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Allowance & SmartBudget'),
        actions: [
          IconButton(
            tooltip: 'Edit Allowance Settings',
            onPressed: () => _editBudget(cfg),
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
                  win.isExpired
                      ? 'Allowance Period Ended (${cfg.periodDays}d) — Tap Edit to Reset'
                      : 'Allowance Remaining (Day ${win.daysElapsed + 1} of ${cfg.periodDays} · ${win.daysRemaining} d left)',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedPhpText(
                  centavos: win.remainingCentavos,
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: 0,
                    end: (win.usedPct / 100).clamp(0.0, 1.0),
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
                  'Spent ${AppStrings.formatPhpFromCentavos(win.spentCentavos)} of ${AppStrings.formatPhpFromCentavos(cfg.allowanceCentavos)} (${win.usedPct.toStringAsFixed(0)}%)',
                  style: const TextStyle(color: Colors.white),
                ),
                if (thresholdHit)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Notice: Spending reached ${cfg.alertThresholdPct}% threshold.',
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
                  value: AppStrings.formatPhpFromCentavos(win.dailySafeCentavos),
                  icon: Icons.today_rounded,
                  accent: AppColors.cyan,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FuturisticStatBox(
                  label: 'Alert Threshold',
                  value: '${cfg.alertThresholdPct}%',
                  icon: Icons.notifications_active_rounded,
                  accent: thresholdHit ? AppColors.amber : AppColors.emerald,
                  onTap: () => _editBudget(cfg),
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

  Future<void> _addOrEditRecurring([Map<String, dynamic>? existing]) async {
    final titleCtrl = TextEditingController(
      text: existing?['title'] as String? ?? '',
    );
    final amtCtrl = TextEditingController(
      text: existing != null
          ? (((existing['amountCentavos'] as num).toInt()) / 100)
                .toStringAsFixed(2)
          : '',
    );
    String category = (existing?['category'] as String?) ?? 'Utilities';
    String method = (existing?['paymentMethod'] as String?) ?? 'Cash';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          title: FuturisticDialogHeader(
            icon: Icons.repeat_rounded,
            title: existing == null
                ? 'New Recurring Expense'
                : 'Edit Recurring Expense',
            accent: AppColors.coral,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title *',
                    hintText: 'e.g., Weekly Load / Dorm Wi-Fi',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Amount (PHP) *',
                    prefixText: '₱ ',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(
                      value: 'Utilities',
                      child: Text('Utilities'),
                    ),
                    DropdownMenuItem(value: 'School', child: Text('School')),
                    DropdownMenuItem(
                      value: 'Transport',
                      child: Text('Transport'),
                    ),
                    DropdownMenuItem(value: 'Food', child: Text('Food')),
                    DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: (v) => setDlg(() => category = v ?? 'Utilities'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'Method'),
                  items: const [
                    DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'GCash', child: Text('GCash')),
                    DropdownMenuItem(value: 'Maya', child: Text('Maya')),
                    DropdownMenuItem(value: 'Bank', child: Text('Bank / Card')),
                  ],
                  onChanged: (v) => setDlg(() => method = v ?? 'Cash'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.check_rounded),
              onPressed: () {
                final m = Money.tryParse(amtCtrl.text);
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
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final m = Money.tryParse(amtCtrl.text);
      if (m != null && m.centavos > 0 && titleCtrl.text.trim().isNotEmpty) {
        final id = (existing?['id'] as String?) ?? _uuid.v4();
        await ref
            .read(appDatabaseProvider)
            .putRecord(StorageStores.recurringExpenses, id, {
              'id': id,
              'title': titleCtrl.text.trim(),
              'amountCentavos': m.centavos,
              'category': category,
              'paymentMethod': method,
              'lastGeneratedDate':
                  (existing?['lastGeneratedDate'] as String?) ?? '',
            });
        await _loadRecurring();
      }
    }
  }

  Future<void> _deleteRecurring(Map<String, dynamic> rec) async {
    final ok = await showConfirmDeleteDialog(
      context,
      title: 'Delete Recurring Bill?',
      message: 'Remove "${rec['title']}"?',
    );
    if (!ok) return;
    await ref
        .read(appDatabaseProvider)
        .deleteRecord(StorageStores.recurringExpenses, rec['id'] as String);
    await _loadRecurring();
  }

  Future<void> _postDueIdempotent(Map<String, dynamic> rec) async {
    final nowLocal = DateTime.now();
    final today =
        '${nowLocal.year}-${nowLocal.month.toString().padLeft(2, '0')}-${nowLocal.day.toString().padLeft(2, '0')}';
    final amt = (rec['amountCentavos'] as num).toInt();
    final title = rec['title'] as String;
    final alreadyInLedgerToday = ref.read(transactionsProvider).any((t) {
      if (t.type != TransactionType.expense) return false;
      final occ = t.occurredAt.toLocal();
      final sameDay =
          occ.year == nowLocal.year &&
          occ.month == nowLocal.month &&
          occ.day == nowLocal.day;
      return t.idempotencyKey == 'rec_${rec['id']}_$today' ||
          (sameDay && t.title == title && t.amountCentavos == amt);
    });
    if (alreadyInLedgerToday) {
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
            title: title,
            type: TransactionType.expense,
            amountCentavos: amt,
            category: (rec['category'] as String?) ?? 'Utilities',
            paymentMethod: (rec['paymentMethod'] as String?) ?? 'Cash',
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
          searchText: title,
        );
    await _loadRecurring();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logged "$title" to Expenses.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataEpochProvider, (_, _) => _loadRecurring());
    final txs = ref.watch(transactionsProvider);
    final announcements = ref.watch(announcementsProvider);
    final schoolPay = announcements
        .where((a) => a.detectedAmountsCentavos.isNotEmpty)
        .toList();
    final nowLocal = DateTime.now();
    final today =
        '${nowLocal.year}-${nowLocal.month.toString().padLeft(2, '0')}-${nowLocal.day.toString().padLeft(2, '0')}';

    bool isLoggedToday(Map<String, dynamic> r) {
      final amt = (r['amountCentavos'] as num).toInt();
      final title = r['title'] as String;
      return txs.any((t) {
        if (t.type != TransactionType.expense) return false;
        final occ = t.occurredAt.toLocal();
        final sameDay =
            occ.year == nowLocal.year &&
            occ.month == nowLocal.month &&
            occ.day == nowLocal.day;
        return t.idempotencyKey == 'rec_${r['id']}_$today' ||
            (sameDay && t.title == title && t.amountCentavos == amt);
      });
    }

    final schoolPayCard = GlassCard(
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
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final amtCentavos in a.detectedAmountsCentavos)
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.receipt_long_rounded, size: 15),
                            onPressed: () => showConfirmedTransactionDialog(
                              context: context,
                              ref: ref,
                              initialTitle: a.title,
                              initialCentavos: amtCentavos,
                              initialCategory: 'School',
                            ),
                            label: Text(
                              'Record ${AppStrings.formatPhpFromCentavos(amtCentavos)}',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );

    final recurringCard = GlassCard(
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
              Builder(
                builder: (context) {
                  final loggedToday = isLoggedToday(r);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => _addOrEditRecurring(r),
                    title: Text(r['title'] as String),
                    subtitle: Text(
                      '${AppStrings.formatPhpFromCentavos((r['amountCentavos'] as num).toInt())} · ${(r['category'] as String?) ?? 'Utilities'}'
                      '${loggedToday ? ' · Logged Today' : ''}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton.tonal(
                          onPressed: loggedToday
                              ? null
                              : () => _postDueIdempotent(r),
                          child: Text(loggedToday ? 'Logged' : 'Log Today'),
                        ),
                        IconButton(
                          tooltip: 'Delete recurring bill',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => _deleteRecurring(r),
                        ),
                      ],
                    ),
                  );
                },
              ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.recurringMode ? 'Recurring Expenses' : 'SchoolPay Radar',
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditRecurring(),
        icon: const Icon(Icons.repeat_rounded),
        label: const Text('Add Recurring'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: widget.recurringMode
            ? [recurringCard, const SizedBox(height: 12), schoolPayCard]
            : [schoolPayCard, const SizedBox(height: 12), recurringCard],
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
    final entries = summary.expenseByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalExp = summary.expenseCentavos;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Financial Analytics & Forecast'),
        actions: [
          IconButton(
            tooltip: 'No-Spend Calendar',
            onPressed: () => context.push('/finance/nospend'),
            icon: const Icon(Icons.event_available_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FINANCIAL ANALYTICS ENGINE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Total Spent: ${AppStrings.formatPhpFromCentavos(totalExp)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Categories',
                        value: '${entries.length}',
                        icon: Icons.pie_chart_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: '7d Est.',
                        value: AppStrings.formatPhpFromCentavos(forecast7d),
                        icon: Icons.trending_up_rounded,
                        accent: AppColors.amber,
                      ),
                    ),
                  ],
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
                  'Spending by Category',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (entries.isEmpty)
                  const Text('Record expenses to visualize category breakdown.')
                else ...[
                  SizedBox(
                    height: 180,
                    child: PieChart(
                      PieChartData(
                        sections: [
                          for (int i = 0; i < entries.length; i++)
                            PieChartSectionData(
                              value: entries[i].value / 100,
                              color: palette[i % palette.length],
                              title: totalExp > 0
                                  ? '${((entries[i].value / totalExp) * 100).round()}%'
                                  : '',
                              radius: 60,
                              titleStyle: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (int i = 0; i < entries.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: palette[i % palette.length],
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(entries[i].key)),
                          Text(
                            '${AppStrings.formatPhpFromCentavos(entries[i].value)} (${totalExp > 0 ? ((entries[i].value / totalExp) * 100).toStringAsFixed(0) : 0}%)',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                ],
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
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => context.push('/finance/nospend'),
                  icon: const Icon(Icons.event_available_rounded),
                  label: const Text('Open No-Spend Calendar'),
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
class ReceiptVaultScreen extends ConsumerStatefulWidget {
  const ReceiptVaultScreen({super.key});

  @override
  ConsumerState<ReceiptVaultScreen> createState() => _ReceiptVaultScreenState();
}

class _ReceiptVaultScreenState extends ConsumerState<ReceiptVaultScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final allReceipts = ref
        .watch(transactionsProvider)
        .where(
          (t) =>
              t.receiptPath != null ||
              t.notes.toLowerCase().contains('receipt'),
        )
        .toList();
    final q = _search.trim().toLowerCase();
    final receipts = q.isEmpty
        ? allReceipts
        : allReceipts
              .where(
                (r) =>
                    r.title.toLowerCase().contains(q) ||
                    r.notes.toLowerCase().contains(q) ||
                    r.category.toLowerCase().contains(q),
              )
              .toList();
    final totalExpenseCentavos = receipts
        .where((r) => r.type == TransactionType.expense)
        .fold<int>(0, (s, r) => s + r.amountCentavos);
    final totalIncomeCentavos = receipts
        .where((r) => r.type == TransactionType.income)
        .fold<int>(0, (s, r) => s + r.amountCentavos);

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
                        label: 'Expense Receipts',
                        value: Money(totalExpenseCentavos).format(),
                        icon: Icons.receipt_long_rounded,
                        accent: AppColors.coral,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Income Slips',
                        value: Money(totalIncomeCentavos).format(),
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
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Search receipt records...',
            ),
            onChanged: (v) => setState(() => _search = v),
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
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      title: FuturisticDialogHeader(
                        icon: Icons.receipt_long_rounded,
                        title: r.title,
                        subtitle:
                            '${r.category} · ${r.paymentMethod} · ${AppStrings.formatDate(r.occurredAt)}',
                        accent: AppColors.cyan,
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.money.format(),
                            style: Theme.of(ctx).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(r.notes.isEmpty ? 'No additional notes.' : r.notes),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            showConfirmedTransactionDialog(
                              context: context,
                              ref: ref,
                              existing: r,
                            );
                          },
                          child: const Text('Edit'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.receipt_rounded,
                        color: AppColors.cyan,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              '${AppStrings.formatDate(r.occurredAt)} · ${r.notes}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        r.money.format(),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Edit receipt record',
                        icon: const Icon(Icons.edit_rounded, size: 19),
                        onPressed: () => showConfirmedTransactionDialog(
                          context: context,
                          ref: ref,
                          existing: r,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Delete receipt record',
                        icon: const Icon(Icons.delete_outline_rounded, size: 19),
                        onPressed: () async {
                          final ok = await showConfirmDeleteDialog(
                            context,
                            title: 'Delete Receipt Record?',
                            message: 'Remove "${r.title}" (${r.money.format()})?',
                          );
                          if (ok) {
                            if ((r.type == TransactionType.savingsTransferIn ||
                                    r.type ==
                                        TransactionType.savingsTransferOut) &&
                                r.savingsGoalId != null) {
                              final goal = ref
                                  .read(savingsGoalsProvider)
                                  .where((g) => g.id == r.savingsGoalId)
                                  .firstOrNull;
                              if (goal != null) {
                                final reversed =
                                    r.type == TransactionType.savingsTransferIn
                                    ? goal.savedCentavos - r.amountCentavos
                                    : goal.savedCentavos + r.amountCentavos;
                                if (reversed < 0) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Cannot delete deposit: "${goal.name}" depends on it.',
                                        ),
                                      ),
                                    );
                                  }
                                  return;
                                }
                                await ref
                                    .read(savingsGoalsProvider.notifier)
                                    .upsert(
                                      goal.copyWith(
                                        savedCentavos: reversed.clamp(
                                          0,
                                          Money.maxCentavos,
                                        ),
                                        updatedAt: DateTime.now().toUtc(),
                                      ),
                                    );
                              }
                            }
                            await ref
                                .read(transactionsProvider.notifier)
                                .remove(r.id);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class NoSpendCalendarScreen extends ConsumerStatefulWidget {
  const NoSpendCalendarScreen({super.key});

  @override
  ConsumerState<NoSpendCalendarScreen> createState() =>
      _NoSpendCalendarScreenState();
}

class _NoSpendCalendarScreenState extends ConsumerState<NoSpendCalendarScreen> {
  late DateTime _viewedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  static const _monthNames = [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  void _showDaySheet(
    BuildContext context,
    int day,
    List<LedgerTransactionModel> dayTxs,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_monthNames[_viewedMonth.month]} $day, ${_viewedMonth.year}',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (dayTxs.isEmpty)
              const Text('Clean day — no discretionary expenses logged.')
            else
              for (final t in dayTxs)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.title),
                  subtitle: Text(
                    '${t.category} · ${t.isEssential ? "Essential" : "Discretionary"}',
                  ),
                  trailing: Text(t.money.format()),
                ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(transactionsProvider);
    final now = DateTime.now();
    final viewedMonthStart = DateTime(_viewedMonth.year, _viewedMonth.month);
    final currentMonthStart = DateTime(now.year, now.month);
    final isCurrentMonth = viewedMonthStart == currentMonthStart;
    final isFutureMonth = viewedMonthStart.isAfter(currentMonthStart);
    final daysInMonth =
        DateTime(_viewedMonth.year, _viewedMonth.month + 1, 0).day;
    final elapsedDays = isFutureMonth
        ? 0
        : (isCurrentMonth ? now.day : daysInMonth);
    final leadingBlanks =
        DateTime(_viewedMonth.year, _viewedMonth.month, 1).weekday - 1;
    final discretionaryDays = <int>{};
    for (final t in txs) {
      final local = t.occurredAt.toLocal();
      if (t.type == TransactionType.expense &&
          !t.isEssential &&
          local.year == _viewedMonth.year &&
          local.month == _viewedMonth.month) {
        discretionaryDays.add(local.day);
      }
    }
    final cleanDays = List.generate(
      elapsedDays,
      (i) => i + 1,
    ).where((d) => !discretionaryDays.contains(d)).length;
    var streak = 0;
    for (int d = elapsedDays; d >= 1; d--) {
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
                        value: '$cleanDays / $elapsedDays',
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() {
                        _viewedMonth = DateTime(
                          _viewedMonth.year,
                          _viewedMonth.month - 1,
                        );
                      }),
                    ),
                    Text(
                      '${_monthNames[_viewedMonth.month]} ${_viewedMonth.year}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() {
                        _viewedMonth = DateTime(
                          _viewedMonth.year,
                          _viewedMonth.month + 1,
                        );
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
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
                    final isFuture =
                        _viewedMonth.isAfter(DateTime(now.year, now.month)) ||
                        (isCurrentMonth && day > now.day);
                    final isToday = isCurrentMonth && day == now.day;
                    final isSpend = discretionaryDays.contains(day);
                    final dayTxs = txs.where((t) {
                      final local = t.occurredAt.toLocal();
                      return local.year == _viewedMonth.year &&
                          local.month == _viewedMonth.month &&
                          local.day == day;
                    }).toList();
                    final bg = isFuture
                        ? AppColors.midnight.withValues(alpha: 0.35)
                        : (isSpend
                              ? AppColors.amber.withValues(alpha: 0.25)
                              : AppColors.emerald.withValues(alpha: 0.24));
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _showDaySheet(context, day, dayTxs),
                      child: Container(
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
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: isFuture ? AppColors.slateMuted : null,
                                fontWeight: isToday
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                const Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Chip(
                      avatar: Icon(
                        Icons.circle,
                        size: 12,
                        color: AppColors.emerald,
                      ),
                      label: Text('No-Spend Day'),
                    ),
                    Chip(
                      avatar: Icon(
                        Icons.circle,
                        size: 12,
                        color: AppColors.amber,
                      ),
                      label: Text('Discretionary Spend'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
