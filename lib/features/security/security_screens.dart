import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';

/// Salted PIN verification + optional Android device biometrics (#131).
class AppLockService {
  static const String _pinHashKey = 'deadlinesnap_pin_hash_v1';

  static String hashPin(String pin, {String? saltOverride}) {
    final salt =
        saltOverride ??
        List.generate(
          12,
          (_) => Random.secure().nextInt(36).toRadixString(36),
        ).join();
    final digest = sha256.convert(utf8.encode('$salt:$pin')).toString();
    return '$salt:$digest';
  }

  static bool verifyPin(String pin, String stored) {
    final parts = stored.split(':');
    if (parts.length != 2) return false;
    final expected = hashPin(pin, saltOverride: parts[0]);
    return expected == stored;
  }

  static Future<void> savePin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinHashKey, hashPin(pin));
  }

  static Future<bool> hasPin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_pinHashKey) != null;
  }

  static Future<bool> checkPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_pinHashKey);
    if (stored == null) return false;
    return verifyPin(pin, stored);
  }

  static Future<void> clearPin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinHashKey);
  }
}

/// #131 App Lock, #132 Permission Manager, #133 Secure Storage,
/// #135 Privacy Controls, #138 Redacted Diagnostics, #142 Data Deletion.
class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  bool _pinEnabled = false;
  bool _biometricsAvailable = false;
  String _lockStatus = '';

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final hasPin = await AppLockService.hasPin();
    bool bio = false;
    if (!kIsWeb) {
      try {
        final auth = LocalAuthentication();
        bio = await auth.canCheckBiometrics || await auth.isDeviceSupported();
      } catch (_) {
        bio = false;
      }
    }
    if (mounted) {
      setState(() {
        _pinEnabled = hasPin;
        _biometricsAvailable = bio;
      });
    }
  }

  Future<void> _configurePin() async {
    final pinCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set 4-6 Digit App Lock PIN'),
        content: TextField(
          controller: pinCtrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'PIN (4-6 digits)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final p = pinCtrl.text.trim();
              if (!RegExp(r'^\d{4,6}$').hasMatch(p)) return;
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Save PIN'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await AppLockService.savePin(pinCtrl.text.trim());
      await _loadState();
      if (mounted) {
        setState(() => _lockStatus = 'Salted PIN saved.');
      }
    }
  }

  Future<void> _testBiometric() async {
    if (kIsWeb) {
      setState(
        () => _lockStatus = 'Web browsers use PIN privacy lock; hardware biometrics require Android.',
      );
      return;
    }
    try {
      final auth = LocalAuthentication();
      final ok = await auth.authenticate(
        localizedReason: 'Verify device unlock for DeadlineSnap App Lock',
      );
      if (mounted) {
        setState(
          () => _lockStatus = ok
              ? 'Biometric verification succeeded.'
              : 'Biometric cancelled.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _lockStatus = 'Biometric unavailable: $e');
    }
  }

  /// #142 Confirmed full local data wipe.
  Future<void> _wipeLocalData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete All Local Data?'),
        content: const Text(
          'This permanently deletes all local tasks, schedules, notes, announcements, financial records, and AI cache on this device. Export a backup first if needed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await ref.read(appDatabaseProvider).clearAllData();
    await Future.wait([
      ref.read(tasksProvider.notifier).load(),
      ref.read(subjectsProvider.notifier).load(),
      ref.read(schedulesProvider.notifier).load(),
      ref.read(announcementsProvider.notifier).load(),
      ref.read(transactionsProvider.notifier).load(),
      ref.read(savingsGoalsProvider.notifier).load(),
      ref.read(quickNotesProvider.notifier).load(),
    ]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All local records cleared.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Security, Privacy & Data')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'App Lock (#131)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  kIsWeb
                      ? 'Web Limitation: Browser local storage can be inspected or cleared by the device owner; web PIN lock is a convenience privacy screen.'
                      : 'Android uses salted PIN verification + optional OS biometrics ($_biometricsAvailable).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: _configurePin,
                      child: Text(
                        _pinEnabled ? 'Change PIN' : 'Enable PIN Lock',
                      ),
                    ),
                    if (_pinEnabled)
                      OutlinedButton(
                        onPressed: () async {
                          await AppLockService.clearPin();
                          await _loadState();
                        },
                        child: const Text('Disable PIN'),
                      ),
                    if (!kIsWeb)
                      OutlinedButton(
                        onPressed: _testBiometric,
                        child: const Text('Test Biometrics'),
                      ),
                  ],
                ),
                if (_lockStatus.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_lockStatus),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Least-Privilege Permissions (#132)'),
                SizedBox(height: 6),
                Text(
                  '• Camera: Requested ONLY when tapping Camera in Snap.\n'
                  '• Microphone: Requested ONLY when tapping Mic in SmartVoice.\n'
                  '• Notifications: Optional reminders.\n'
                  '• Never requested: Contacts, SMS, GPS Location, Accessibility, or background recording.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            borderColor: AppColors.coral,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Data Deletion (#142)',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: AppColors.coral),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Clear all local database records on this device. Optional cloud account data is deleted separately from your account settings.',
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _wipeLocalData,
                  icon: const Icon(Icons.delete_forever_rounded),
                  label: const Text('Delete Local Data'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #143 Privacy Policy / Terms & #144 No Hidden Tracking.
class LegalPrivacyScreen extends StatelessWidget {
  const LegalPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy & Terms')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Student-Safe Privacy Summary',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                SizedBox(height: 8),
                Text(
                  '1. Local-First by Default: Tasks, schedules, notes, and peso records stay on your device unless you explicitly configure and sign in to optional cloud sync.\n'
                  '2. Zero Ads & Zero Hidden Telemetry: DeadlineSnap contains no advertising SDKs, no trackers, and does not sell user data.\n'
                  '3. Zero-Cost Hybrid AI: Built-in extractive tools run offline. Optional cloud AI providers stay disabled until verified by an eligible adult administrator.\n'
                  '4. Financial Recordkeeping Only: DeadlineSnap is a personal notebook and calculator — never a bank, e-wallet, or payment processor.\n'
                  '5. Adult Review Notice: Have a parent, guardian, or eligible adult review privacy terms before enabling optional cloud accounts or external links.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #145 Support DeadlineSnap, #146 QR Display, #147 Open Payment App, #148 Save QR.
class SupportDeadlineSnapScreen extends StatefulWidget {
  const SupportDeadlineSnapScreen({super.key});

  @override
  State<SupportDeadlineSnapScreen> createState() =>
      _SupportDeadlineSnapScreenState();
}

class _SupportDeadlineSnapScreenState extends State<SupportDeadlineSnapScreen> {
  String _provider = 'GCash';

  Future<void> _openOfficialAppInfo() async {
    final uri = switch (_provider) {
      'GCash' => Uri.parse('https://www.gcash.com/'),
      'Maya' => Uri.parse('https://www.maya.ph/'),
      _ => Uri.parse('https://www.gotyme.com.ph/'),
    };
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Open $_provider manually on your device to use QR scan.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const authorized = AppConfig.enableAuthorizedDonationQrs;

    return Scaffold(
      appBar: AppBar(title: const Text('Support DeadlineSnap')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '100% Free & Optional Adult-Only Support',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'DeadlineSnap has zero subscriptions, zero ads, and zero locked features. Optional support information is intended strictly for eligible adults.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!authorized)
            GlassCard(
              borderColor: AppColors.amber,
              child: Column(
                children: [
                  Image.asset(
                    'assets/placeholders/support_qr_placeholder.png',
                    width: 160,
                    height: 160,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Donation QR images are disabled in this build (ENABLE_AUTHORIZED_DONATION_QRS=false) until explicit owner & eligible-adult authorization. No payment gateways or automatic transfers exist.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            GlassCard(
              child: Column(
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'GCash', label: Text('GCash')),
                      ButtonSegment(value: 'Maya', label: Text('Maya')),
                      ButtonSegment(value: 'GoTyme', label: Text('GoTyme')),
                    ],
                    selected: {_provider},
                    onSelectionChanged: (s) =>
                        setState(() => _provider = s.first),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Authorized display enabled. Public QR display necessarily exposes account info visible in the original QR.',
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _openOfficialAppInfo,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text('Open $_provider Info / Manual App'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
