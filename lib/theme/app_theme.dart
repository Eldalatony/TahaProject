import 'package:flutter/material.dart';

abstract class AppColors {
  static const Color bg1 = Color(0xFF0A1628);
  static const Color bg2 = Color(0xFF0D2040);
  static const Color bg3 = Color(0xFF0F2A52);
  static const Color accent = Color(0xFF2196F3);
  static const Color accentLight = Color(0xFF4DA6FF);
  static const Color accentLighter = Color(0xFF8EC8FF);
  static const Color fieldFill = Color(0xFF1E88E5);
  static const Color cardFill = Color(0xFF0D2040);
}

abstract class AppGradients {
  static const LinearGradient background = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.bg1, AppColors.bg2, AppColors.bg3],
  );
}

abstract class AppTheme {
  static InputDecoration inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
      prefixIcon: Icon(icon, color: AppColors.accentLighter, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white.withOpacity(0.08),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.15)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
      errorStyle: const TextStyle(color: Colors.redAccent),
    );
  }

  static ButtonStyle get primaryButton => ElevatedButton.styleFrom(
    backgroundColor: AppColors.accent,
    foregroundColor: Colors.white,
    disabledBackgroundColor: AppColors.accent.withOpacity(0.6),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
    elevation: 8,
    shadowColor: AppColors.accent.withOpacity(0.4),
  );
}
