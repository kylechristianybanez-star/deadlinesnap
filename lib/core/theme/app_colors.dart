import 'package:material_ui/material_ui.dart';

/// Canonical DeadlineSnap visual palette.
class AppColors {
  const AppColors._();

  static const Color deepSpace = Color(0xFF080C18);
  static const Color midnight = Color(0xFF121B30);
  static const Color midnightElevated = Color(0xFF192542);
  static const Color violet = Color(0xFF7C3AED);
  static const Color violetSoft = Color(0xFF9D6BFF);
  static const Color cyan = Color(0xFF22D3EE);
  static const Color emerald = Color(0xFF34D399);
  static const Color amber = Color(0xFFFBBF24);
  static const Color coral = Color(0xFFFB7185);
  static const Color ice = Color(0xFFF8FAFC);
  static const Color slateMuted = Color(0xFF94A3B8);

  // Light surface equivalents keeping accessible contrast
  static const Color lightBackground = Color(0xFFF1F5F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFE2E8F0);
  static const Color lightInk = Color(0xFF0F172A);
  static const Color lightMuted = Color(0xFF475569);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violet, Color(0xFF3B82F6), cyan],
  );

  static const LinearGradient darkSurfaceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xCC121B30), Color(0x99192542)],
  );
}
