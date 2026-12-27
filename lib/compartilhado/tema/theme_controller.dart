import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Controla o visual do app (escuro ou claro) e lembra a escolha do usuário
/// neste aparelho/navegador.
class ThemeController extends ChangeNotifier {
  static const _chave = 'tema_escuro';

  bool isDark = true;

  /// Lê a escolha salva. Chamado uma vez na abertura do app.
  Future<void> carregar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final salvo = prefs.getBool(_chave);
      if (salvo != null && salvo != isDark) {
        isDark = salvo;
        notifyListeners();
      }
    } catch (_) {
      // Sem armazenamento: segue o padrão (escuro).
    }
  }

  void toggleTheme() => definir(!isDark);

  void definir(bool escuro) {
    if (escuro == isDark) return;
    isDark = escuro;
    notifyListeners();
    _salvar();
  }

  Future<void> _salvar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_chave, isDark);
    } catch (_) {}
  }
}
