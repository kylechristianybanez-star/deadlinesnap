import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';

/// Non-blocking animated splash screen with reduced-motion alternative (#109).
class AnimatedSplashScreen extends ConsumerStatefulWidget {
  const AnimatedSplashScreen({super.key});

  @override
  ConsumerState<AnimatedSplashScreen> createState() =>
      _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends ConsumerState<AnimatedSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();
    _advance();
  }

  Future<void> _advance() async {
    await Future<void>.delayed(const Duration(milliseconds: 550));
    if (!mounted || _navigated) return;
    _navigated = true;
    final prefs = ref.read(preferencesProvider);
    if (!prefs.onboardingCompleted) {
      context.go('/onboarding');
    } else {
      context.go('/');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? prefs.performanceMode;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final scale = disableAnim
                        ? 1.0
                        : (0.88 + 0.12 * _controller.value);
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      gradient: AppColors.heroGradient,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      size: 46,
                      color: AppColors.ice,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  AppConfig.appName,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Offline-First Student Life OS',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: () async {
                    _navigated = true;
                    final prefs = ref.read(preferencesProvider);
                    if (!prefs.onboardingCompleted) {
                      await ref
                          .read(preferencesProvider.notifier)
                          .update(prefs.copyWith(onboardingCompleted: true));
                    }
                    if (context.mounted) context.go('/');
                  },
                  child: const Text('Skip to Dashboard'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Skippable and replayable onboarding carousel (#110).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _index = 0;

  static const _slides = [
    (
      icon: Icons.document_scanner_rounded,
      color: AppColors.violet,
      title: 'Snap Announcements & Receipts',
      body: 'Turn screenshots, syllabi, and receipts into editable tasks and peso logs locally — zero forced cloud uploads.',
    ),
    (
      icon: Icons.calculate_rounded,
      color: AppColors.cyan,
      title: 'Exact Peso Ledger & Calculator',
      body: 'Track allowance, budgets, and savings goals with integer centavo precision and a built-in scientific calculator.',
    ),
    (
      icon: Icons.auto_awesome_rounded,
      color: AppColors.emerald,
      title: 'Zero-Cost Hybrid Intelligence',
      body: 'Study with offline reviewers, flashcards, and quizzes. Optional cloud AI stays off until verified and consented.',
    ),
  ];

  Future<void> _finish() async {
    final notifier = ref.read(preferencesProvider.notifier);
    final current = ref.read(preferencesProvider);
    await notifier.update(current.copyWith(onboardingCompleted: true));
    if (mounted) context.go('/');
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final strings = AppStrings(
      prefs.languageCode == 'fil' ? AppLanguage.fil : AppLanguage.en,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Welcome'),
        actions: [
          TextButton(onPressed: _finish, child: Text(strings.t('skip_btn'))),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final slide = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: GlassCard(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 36,
                                backgroundColor: slide.color.withValues(
                                  alpha: 0.18,
                                ),
                                child: Icon(
                                  slide.icon,
                                  size: 36,
                                  color: slide.color,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Text(
                                slide.title,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                slide.body,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      if (_index > 0) ...[
                        TextButton.icon(
                          onPressed: () => _pageController.previousPage(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                          ),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text('Back'),
                        ),
                        const SizedBox(width: 8),
                      ],
                      ...List.generate(
                        _slides.length,
                        (i) => Container(
                          width: i == _index ? 22 : 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: i == _index
                                ? AppColors.cyan
                                : AppColors.slateMuted.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
                  ),
                  FilledButton(
                    onPressed: () {
                      if (_index < _slides.length - 1) {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        );
                      } else {
                        _finish();
                      }
                    },
                    child: Text(
                      _index < _slides.length - 1
                          ? strings.t('next_btn')
                          : strings.t('get_started'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dismissible startup free-app & optional adult support notice.
/// Never gates or delays access to the dashboard.
class StartupSupportNoticeDialog extends ConsumerStatefulWidget {
  const StartupSupportNoticeDialog({super.key});

  @override
  ConsumerState<StartupSupportNoticeDialog> createState() =>
      _StartupSupportNoticeDialogState();
}

class _StartupSupportNoticeDialogState
    extends ConsumerState<StartupSupportNoticeDialog> {
  bool _dontShowAgain = false;

  Future<void> _persistDontShowIfChecked() async {
    if (!_dontShowAgain) return;
    final prefs = ref.read(preferencesProvider);
    if (!prefs.dontShowStartupSupportNotice) {
      await ref
          .read(preferencesProvider.notifier)
          .update(prefs.copyWith(dontShowStartupSupportNotice: true));
    }
  }

  Future<void> _dismiss() async {
    await _persistDontShowIfChecked();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final strings = AppStrings(
      prefs.languageCode == 'fil' ? AppLanguage.fil : AppLanguage.en,
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _persistDontShowIfChecked();
        }
      },
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: FuturisticDialogHeader(
          icon: Icons.verified_user_outlined,
          title: strings.t('welcome_free_title'),
          accent: AppColors.emerald,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.t('welcome_free_body')),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _dontShowAgain,
              onChanged: (v) => setState(() => _dontShowAgain = v ?? false),
              title: Text(strings.t('dont_show_again')),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await _persistDontShowIfChecked();
              if (context.mounted) {
                Navigator.of(context).pop();
                context.push('/profile/support');
              }
            },
            child: const Text('Support Info (Adults)'),
          ),
          FilledButton(
            onPressed: _dismiss,
            child: Text(strings.t('continue_btn')),
          ),
        ],
      ),
    );
  }
}
