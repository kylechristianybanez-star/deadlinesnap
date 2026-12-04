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

  Future<void> _openCreateGoal() async {
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final weeklyCtrl = TextEditingController(text: '150');
    bool isEmergency = false;
    bool isEnvelope = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Savings Goal / Envelope'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Goal Name *',
                    hintText: 'e.g., Thesis Printing Fund',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: targetCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Target Amount (PHP) *',
                    hintText: 'e.g., 2500.00',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: weeklyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Weekly Plan (PHP)',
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
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Create'),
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
              id: _uuid.v4(),
              name: nameCtrl.text.trim(),
              targetCentavos: target.centavos,
              savedCentavos: 0,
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isDeposit ? 'Add to ${goal.name}' : 'Withdraw from ${goal.name}',
        ),
        content: TextField(
          controller: amtCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Amount (PHP)',
            hintText: '0.00',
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
              if (m == null || m.centavos <= 0) return;
              if (!isDeposit && m.centavos > goal.savedCentavos) return;
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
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
              paymentMethod: 'Allocation',
              occurredAt: now,
              savingsGoalId: goal.id,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(savingsGoalsProvider);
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

    return Scaffold(
      appBar: AppBar(title: const Text('SaveSnap & Virtual Envelopes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateGoal,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Goal'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const GlassCard(
            child: Text(
              'Virtual Envelopes & Goals track your personal cash allocations only. DeadlineSnap is not a bank and holds no funds.',
            ),
          ),
          if (!_reminderDismissed && goals.isNotEmpty) ...[
            const SizedBox(height: 10),
            GlassCard(
              borderColor: AppColors.cyan,
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.cyan,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Weekly Savings Check-in: Record your planned allocation when ready.',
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
          for (final g in goals)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            g.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (g.isEmergencyFund)
                          const Chip(label: Text('Emergency')),
                        if (g.isEnvelope) const Chip(label: Text('Envelope')),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${AppStrings.formatPhpFromCentavos(g.savedCentavos)} / ${AppStrings.formatPhpFromCentavos(g.targetCentavos)} (${(g.progressRatio * 100).toStringAsFixed(0)}%)',
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: g.progressRatio),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.tonal(
                          onPressed: () =>
                              _recordAllocation(g, isDeposit: true),
                          child: const Text('Add Allocation'),
                        ),
                        OutlinedButton(
                          onPressed: g.savedCentavos > 0
                              ? () => _recordAllocation(g, isDeposit: false)
                              : null,
                          child: const Text('Withdraw / Correct'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Savings Simulator (Arithmetic Only)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text('Target: ₱$_simTargetPesos · Weekly: ₱$_simWeeklyPesos'),
                Slider(
                  min: 50,
                  max: 2000,
                  divisions: 39,
                  value: _simWeeklyPesos.toDouble(),
                  onChanged: (v) => setState(() => _simWeeklyPesos = v.round()),
                ),
                Slider(
                  min: 500,
                  max: 20000,
                  divisions: 39,
                  value: _simTargetPesos.toDouble(),
                  onChanged: (v) => setState(() => _simTargetPesos = v.round()),
                ),
                Text('Estimated timeline: $simWeeks weeks'),
              ],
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
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(h.title),
                      trailing: Text(h.money.format()),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
