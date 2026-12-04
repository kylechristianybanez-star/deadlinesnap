import 'package:intl/intl.dart';

enum AppLanguage { en, fil }

/// Bilingual English & Filipino localization catalog with Taglish support
/// and Philippine locale-aware currency/date formatting.
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isFilipino => language == AppLanguage.fil;

  String t(String key) {
    final map = isFilipino ? _fil : _en;
    return map[key] ?? _en[key] ?? key;
  }

  static String formatPhpFromCentavos(int centavos) {
    final negative = centavos < 0;
    final absVal = centavos.abs();
    final pesos = absVal ~/ 100;
    final cents = absVal % 100;
    final formattedPesos = NumberFormat('#,##0', 'en_US').format(pesos);
    final paddedCents = cents.toString().padLeft(2, '0');
    return '${negative ? '-' : ''}₱$formattedPesos.$paddedCents';
  }

  static String formatDate(DateTime dt, {AppLanguage lang = AppLanguage.en}) {
    final local = dt.toLocal();
    return DateFormat(
      'MMM d, y',
      lang == AppLanguage.fil ? 'fil' : 'en_US',
    ).format(local);
  }

  static String formatDateTime(
    DateTime dt, {
    AppLanguage lang = AppLanguage.en,
  }) {
    final local = dt.toLocal();
    return DateFormat(
      'MMM d, y · h:mm a',
      lang == AppLanguage.fil ? 'fil' : 'en_US',
    ).format(local);
  }

  static const Map<String, String> _en = {
    'app_name': 'DeadlineSnap',
    'tagline': 'Your offline-first Student Life OS',
    'tab_home': 'Home',
    'tab_academic': 'Academic',
    'tab_snap': 'Snap',
    'tab_finance': 'Finance',
    'tab_profile': 'Profile',
    'quick_scan': 'Scan',
    'quick_voice': 'Voice',
    'quick_calc': 'Calculator',
    'quick_tools': 'Tools',
    'welcome_free_title': 'DeadlineSnap is Free & Private',
    'welcome_free_body': 'No subscriptions, no ads, and no forced sign-up. Your tasks, schedules, and peso logs stay on your device by default. Optional adult support is available in Profile > Support.',
    'dont_show_again': "Don't show again",
    'continue_btn': 'Continue',
    'close_btn': 'Close',
    'skip_btn': 'Skip',
    'next_btn': 'Next',
    'get_started': 'Get Started',
    'guest_mode': 'Guest Mode (Local-First)',
    'zero_cost_badge': 'Zero-Cost Mode Active',
    'offline_ready': 'Offline Ready',
    'upcoming_deadlines': 'Upcoming Deadlines',
    'academic_summary': 'Academic Summary',
    'finance_summary': 'Finance Summary',
    'no_tasks_yet':
        'No deadlines yet. Tap + or Scan an announcement to add one.',
    'no_expenses_yet':
        'No expense records yet. Track your allowance or scan a receipt.',
    'task_title_hint':
        'e.g., CS 101 Lab Report (Filipino/English/Taglish supported)',
    'expense_title_hint': 'e.g., Jeepney fare papuntang school, Lunch canteen',
    'amount_hint': '0.00 (PHP)',
    'search_tools_hint': 'Search all 152 features, tools & shortcuts...',
    'save_btn': 'Save',
    'cancel_btn': 'Cancel',
    'delete_btn': 'Delete',
    'restore_btn': 'Restore',
    'undo_btn': 'Undo',
    'confirm_btn': 'Confirm',
    'retry_btn': 'Retry',
    'not_found_title': 'Route Not Found',
    'not_found_body':
        'That link is invalid or unavailable. Return safely to Home.',
    'back_home': 'Return Home',
    'support_title': 'Support DeadlineSnap',
    'support_disabled_notice': 'Donation QRs are disabled in this build until explicit owner and eligible-adult authorization. No payment gateways or automatic transfers exist.',
  };

  static const Map<String, String> _fil = {
    'app_name': 'DeadlineSnap',
    'tagline': 'Offline-first Student Life OS mo',
    'tab_home': 'Tahanan',
    'tab_academic': 'Aralin',
    'tab_snap': 'Kunan',
    'tab_finance': 'Pera',
    'tab_profile': 'Profile',
    'quick_scan': 'I-scan',
    'quick_voice': 'Boses',
    'quick_calc': 'Kalkulador',
    'quick_tools': 'Mga Tool',
    'welcome_free_title': 'Libre at Pribado ang DeadlineSnap',
    'welcome_free_body': 'Walang bayad, walang ads, at hindi sapilitan ang pag-sign up. Mananatili sa device mo ang mga gawain, iskedyul, at tala ng pera. May opsyonal na suporta para sa mga nasa hustong gulang sa Profile > Support.',
    'dont_show_again': 'Huwag nang ipakita muli',
    'continue_btn': 'Magpatuloy',
    'close_btn': 'Isara',
    'skip_btn': 'Laktawan',
    'next_btn': 'Susunod',
    'get_started': 'Magsimula',
    'guest_mode': 'Guest Mode (Lokal)',
    'zero_cost_badge': 'Aktibo ang Zero-Cost Mode',
    'offline_ready': 'Handa Offline',
    'upcoming_deadlines': 'Mga Paparating na Deadline',
    'academic_summary': 'Buod sa Pag-aaral',
    'finance_summary': 'Buod ng Pananalapi',
    'no_tasks_yet': 'Wala pang deadline. Pindutin ang + o mag-scan ng anunsyo.',
    'no_expenses_yet': 'Wala pang gastos. Itala ang baon o mag-scan ng resibo.',
    'task_title_hint': 'hal., CS 101 Lab Report (pwede ang Taglish)',
    'expense_title_hint': 'hal., Pamasahe sa jeep, Tanghalian sa canteen',
    'amount_hint': '0.00 (PHP)',
    'search_tools_hint': 'Maghanap sa 152 features at tools...',
    'save_btn': 'I-save',
    'cancel_btn': 'Kanselahin',
    'delete_btn': 'Burahin',
    'restore_btn': 'Ibalik',
    'undo_btn': 'I-undo',
    'confirm_btn': 'Kumpirmahin',
    'retry_btn': 'Subukan Muli',
    'not_found_title': 'Hindi Mahanap ang Pahina',
    'not_found_body': 'Hindi wasto o wala na ang link. Bumalik sa Tahanan.',
    'back_home': 'Bumalik sa Tahanan',
    'support_title': 'Suportahan ang DeadlineSnap',
    'support_disabled_notice': 'Naka-disable ang Donation QRs sa build na ito hanggang sa may pahintulot mula sa may-ari at nasa hustong gulang.',
  };
}
