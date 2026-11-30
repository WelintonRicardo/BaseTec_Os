
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

class GraficoComparativoReceitas extends StatelessWidget {
  const GraficoComparativoReceitas({
    super.key,
    required this.faturamentoAtual,
    required this.faturamentoAnterior,
    required this.recebimentosAtual,
    required this.recebimentosAnterior,
    required this.mesAtual,
    required this.mesAnterior,
  });

  final double faturamentoAtual;
  final double faturamentoAnterior;

  final double recebimentosAtual;
  final double recebimentosAnterior;

  final String mesAtual;
  final String mesAnterior;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Comparativo de desempenho',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            'Visualize a diferença entre os dois períodos.',
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 12,
            ),
          ),

          const SizedBox(height: 22),

          Wrap(
            spacing: 20,
            runSpacing: 12,
            children: [
              _legenda(
                cor: AppCores.primaria,
                texto: mesAtual,
              ),
              _legenda(
                cor: AppCores.graficoAzul,
                texto: mesAnterior,
              ),
            ],
          ),

          const SizedBox(height: 26),

          _grupo(
            titulo: 'Faturamento',
            atual: faturamentoAtual,
            anterior: faturamentoAnterior,
          ),

          const SizedBox(height: 26),

          Container(
            height: 1,
            color: AppCores.bordaEscura,
          ),

          const SizedBox(height: 26),

          _grupo(
            titulo: 'Recebimentos',
            atual: recebimentosAtual,
            anterior: recebimentosAnterior,
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // GRUPO DE COMPARAÇÃO
  // ==========================================================

  Widget _grupo({
    required String titulo,
    required double atual,
    required double anterior,
  }) {
    final maiorValor = atual > anterior ? atual : anterior;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 18),

        _barra(
          rotulo: 'Mês atual',
          valor: atual,
          maiorValor: maiorValor,
          cor: AppCores.primaria,
        ),

        const SizedBox(height: 16),

        _barra(
          rotulo: 'Mês anterior',
          valor: anterior,
          maiorValor: maiorValor,
          cor: AppCores.graficoAzul,
        ),
      ],
    );
  }

  // ==========================================================
  // BARRA DO GRÁFICO
  // ==========================================================

  Widget _barra({
    required String rotulo,
    required double valor,
    required double maiorValor,
    required Color cor,
  }) {
    final proporcao = maiorValor <= 0
        ? 0.0
        : (valor / maiorValor).clamp(0.0, 1.0).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                rotulo,
                style: const TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 12,
                ),
              ),
            ),
            Text(
              _moeda(valor),
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            height: 11,
            width: double.infinity,
            color: AppCores.bordaEscura,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: proporcao,
              child: Container(
                decoration: BoxDecoration(
                  color: cor,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // LEGENDA
  // ==========================================================

  Widget _legenda({
    required Color cor,
    required String texto,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: cor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Text(
          texto,
          style: const TextStyle(
            color: AppCores.textoCinza,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // MOEDA
  // ==========================================================

  String _moeda(double valor) {
    final partes = valor.toStringAsFixed(2).split('.');
    final inteiro = partes[0];
    final buffer = StringBuffer();

    for (int i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) {
        buffer.write('.');
      }

      buffer.write(inteiro[i]);
    }

    return 'R\$ ${buffer.toString()},${partes[1]}';
  }
}
