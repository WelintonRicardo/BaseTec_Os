import 'package:flutter/material.dart';

import 'app_theme_dark.dart';
import 'app_theme_light.dart';

class AppTheme {
  /// Mensagens rápidas (SnackBar) no padrão visual do sistema: cartão escuro
  /// flutuante, cantos arredondados, borda sutil e largura máxima no desktop.
  static const SnackBarThemeData _snack = SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: Color(0xFF0F172A),
    contentTextStyle: TextStyle(
      color: Color(0xFFF8FAFC),
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
    actionTextColor: Color(0xFF38BDF8),
    elevation: 12,
    width: null,
    insetPadding: EdgeInsets.fromLTRB(16, 0, 16, 20),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
      side: BorderSide(color: Color(0x33FFFFFF)),
    ),
  );

  static ThemeData dark =
      AppThemeDark.theme.copyWith(snackBarTheme: _snack);

  static ThemeData light =
      AppThemeLight.theme.copyWith(snackBarTheme: _snack);
}
