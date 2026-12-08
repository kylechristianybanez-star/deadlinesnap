import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_router.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/app_repositories.dart';
import 'features/security/security_screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  await container.read(appDatabaseProvider).init();
  await Future.wait([
    container.read(preferencesProvider.notifier).load(),
    container.read(tasksProvider.notifier).load(),
    container.read(taskHistoryProvider.notifier).load(),
    container.read(subjectsProvider.notifier).load(),
    container.read(semestersProvider.notifier).load(),
    container.read(schedulesProvider.notifier).load(),
    container.read(announcementsProvider.notifier).load(),
    container.read(transactionsProvider.notifier).load(),
    container.read(savingsGoalsProvider.notifier).load(),
    container.read(quickNotesProvider.notifier).load(),
    container.read(flashcardsProvider.notifier).load(),
    container.read(gradesProvider.notifier).load(),
    container.read(budgetProvider.notifier).load(),
  ]);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const DeadlineSnapApp(),
    ),
  );
}

class DeadlineSnapApp extends ConsumerStatefulWidget {
  const DeadlineSnapApp({super.key, this.initialLocation = AppRoutes.splash});

  final String initialLocation;

  @override
  ConsumerState<DeadlineSnapApp> createState() => _DeadlineSnapAppState();
}

class _DeadlineSnapAppState extends ConsumerState<DeadlineSnapApp> {
  late final _router = createAppRouter(initialLocation: widget.initialLocation);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  ThemeMode _resolveThemeMode(String name) {
    switch (name) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(performanceMode: prefs.performanceMode),
      darkTheme: AppTheme.dark(performanceMode: prefs.performanceMode),
      themeMode: _resolveThemeMode(prefs.themeModeName),
      locale: Locale(prefs.languageCode),
      supportedLocales: const [Locale('en'), Locale('fil')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: _router,
      builder: (context, child) =>
          AppLockGate(child: child ?? const SizedBox.shrink()),
    );
  }
}
