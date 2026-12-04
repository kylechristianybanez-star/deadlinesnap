import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';

/// #94 SmartSearch — unified local indexed search across tasks, notes,
/// announcements, subjects, schedules, and transactions.
class SmartSearchScreen extends ConsumerStatefulWidget {
  const SmartSearchScreen({super.key});

  @override
  ConsumerState<SmartSearchScreen> createState() => _SmartSearchScreenState();
}

class _SmartSearchScreenState extends ConsumerState<SmartSearchScreen> {
  final _ctrl = TextEditingController();
  List<SearchHit> _hits = [];
  bool _loading = false;

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _hits = []);
      return;
    }
    setState(() => _loading = true);
    final res = await ref.read(appDatabaseProvider).searchAll(query);
    if (mounted) {
      setState(() {
        _hits = res;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SmartSearch (Local Index)')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _ctrl,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search tasks, notes, announcements, expenses...',
              ),
              onChanged: _runSearch,
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: _hits.isEmpty
                ? const Center(
                    child: Text('Enter keywords to search all local records.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _hits.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final h = _hits[i];
                      return GlassCard(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Chip(label: Text(h.store)),
                          title: Text(h.title),
                          subtitle: Text(
                            h.snippet,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
