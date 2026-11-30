
import 'package:flutter/material.dart';

import '../../../../../../../compartilhado/tema_cores.dart';

import '../modelos/fluxo_diagnostico.dart';
import '../modelos/pergunta_diagnostico.dart';
import '../modelos/opcao_resposta.dart';

import 'card_pergunta_diagnostico.dart';
import 'card_orientacao_tecnica.dart';
import 'card_progresso_diagnostico.dart';

class PainelDiagnostico extends StatelessWidget {
  final FluxoDiagnostico fluxo;
  final PerguntaDiagnostico? perguntaAtual;
  final Map<String, dynamic> respostas;

  final ValueChanged<String> onSelecionarOpcao;
  final ValueChanged<String> onSelecionarEtapa;

  const PainelDiagnostico({
    super.key,
    required this.fluxo,
    required this.perguntaAtual,
    required this.respostas,
    required this.onSelecionarOpcao,
    required this.onSelecionarEtapa,
  });

  OpcaoResposta? _obterUltimaOrientacao() {
    var perguntaId = fluxo.perguntaInicialId;

    final visitadas = <String>{};
    OpcaoResposta? ultimaOpcao;

    while (true) {
      if (!visitadas.add(perguntaId)) break;

      final pergunta = fluxo.obterPergunta(perguntaId);

      if (pergunta == null) break;

      final resposta = respostas[perguntaId];

      if (resposta == null) break;

      OpcaoResposta? opcao;

      for (final item in pergunta.opcoes) {
        if (item.id == resposta.toString()) {
          opcao = item;
          break;
        }
      }

      if (opcao == null) break;

      ultimaOpcao = opcao;

      if (opcao.encerraDiagnostico ||
          opcao.proximaPerguntaId == null) {
        break;
      }

      perguntaId = opcao.proximaPerguntaId!;
    }

    return ultimaOpcao;
  }

  @override
  Widget build(BuildContext context) {
    final ultimaOrientacao = _obterUltimaOrientacao();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cabecalho(),

        const SizedBox(height: 18),

        CardProgressoDiagnostico(
          fluxo: fluxo,
          respostas: respostas,
          perguntaAtualId: perguntaAtual?.id,
          onSelecionarEtapa: onSelecionarEtapa,
        ),

        const SizedBox(height: 18),

        if (perguntaAtual != null)
          CardPerguntaDiagnostico(
            pergunta: perguntaAtual!,
            onSelecionarOpcao: onSelecionarOpcao,
          )
        else
          _diagnosticoConcluido(),

        if (ultimaOrientacao?.orientacao != null &&
            ultimaOrientacao!.orientacao!.trim().isNotEmpty) ...[
          const SizedBox(height: 18),
          CardOrientacaoTecnica(
            opcao: ultimaOrientacao,
          ),
        ],
      ],
    );
  }

  Widget _cabecalho() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.primaria.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.psychology_alt_rounded,
              color: AppCores.primaria,
              size: 26,
            ),
          ),

          const SizedBox(width: 13),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DIAGNÓSTICO INTELIGENTE',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  '${fluxo.fabricante} • ${fluxo.titulo}',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                  ),
                ),

                if (fluxo.modeloReferencia != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Referência: ${fluxo.modeloReferencia}',
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _diagnosticoConcluido() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppCores.concluido.withOpacity(0.4),
        ),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            color: AppCores.concluido,
            size: 48,
          ),

          SizedBox(height: 14),

          Text(
            'Etapa de diagnóstico encerrada',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),

          SizedBox(height: 8),

          Text(
            'Revise as orientações e os resultados registrados antes de concluir o laudo técnico.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
