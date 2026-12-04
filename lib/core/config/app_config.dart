/// Build-time and runtime environment configuration for DeadlineSnap.
///
/// Sensitive keys or service-role secrets MUST NEVER be placed here.
class AppConfig {
  const AppConfig._();

  static const String appName = 'DeadlineSnap';
  static const String appVersion = '1.0.0';
  static const int buildNumber = 1;

  /// Mandatory Zero-Cost Mode by default (fail-closed for paid/unverified AI).
  static const bool zeroCostMode = bool.fromEnvironment(
    'ZERO_COST_MODE',
    defaultValue: true,
  );

  /// Donation QR images remain disabled in public builds until explicit owner
  /// and eligible-adult authorization.
  static const bool enableAuthorizedDonationQrs = bool.fromEnvironment(
    'ENABLE_AUTHORIZED_DONATION_QRS',
    defaultValue: false,
  );

  /// Optional Supabase project URL (empty = local Guest Mode only).
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  /// Optional Supabase public anon key (safe public key; RLS protects data).
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// Optional server-side AI gateway URL (Supabase Edge Function or Cloudflare Worker).
  static const String aiGatewayUrl = String.fromEnvironment(
    'AI_GATEWAY_URL',
    defaultValue: '',
  );

  /// Optional verified release metadata JSON endpoint for update checks.
  static const String releaseMetadataUrl = String.fromEnvironment(
    'RELEASE_METADATA_URL',
    defaultValue: '',
  );

  static bool get isCloudConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static bool get isAiGatewayConfigured => aiGatewayUrl.trim().isNotEmpty;
}
