/// Typed domain and infrastructure exceptions for DeadlineSnap.
/// Errors are surfaced honestly to the user and never silently swallowed.
enum AppErrorCode {
  validation,
  storage,
  migration,
  notFound,
  permissionDenied,
  unsupportedPlatform,
  offline,
  network,
  timeout,
  rateLimited,
  safetyRefusal,
  unauthorizedProvider,
  zeroCostBlocked,
  quotaExceeded,
  malformedData,
  conflict,
  cancelled,
  unknown,
}

class AppError implements Exception {
  const AppError({
    required this.code,
    required this.userMessage,
    this.technicalDetail,
    this.recoverable = true,
  });

  final AppErrorCode code;
  final String userMessage;
  final String? technicalDetail;
  final bool recoverable;

  @override
  String toString() => 'AppError($code): $userMessage';
}
