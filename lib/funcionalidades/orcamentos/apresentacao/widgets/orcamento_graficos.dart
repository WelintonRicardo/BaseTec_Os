// lib/funcionalidades/orcamentos/apresentacao/widgets/orcamento_graficos.dart

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../dados/orcamento_modelos.dart';
import 'orcamento_widgets.dart';

/// Rosca da taxa de conversão, com legenda.
class OrcRosca extends StatelessWidget {
  const OrcRosca({
    super.key,
    required this.aprovados,
    required this.aguardando,
    required this.recusados,
  });

  final int aprovados;
  final int aguardando;
  final int recusados;

  int get _total => aprovados + aguardando + recusados;

  String _pct(int n) =>
      _total == 0 ? '0%' : '${(n * 100 / _total).round()}%';

  @override
  Widget build(BuildContext context) {
    final fatias = [
      ('Aprovados', aprovados, StatusOrcamento.aprovado.cor),
      ('Aguardando', aguardando, StatusOrcamento.aguardando.cor),
      ('Recusados', recusados, StatusOrcamento.recusado.cor),
    ];

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 26,
      runSpacing: 18,
      children: [
        Semantics(
          label: 'Taxa de conversão ${_pct(aprovados)}',
          excludeSemantics: true,
          child: SizedBox(
            width: 176,
            height: 176,
            child: CustomPaint(
              painter: _RoscaPainter([
                for (final f in fatias) (f.$2, f.$3),
              ]),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _pct(aprovados),
                      style: const TextStyle(
                        color: OrcCores.texto,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'aprovados',
                      style: TextStyle(color: OrcCores.suave, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          width: 190,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in fatias)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      CircleAvatar(radius: 5, backgroundColor: f.$3),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          f.$1,
                          style: const TextStyle(
                            color: OrcCores.texto,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Text(
                        '${f.$2} (${_pct(f.$2)})',
                        style: const TextStyle(
                          color: OrcCores.texto,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoscaPainter extends CustomPainter {
  _RoscaPainter(this.fatias);

  final List<(int, Color)> fatias;

  @override
  void paint(Canvas canvas, Size size) {
    const espessura = 24.0;
    final area = (Offset.zero & size).deflate(espessura / 2);
    final total = fatias.fold<int>(0, (s, f) => s + f.$1);

    final pincel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = espessura
      ..color = OrcCores.campo;

    canvas.drawArc(area, 0, math.pi * 2, false, pincel);
    if (total == 0) return;

    final cheias = fatias.where((f) => f.$1 > 0).length;
    final folga = cheias > 1 ? 0.035 : 0.0;
    var inicio = -math.pi / 2;

    for (final f in fatias) {
      if (f.$1 == 0) continue;
      final angulo = math.pi * 2 * f.$1 / total;
      pincel.color = f.$2;
      canvas.drawArc(
        area,
        inicio + folga / 2,
        math.max(angulo - folga, 0.01),
        false,
        pincel,
      );
      inicio += angulo;
    }
  }

  @override
  bool shouldRepaint(_RoscaPainter antigo) => true;
}

typedef MesOrcamento = ({String nome, int enviados, int aprovados});

/// Barras dos últimos seis meses: orçamentos feitos e aprovados.
class OrcBarras extends StatelessWidget {
  const OrcBarras(this.meses, {super.key});

  final List<MesOrcamento> meses;

  static const _altura = 130.0;

  @override
  Widget build(BuildContext context) {
    final maior = meses.fold<int>(1, (m, e) => math.max(m, e.enviados));

    Widget barra(int valor, Color cor) => Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '$valor',
                maxLines: 1,
                style: const TextStyle(
                  color: OrcCores.texto,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                constraints: const BoxConstraints(maxWidth: 22),
                height: valor == 0 ? 2 : math.max(6, _altura * valor / maior),
                decoration: BoxDecoration(
                  color: cor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                  ),
                ),
              ),
            ],
          ),
        );

    Widget legenda(Color cor, String texto) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 5, backgroundColor: cor),
            const SizedBox(width: 6),
            Text(
              texto,
              style: const TextStyle(color: OrcCores.suave, fontSize: 12.5),
            ),
          ],
        );

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final m in meses)
              Expanded(
                child: Tooltip(
                  message: '${m.nome}: ${m.enviados} orçamentos, '
                      '${m.aprovados} aprovados',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        barra(m.enviados, OrcCores.azul),
                        const SizedBox(width: 3),
                        barra(m.aprovados, OrcCores.verde),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const Divider(color: OrcCores.borda, height: 1),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final m in meses)
              Expanded(
                child: Text(
                  m.nome,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: const TextStyle(color: OrcCores.suave, fontSize: 12.5),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            legenda(OrcCores.azul, 'Enviados'),
            legenda(OrcCores.verde, 'Aprovados'),
          ],
        ),
      ],
    );
  }
}
