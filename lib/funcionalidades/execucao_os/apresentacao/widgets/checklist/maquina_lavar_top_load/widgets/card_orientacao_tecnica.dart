
import 'package:flutter/material.dart';

import '../../../../../../../compartilhado/tema_cores.dart';
import '../modelos/opcao_resposta.dart';

class CardOrientacaoTecnica extends StatelessWidget {
  final OpcaoResposta opcao;

  const CardOrientacaoTecnica({
    super.key,
    required this.opcao,
  });

  @override
  Widget build(BuildContext context) {
    final orientacao = opcao.orientacao?.trim();

    if (orientacao == null || orientacao.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.graficoAzul.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppCores.graficoAzul.withOpacity(0.30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppCores.graficoAzul.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.build_circle_outlined,
                  color: AppCores.graficoAzul,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Text(
                  'ORIENTAÇÃO TÉCNICA',
                  style: TextStyle(
                    color: AppCores.graficoAzul,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Text(
            orientacao,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 14,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
