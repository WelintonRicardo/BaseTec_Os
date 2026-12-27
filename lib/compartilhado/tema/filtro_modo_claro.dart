import 'package:flutter/material.dart';

/// Modo claro do app.
///
/// As telas usam as cores escuras de AppCores. Para o modo claro, aplicamos
/// sobre o app inteiro uma inversão de brilho que preserva as tonalidades
/// (azul continua azul, verde continua verde): fundo escuro vira claro e
/// texto claro vira escuro.
///
/// [SemInversao] aplica o filtro inverso para proteger fotos e logotipos.
class FiltroModoClaro {
  FiltroModoClaro._();

  // Inversão de brilho preservando as tonalidades, calibrada para o visual
  // claro do sistema (cinza-gelo no fundo, texto azul-escuro):
  //   fundo escuro  -> ~#F4F6F8
  //   cartões       -> ~#E3EAF1
  //   texto branco  -> ~#0F172A
  //   verde         -> verde mais escuro e legível
  // Para mudar o tom, peça um novo cálculo (as duas matrizes andam juntas).
  static const ColorFilter filtro = ColorFilter.matrix(<double>[
    0.53372, -1.32817, -0.13408, 0, 254.91, //
    -0.38447, -0.38917, -0.13057, 0, 253.91, //
    -0.35516, -1.19477, 0.71466, 0, 243.61, //
    0, 0, 0, 1, 0, //
  ]);

  /// Desfaz [filtro] (usado por [SemInversao]): fotos, logotipos e o menu
  /// lateral escuro voltam às cores originais.
  static const ColorFilter filtroInverso = ColorFilter.matrix(<double>[
    0.61904, -1.58193, -0.17288, 0, 285.98, //
    -0.45793, -0.47599, -0.17288, 0, 279.71, //
    -0.45792, -1.58193, 1.02433, 0, 268.86, //
    0, 0, 0, 1, 0, //
  ]);

  /// Envolve o app. Em modo escuro devolve o conteúdo sem custo.
  static Widget aplicar({required bool escuro, required Widget child}) {
    if (escuro) return child;
    return ColorFiltered(colorFilter: filtro, child: child);
  }
}

/// Use ao redor de fotos, logotipos e qualquer imagem que não deve ser
/// invertida no modo claro:  SemInversao(child: Image.network(...))
class SemInversao extends StatelessWidget {
  final Widget child;
  const SemInversao({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    // Sem o filtro externo (modo escuro) o widget não deve alterar a imagem.
    final escuro = _ModoVisual.escuroDe(context);
    if (escuro) return child;
    return ColorFiltered(
      colorFilter: FiltroModoClaro.filtroInverso,
      child: child,
    );
  }
}

/// Informa aos widgets descendentes se o app está em modo escuro.
class ModoVisual extends InheritedWidget {
  final bool escuro;

  const ModoVisual({super.key, required this.escuro, required super.child});

  static bool escuroDe(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ModoVisual>()?.escuro ?? true;

  @override
  bool updateShouldNotify(ModoVisual old) => old.escuro != escuro;
}

class _ModoVisual {
  static bool escuroDe(BuildContext c) => ModoVisual.escuroDe(c);
}
