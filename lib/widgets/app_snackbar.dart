// lib/widgets/app_snackbar.dart
// ─── One place for the app's floating snack bars ─────────────────────────────
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

extension AppSnackBar on BuildContext {
  void showSnack(String message, {Color? background, Duration? duration}) {
    ScaffoldMessenger.of(this).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: background,
      behavior: SnackBarBehavior.floating,
      duration: duration ?? const Duration(seconds: 4),
    ));
  }

  void showErrorSnack(String message) =>
      showSnack(message, background: AppColors.red);

  void showSuccessSnack(String message) =>
      showSnack(message, background: AppColors.green);
}
