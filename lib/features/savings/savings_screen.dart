import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../domain/models/app_models.dart';

const _uuid = Uuid();

/// #60 SaveSnap, #61 Savings Planner, #62 Savings Simulator,
/// #63 Virtual Savings Envelopes, #64 Emergency Fund, #65 Savings History,
/// #66 Savings Reminders, #67 Savings Progress.
class SavingsScreen extends ConsumerStatefulWidget {
  const SavingsScreen({super.key});

  @override
  ConsumerState<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends ConsumerState<SavingsScreen> {
  int _simWeeklyPesos = 200;
  int _simTargetPesos = 5000;
  bool _reminderDismissed = false;
  String _selectedWallet = 'Cash';

  Future<void> _openGoalEditor([SavingsGoalModel? existing]) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final targetCtrl = TextEditingController(
      text: existing != null
          ? (existing.targetCentavos / 100).toStringAsFixed(2)
          : '',
    );
    final weeklyCtrl = TextEditingController(
      text: existing != null
          ? (existing.weeklyContributionCentavos / 100).toStringAsFixed(2)
          : '150',
    );
    bool isEmergency = existing?.isEmergencyFund ?? false;
    bool isEnvelope = existing?.isEnvelope ?? false;
    String? errorMsg;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: FuturisticDialogHeader(
            icon: Icons.savings_rounded,
            title: isEdit ? 'Edit Savings Goal' : 'New Savings Goal',
            subtitle: 'Track cash allocations visually',
            accent: AppColors.cyan,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Goal Name *',
                    hintText: 'e.g., Thesis Printing Fund',
                    prefixIcon: Icon(Icons.flag_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: targetCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Target Amount (PHP) *',
                    hintText: 'e.g., 2500.00',
                    prefixText: '₱ ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: weeklyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Weekly Plan (PHP)',
                    prefixText: '₱ ',
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isEmergency,
                  onChanged: (v) => setS(() => isEmergency = v ?? false),
                  title: const Text('Emergency Fund Tracker'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isEnvelope,
                  onChanged: (v) => setS(() => isEnvelope = v ?? false),
                  title: const Text(
                    'Virtual Envelope (record only, not a bank)',
                  ),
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
            FilledButton(
              onPressed: () {
                final m = Money.tryParse(targetCtrl.text);
                if (nameCtrl.text.trim().isEmpty ||
                    m == null ||
                    m.centavos <= 0) {
                  setS(() => errorMsg = 'Enter a goal name and valid target amount.');
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a goal name and valid target amount.'),
                    ),
                  );
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: Text(isEdit ? 'Save Changes' : 'Create'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      final target = Money.tryParse(targetCtrl.text)!;
      final weekly = Money.tryParse(weeklyCtrl.text) ?? Money.zero;
      await ref
          .read(savingsGoalsProvider.notifier)
          .upsert(
            SavingsGoalModel(
              id: existing?.id ?? _uuid.v4(),
              name: nameCtrl.text.trim(),
              targetCentavos: target.centavos,
              savedCentavos: existing?.savedCentavos ?? 0,
              isEmergencyFund: isEmergency,
              isEnvelope: isEnvelope,
              weeklyContributionCentavos: weekly.centavos,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    }
  }

  Future<void> _recordAllocation(
    SavingsGoalModel goal, {
    required bool isDeposit,
  }) async {
    final amtCtrl = TextEditingController();
    String wallet = _selectedWallet;
    String? errorMsg;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: FuturisticDialogHeader(
            icon: isDeposit
                ? Icons.add_card_rounded
                : Icons.remove_circle_outline_rounded,
            title: isDeposit ? 'Add to ${goal.name}' : 'Withdraw from ${goal.name}',
            subtitle: 'Saved: ${AppStrings.formatPhpFromCentavos(goal.savedCentavos)}',
            accent: isDeposit ? AppColors.emerald : AppColors.amber,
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
                    labelText: 'Amount (PHP)',
                    hintText: '0.00',
                    prefixText: '₱ ',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [50, 100, 250, 500, 1000])
                      ActionChip(
                        label: Text('₱$preset'),
                        onPressed: () => setS(() => amtCtrl.text = '$preset'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  isDeposit ? 'From Wallet' : 'Return to Wallet',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final w in const ['Cash', 'GCash', 'Maya', 'Bank'])
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(w),
                        selected: wallet == w,
                        onSelected: (_) => setS(() => wallet = w),
                      ),
                  ],
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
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
          FilledButton(
            onPressed: () {
              final m = Money.tryParse(amtCtrl.text);
              if (m == null || m.centavos <= 0) {
                setS(() => errorMsg = 'Enter a positive amount.');
                return;
              }
              if (!isDeposit && m.centavos > goal.savedCentavos) {
                setS(() => errorMsg = 'Withdrawal exceeds saved amount.');
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
      ),
    );

    if (ok == true && mounted) {
      if (ref.read(preferencesProvider).hapticsEnabled) {
        HapticFeedback.lightImpact();
      }
      final m = Money.tryParse(amtCtrl.text)!;
      final now = DateTime.now().toUtc();
      final nextSaved = isDeposit
          ? goal.savedCentavos + m.centavos
          : goal.savedCentavos - m.centavos;

      await ref
          .read(savingsGoalsProvider.notifier)
          .upsert(goal.copyWith(savedCentavos: nextSaved, updatedAt: now));
      await ref
          .read(transactionsProvider.notifier)
          .upsert(
            LedgerTransactionModel(
              id: _uuid.v4(),
              title:
                  '${isDeposit ? 'Saved to' : 'Withdrawn from'} ${goal.name}',
              type: isDeposit
                  ? TransactionType.savingsTransferIn
                  : TransactionType.savingsTransferOut,
              amountCentavos: m.centavos,
              category: 'Savings',
              paymentMethod: wallet,
              occurredAt: now,
              savingsGoalId: goal.id,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
  }

  Future<void> _quickDeposit(SavingsGoalModel goal, int pesos) async {
    if (ref.read(preferencesProvider).hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
    final centavos = pesos * 100;
    final now = DateTime.now().toUtc();
    await ref
        .read(savingsGoalsProvider.notifier)
        .upsert(
          goal.copyWith(
            savedCentavos: goal.savedCentavos + centavos,
            updatedAt: now,
          ),
        );
    await ref
        .read(transactionsProvider.notifier)
        .upsert(
          LedgerTransactionModel(
            id: _uuid.v4(),
            title: 'Saved to ${goal.name}',
            type: TransactionType.savingsTransferIn,
            amountCentavos: centavos,
            category: 'Savings',
            paymentMethod: _selectedWallet,
            occurredAt: now,
            savingsGoalId: goal.id,
            createdAt: now,
            updatedAt: now,
          ),
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added ₱$pesos from $_selectedWallet to ${goal.name}!',
          ),
        ),
      );
    }
  }

  Future<void> _deleteGoal(SavingsGoalModel goal) async {
    final linked = ref
        .read(transactionsProvider)
        .where((t) => t.savingsGoalId == goal.id)
        .toList();
    final confirm = await showConfirmDeleteDialog(
      context,
      title: 'Delete Savings Goal?',
      message: linked.isEmpty
          ? 'Remove "${goal.name}" from your active goals?'
          : 'Remove "${goal.name}" and return ${AppStrings.formatPhpFromCentavos(goal.savedCentavos)} to your Ledger/wallet balance?',
    );
    if (confirm && mounted) {
      for (final tx in linked) {
        await ref.read(transactionsProvider.notifier).remove(tx.id);
      }
      await ref.read(savingsGoalsProvider.notifier).remove(goal.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(savingsGoalsProvider);
    final prefs = ref.watch(preferencesProvider);
    final animate = !prefs.performanceMode;
    final history = ref
        .watch(transactionsProvider)
        .where(
          (t) =>
              t.type == TransactionType.savingsTransferIn ||
              t.type == TransactionType.savingsTransferOut,
        )
        .toList();

    final simWeeks = _simWeeklyPesos <= 0
        ? 0
        : (_simTargetPesos / _simWeeklyPesos).ceil();

    int totalSavedCentavos = 0;
    int totalTargetCentavos = 0;
    for (final g in goals) {
      totalSavedCentavos += g.savedCentavos;
      totalTargetCentavos += g.targetCentavos;
    }
    final overallRatio = totalTargetCentavos <= 0
        ? 0.0
        : (totalSavedCentavos / totalTargetCentavos).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(title: const Text('SaveSnap & Virtual Envelopes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openGoalEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Goal'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          AnimatedReveal(
            index: 0,
            enabled: animate,
            child: FuturisticHeroBanner(
              colors: const [
                Color(0xFF0E7490),
                Color(0xFF1D4ED8),
                Color(0xFF4C1D95),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.savings_rounded, color: AppColors.cyan),
                      const SizedBox(width: 8),
                      Text(
                        'Total Saved Across ${goals.length} Goals',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AnimatedPhpText(
                    centavos: totalSavedCentavos,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: overallRatio),
                    duration: const Duration(milliseconds: 350),
                    builder: (context, val, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: val,
                        minHeight: 8,
                        backgroundColor: Colors.black26,
                        color: AppColors.emerald,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Target pool: ${AppStrings.formatPhpFromCentavos(totalTargetCentavos)} (${(overallRatio * 100).toStringAsFixed(0)}%) · Virtual allocations only (not a bank)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!_reminderDismissed && goals.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              borderColor: AppColors.cyan.withValues(alpha: 0.45),
              glowColor: AppColors.cyan,
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.cyan,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Weekly Savings Check-in: Tap +₱50 / +₱100 / +₱500 on any envelope to log a quick allocation.',
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _reminderDismissed = true),
                    child: const Text('Dismiss'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Source Wallet: '),
              for (final w in const ['Cash', 'GCash', 'Maya', 'Bank'])
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(w),
                  selected: _selectedWallet == w,
                  onSelected: (_) => setState(() => _selectedWallet = w),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (goals.isEmpty)
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No Savings Goals Yet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Create a savings goal or emergency fund envelope to track your pesos visually.',
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => _openGoalEditor(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Create First Goal'),
                  ),
                ],
              ),
            ),
          for (int i = 0; i < goals.length; i++)
            _buildGoalCard(context, goals[i], i, animate),
          const SizedBox(height: 8),
          AnimatedReveal(
            index: 2,
            enabled: animate,
            child: GlassCard(
              borderColor: AppColors.cyan.withValues(alpha: 0.35),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_graph_rounded,
                        color: AppColors.cyan,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Savings Timeline Simulator',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cyan.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.cyan.withValues(alpha: 0.35),
                      ),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Row(
                        key: ValueKey('$simWeeks-$_simTargetPesos-$_simWeeklyPesos'),
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Target: ₱$_simTargetPesos · ₱$_simWeeklyPesos / week',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Estimated: $simWeeks weeks',
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        color: AppColors.cyan,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.timelapse_rounded,
                            color: AppColors.cyan,
                            size: 28,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Weekly Savings: ₱$_simWeeklyPesos / wk',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Slider(
                    min: 50,
                    max: 2000,
                    divisions: 39,
                    value: _simWeeklyPesos.toDouble(),
                    onChanged: (v) => setState(() => _simWeeklyPesos = v.round()),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Target Goal: ₱$_simTargetPesos',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Slider(
                    min: 500,
                    max: 20000,
                    divisions: 39,
                    value: _simTargetPesos.toDouble(),
                    onChanged: (v) => setState(() => _simTargetPesos = v.round()),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Savings History (${history.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (history.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('No savings allocation records yet.'),
                  )
                else
                  for (final h in history.take(10))
                    Builder(
                      builder: (context) {
                        final isOut = h.type == TransactionType.savingsTransferOut;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(h.title),
                          subtitle: Text(AppStrings.formatDate(h.occurredAt)),
                          trailing: Text(
                            '${isOut ? '-' : '+'}${h.money.format()}',
                            style: TextStyle(
                              color: isOut ? AppColors.coral : AppColors.emerald,
                              fontWeight: FontWeight.w600,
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

  Widget _buildGoalCard(
    BuildContext context,
    SavingsGoalModel g,
    int index,
    bool animate,
  ) {
    final accent = g.isEmergencyFund ? AppColors.amber : AppColors.emerald;
    final remaining = (g.targetCentavos - g.savedCentavos).clamp(
      0,
      Money.maxCentavos,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedReveal(
        index: index.clamp(0, 6),
        enabled: animate,
        child: GlassCard(
          borderColor: accent.withValues(alpha: 0.35),
          glowColor: accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      g.isEmergencyFund
                          ? Icons.health_and_safety_rounded
                          : Icons.account_balance_wallet_rounded,
                      color: accent,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (g.weeklyContributionCentavos > 0)
                          Text(
                            'Weekly Plan: ${AppStrings.formatPhpFromCentavos(g.weeklyContributionCentavos)}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.slateMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit goal',
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () => _openGoalEditor(g),
                  ),
                  IconButton(
                    tooltip: 'Delete goal',
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    onPressed: () => _deleteGoal(g),
                  ),
                ],
              ),
              if (g.isEmergencyFund || g.isEnvelope) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (g.isEmergencyFund)
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('Emergency'),
                      ),
                    if (g.isEnvelope)
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('Envelope'),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    '${AppStrings.formatPhpFromCentavos(g.savedCentavos)} / ${AppStrings.formatPhpFromCentavos(g.targetCentavos)}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: accent,
                    ),
                  ),
                  Text(
                    '${(g.progressRatio * 100).toStringAsFixed(0)}% · Left ${AppStrings.formatPhpFromCentavos(remaining)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: g.progressRatio),
                duration: const Duration(milliseconds: 350),
                builder: (context, val, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: val,
                    minHeight: 8,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in const [50, 100, 500])
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 16),
                      label: Text('+₱$preset'),
                      onPressed: () => _quickDeposit(g, preset),
                    ),
                  FilledButton.tonal(
                    onPressed: () => _recordAllocation(g, isDeposit: true),
                    child: const Text('Add Custom'),
                  ),
                  OutlinedButton(
                    onPressed: g.savedCentavos > 0
                        ? () => _recordAllocation(g, isDeposit: false)
                        : null,
                    child: const Text('Withdraw'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
