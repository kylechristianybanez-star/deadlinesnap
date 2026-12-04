import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';
import '../../domain/calculator/safe_calculator_engine.dart';
import '../../domain/models/app_models.dart';
import '../finance/finance_screens.dart';

const _uuid = Uuid();

/// #68 Basic, #69 Scientific, #72 Calculation History,
/// #73 Add to Expenses, #74 Add to Savings, #75 Add to Income, #76 Split & Save.
class CalculatorScreen extends ConsumerStatefulWidget {
  const CalculatorScreen({super.key});

  @override
  ConsumerState<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends ConsumerState<CalculatorScreen> {
  final _exprCtrl = TextEditingController();
  bool _degrees = true;
  bool _scientific = false;
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.calcHistory);
    if (mounted) setState(() => _history = rows);
  }

  Future<void> _evaluateAndSave() async {
    final res = SafeCalculatorEngine.evaluate(
      _exprCtrl.text,
      degrees: _degrees,
    );
    if (!res.isOk) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error ?? 'Invalid expression')),
      );
      return;
    }
    final id = _uuid.v4();
    await ref.read(appDatabaseProvider).putRecord(
      StorageStores.calcHistory,
      id,
      {
        'id': id,
        'expression': _exprCtrl.text.trim(),
        'result': res.value!,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      },
    );
    await _loadHistory();
  }

  Future<void> _addToSavings(int centavos) async {
    final goals = ref.read(savingsGoalsProvider);
    if (goals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create a Savings Goal in SaveSnap first.'),
        ),
      );
      return;
    }
    SavingsGoalModel selected = goals.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Result to Savings Goal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Amount: ${AppStrings.formatPhpFromCentavos(centavos)}'),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selected.id,
                items: goals
                    .map(
                      (g) => DropdownMenuItem(value: g.id, child: Text(g.name)),
                    )
                    .toList(),
                onChanged: (id) {
                  final found = goals.where((g) => g.id == id).firstOrNull;
                  if (found != null) setS(() => selected = found);
                },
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
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final now = DateTime.now().toUtc();
      await ref
          .read(savingsGoalsProvider.notifier)
          .upsert(
            selected.copyWith(
              savedCentavos: selected.savedCentavos + centavos,
              updatedAt: now,
            ),
          );
      await ref
          .read(transactionsProvider.notifier)
          .upsert(
            LedgerTransactionModel(
              id: _uuid.v4(),
              title: 'Calculator to ${selected.name}',
              type: TransactionType.savingsTransferIn,
              amountCentavos: centavos,
              category: 'Savings',
              paymentMethod: 'Allocation',
              occurredAt: now,
              savingsGoalId: selected.id,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
  }

  Future<void> _splitAndSave() async {
    final items = SafeCalculatorEngine.splitAdditiveCentavos(_exprCtrl.text);
    if (items == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Use an additive expression like "120 + 45.50 + 30".'),
        ),
      );
      return;
    }
    int saved = 0;
    for (int i = 0; i < items.length; i++) {
      if (!mounted) return;
      final ok = await showConfirmedTransactionDialog(
        context: context,
        ref: ref,
        initialTitle: 'Split Item ${i + 1}',
        initialCentavos: items[i].centavos,
      );
      if (ok) saved++;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved $saved of ${items.length} split items.')),
      );
    }
  }

  @override
  void dispose() {
    _exprCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = SafeCalculatorEngine.evaluate(
      _exprCtrl.text,
      degrees: _degrees,
    );
    final int? centavos = live.isOk && live.value! > 0
        ? (live.value! * 100).round().clamp(1, Money.maxCentavos)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Safe Calculator'),
        actions: [
          TextButton(
            onPressed: () => setState(() => _degrees = !_degrees),
            child: Text(_degrees ? 'DEG' : 'RAD'),
          ),
          IconButton(
            tooltip: 'Toggle Scientific Keypad',
            onPressed: () => setState(() => _scientific = !_scientific),
            icon: Icon(
              _scientific ? Icons.functions_rounded : Icons.calculate_rounded,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _exprCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Expression',
                    hintText: 'e.g., (120 + 45.50) * 2 or sin(30) + sqrt(16)',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                Text(
                  live.isOk
                      ? '= ${live.value!.toStringAsFixed(live.value! == live.value!.truncateToDouble() ? 0 : 6)}'
                      : (live.error ?? ''),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: live.isOk ? AppColors.cyan : AppColors.amber,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tok in [
                      '7',
                      '8',
                      '9',
                      '/',
                      '4',
                      '5',
                      '6',
                      '*',
                      '1',
                      '2',
                      '3',
                      '-',
                      '0',
                      '.',
                      '(',
                      ')',
                      '+',
                      '^',
                      '!',
                      if (_scientific) ...[
                        'sin(',
                        'cos(',
                        'tan(',
                        'sqrt(',
                        'ln(',
                        'log(',
                        'pi',
                        'e',
                      ],
                    ])
                      OutlinedButton(
                        onPressed: () => setState(() => _exprCtrl.text += tok),
                        child: Text(tok),
                      ),
                    FilledButton(
                      onPressed: _evaluateAndSave,
                      child: const Text('='),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _exprCtrl.clear()),
                      child: const Text('Clear'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: centavos == null
                    ? null
                    : () => showConfirmedTransactionDialog(
                        context: context,
                        ref: ref,
                        initialType: TransactionType.expense,
                        initialCentavos: centavos,
                      ),
                child: const Text('Add to Expenses'),
              ),
              FilledButton.tonal(
                onPressed: centavos == null
                    ? null
                    : () => _addToSavings(centavos),
                child: const Text('Add to Savings'),
              ),
              FilledButton.tonal(
                onPressed: centavos == null
                    ? null
                    : () => showConfirmedTransactionDialog(
                        context: context,
                        ref: ref,
                        initialType: TransactionType.income,
                        initialCentavos: centavos,
                      ),
                child: const Text('Add to Income'),
              ),
              OutlinedButton(
                onPressed: _splitAndSave,
                child: const Text('Split & Save'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Calculation History (${_history.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    TextButton(
                      onPressed: () async {
                        await ref
                            .read(appDatabaseProvider)
                            .clearStore(StorageStores.calcHistory);
                        await _loadHistory();
                      },
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                for (final h in _history.take(8))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${h['expression']} = ${h['result']}'),
                    trailing: IconButton(
                      tooltip: 'Copy result',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: '${h['result']}'),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied result.')),
                        );
                      },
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

/// #70 Unit Converter.
class UnitConverterScreen extends StatefulWidget {
  const UnitConverterScreen({super.key});

  @override
  State<UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<UnitConverterScreen> {
  String _category = 'Length';
  String _from = 'km';
  String _to = 'm';
  final _valCtrl = TextEditingController(text: '1');

  List<String> get _units => _category == 'Temperature'
      ? const ['C', 'F', 'K']
      : UnitConverterEngine.linearFactorsToBase[_category]!.keys.toList();

  @override
  void dispose() {
    _valCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = [
      ...UnitConverterEngine.linearFactorsToBase.keys,
      'Temperature',
    ];
    final val = double.tryParse(_valCtrl.text.trim()) ?? 0;
    final out = UnitConverterEngine.convert(
      category: _category,
      fromUnit: _from,
      toUnit: _to,
      value: val,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Unit Converter')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _category = v;
                      _from = _units.first;
                      _to = _units.length > 1 ? _units[1] : _units.first;
                    });
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _valCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Value'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _from,
                        decoration: const InputDecoration(labelText: 'From'),
                        items: _units
                            .map(
                              (u) => DropdownMenuItem(value: u, child: Text(u)),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _from = v ?? _from),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _to,
                        decoration: const InputDecoration(labelText: 'To'),
                        items: _units
                            .map(
                              (u) => DropdownMenuItem(value: u, child: Text(u)),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _to = v ?? _to),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '= ${out.toStringAsFixed(4)} $_to',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #71 Percentage Calculator.
class PercentageCalculatorScreen extends StatefulWidget {
  const PercentageCalculatorScreen({super.key});

  @override
  State<PercentageCalculatorScreen> createState() =>
      _PercentageCalculatorScreenState();
}

class _PercentageCalculatorScreenState
    extends State<PercentageCalculatorScreen> {
  final _aCtrl = TextEditingController(text: '20');
  final _bCtrl = TextEditingController(text: '500');
  String _mode = 'of'; // of, isWhatPct, change, reverseDiscount

  @override
  void dispose() {
    _aCtrl.dispose();
    _bCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = double.tryParse(_aCtrl.text.trim()) ?? 0;
    final b = double.tryParse(_bCtrl.text.trim()) ?? 0;
    String resultText;
    switch (_mode) {
      case 'isWhatPct':
        resultText = b == 0
            ? 'Cannot divide by 0'
            : '${((a / b) * 100).toStringAsFixed(2)}%';
      case 'change':
        resultText = a == 0
            ? 'Base cannot be 0'
            : '${(((b - a) / a) * 100).toStringAsFixed(2)}%';
      case 'reverseDiscount':
        final denom = 1 - (a / 100);
        resultText = denom <= 0
            ? 'Invalid discount %'
            : 'Original: ${(b / denom).toStringAsFixed(2)}';
      case 'of':
      default:
        resultText = ((a / 100) * b).toStringAsFixed(2);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Percentage Calculator')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _mode,
                  decoration: const InputDecoration(labelText: 'Mode'),
                  items: const [
                    DropdownMenuItem(
                      value: 'of',
                      child: Text('What is A% of B?'),
                    ),
                    DropdownMenuItem(
                      value: 'isWhatPct',
                      child: Text('A is what % of B?'),
                    ),
                    DropdownMenuItem(
                      value: 'change',
                      child: Text('% Change from A to B'),
                    ),
                    DropdownMenuItem(
                      value: 'reverseDiscount',
                      child: Text(
                        'Original price before A% discount (final = B)',
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _mode = v ?? 'of'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _aCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'A'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _bCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'B'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                Text(
                  resultText,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #77 Expense Split Calculator — exact centavo allocation & remainder handling.
class ExpenseSplitScreen extends StatefulWidget {
  const ExpenseSplitScreen({super.key});

  @override
  State<ExpenseSplitScreen> createState() => _ExpenseSplitScreenState();
}

class _ExpenseSplitScreenState extends State<ExpenseSplitScreen> {
  final _totalCtrl = TextEditingController(text: '100.00');
  int _people = 3;

  @override
  void dispose() {
    _totalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = Money.tryParse(_totalCtrl.text);
    final shares = m != null && m.centavos >= 0
        ? ExpenseSplitCalculator.splitEqual(
            totalCentavos: m.centavos,
            peopleCount: _people,
          )
        : const <int>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Expense Split Calculator')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Exact centavo allocation (no actual money transfer initiated).',
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _totalCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Total (PHP)'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('People: $_people'),
                    Expanded(
                      child: Slider(
                        min: 2,
                        max: 20,
                        divisions: 18,
                        value: _people.toDouble(),
                        onChanged: (v) => setState(() => _people = v.round()),
                      ),
                    ),
                  ],
                ),
                const Divider(),
                for (int i = 0; i < shares.length; i++)
                  Text(
                    'Person ${i + 1}: ${AppStrings.formatPhpFromCentavos(shares[i])}',
                  ),
                if (shares.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Verified Sum: ${AppStrings.formatPhpFromCentavos(shares.fold(0, (a, b) => a + b))}',
                      style: const TextStyle(color: AppColors.emerald),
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
