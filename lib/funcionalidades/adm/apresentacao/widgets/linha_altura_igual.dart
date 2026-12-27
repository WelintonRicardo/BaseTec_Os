import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Duas colunas lado a lado em que a da direita tem a MESMA altura da
/// esquerda (o calendário). Assim o quadro de técnicos nunca deixa um espaço
/// vazio embaixo, nem fica maior que o calendário.
///
/// Na primeira passada a direita é montada com altura natural (altura nula);
/// em seguida a altura da esquerda é medida e a direita é remontada ocupando
/// exatamente esse espaço.
class LinhaAlturaIgual extends StatefulWidget {
  const LinhaAlturaIgual({
    super.key,
    required this.esquerda,
    required this.direita,
    this.flexEsquerda = 1,
    this.flexDireita = 1,
    this.espaco = 16,
  });

  final Widget esquerda;
  final Widget Function(double? altura) direita;
  final int flexEsquerda;
  final int flexDireita;
  final double espaco;

  @override
  State<LinhaAlturaIgual> createState() => _LinhaAlturaIgualState();
}

class _LinhaAlturaIgualState extends State<LinhaAlturaIgual> {
  final GlobalKey _chave = GlobalKey();
  double? _altura;

  @override
  void initState() {
    super.initState();
    _medir();
  }

  void _medir() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final obj = _chave.currentContext?.findRenderObject();
      if (obj is! RenderBox || !obj.hasSize) return;

      final h = obj.size.height;
      if (_altura == null || (_altura! - h).abs() > 1) {
        setState(() => _altura = h);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _medir();
        return false;
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: widget.flexEsquerda,
            child: SizeChangedLayoutNotifier(
              key: _chave,
              child: widget.esquerda,
            ),
          ),
          SizedBox(width: widget.espaco),
          Expanded(
            flex: widget.flexDireita,
            child: _altura == null
                ? widget.direita(null)
                : SizedBox(height: _altura, child: widget.direita(_altura)),
          ),
        ],
      ),
    );
  }
}
