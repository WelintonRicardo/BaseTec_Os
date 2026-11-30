
import 'package:flutter/material.dart';

import '../../../../../../../compartilhado/tema_cores.dart';
import '../modelos/fluxo_diagnostico.dart';
import '../modelos/pergunta_diagnostico.dart';
import '../modelos/opcao_resposta.dart';

class CardProgressoDiagnostico extends StatelessWidget {
  final FluxoDiagnostico fluxo;
  final Map<String, dynamic> respostas;
  final String? perguntaAtualId;
  final ValueChanged<String> onSelecionarEtapa;

  const CardProgressoDiagnostico({
    super.key,
    required this.fluxo,
    required this.respostas,
    required this.onSelecionarEtapa,
    this.perguntaAtualId,
  });

  List<_EtapaDiagnostico> _obterEtapas() {
    final etapas = <_EtapaDiagnostico>[];
    final visitadas = <String>{};

    var perguntaId = fluxo.perguntaInicialId;

    while (true) {
      if (!visitadas.add(perguntaId)) break;

      final pergunta = fluxo.obterPergunta(perguntaId);
      if (pergunta == null) break;

      final respostaId = respostas[perguntaId]?.toString();

      OpcaoResposta? opcaoSelecionada;

      if (respostaId != null) {
        for (final opcao in pergunta.opcoes) {
          if (opcao.id == respostaId) {
            opcaoSelecionada = opcao;
            break;
          }
        }
      }

      etapas.add(
        _EtapaDiagnostico(
          pergunta: pergunta,
          opcaoSelecionada: opcaoSelecionada,
          respondida: opcaoSelecionada != null,
        ),
      );

      if (opcaoSelecionada == null ||
          opcaoSelecionada.encerraDiagnostico ||
          opcaoSelecionada.proximaPerguntaId == null) {
        break;
      }

      perguntaId = opcaoSelecionada.proximaPerguntaId!;
    }

    return etapas;
  }

  @override
  Widget build(BuildContext context) {
    final etapas = _obterEtapas();
    final totalRespondidas = etapas.where((e) => e.respondida).length;
    final totalEtapas = etapas.length;

    final progresso = totalEtapas == 0
        ? 0.0
        : totalRespondidas / totalEtapas;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_tree_outlined,
                color: AppCores.primaria,
                size: 21,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'PROGRESSO DO DIAGNÓSTICO',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Text(
                '$totalRespondidas/$totalEtapas',
                style: const TextStyle(
                  color: AppCores.primaria,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),

          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progresso,
              minHeight: 7,
              backgroundColor: AppCores.superficie,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppCores.primaria,
              ),
            ),
          ),

          const SizedBox(height: 18),

          const Text(
            'ETAPAS PERCORRIDAS',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),

          const SizedBox(height: 12),

          ...List.generate(etapas.length, (index) {
            final etapa = etapas[index];
            final atual = etapa.pergunta.id == perguntaAtualId;

            return _construirEtapa(
              etapa: etapa,
              numero: index + 1,
              atual: atual,
            );
          }),
        ],
      ),
    );
  }

  Widget _construirEtapa({
    required _EtapaDiagnostico etapa,
    required int numero,
    required bool atual,
  }) {
    final respondida = etapa.respondida;

    return InkWell(
      onTap: respondida
          ? () => onSelecionarEtapa(etapa.pergunta.id)
          : null,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 27,
              height: 27,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: atual
                    ? AppCores.primaria.withOpacity(0.18)
                    : respondida
                        ? AppCores.concluido.withOpacity(0.15)
                        : AppCores.superficie,
                border: Border.all(
                  color: atual
                      ? AppCores.primaria
                      : respondida
                          ? AppCores.concluido
                          : AppCores.bordaEscura,
                ),
              ),
              child: respondida
                  ? Icon(
                      Icons.check,
                      color: AppCores.concluido,
                      size: 15,
                    )
                  : Text(
                      '$numero',
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),

            const SizedBox(width: 11),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    etapa.pergunta.titulo,
                    style: TextStyle(
                      color: atual
                          ? AppCores.primaria
                          : AppCores.textoPrincipal,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  if (etapa.opcaoSelecionada != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      'Resposta: ${etapa.opcaoSelecionada!.titulo}',
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (respondida)
              const Icon(
                Icons.edit_outlined,
                color: AppCores.textoSecundario,
                size: 16,
              ),
          ],
        ),
      ),
    );
  }
}

class _EtapaDiagnostico {
  final PerguntaDiagnostico pergunta;
  final OpcaoResposta? opcaoSelecionada;
  final bool respondida;

  const _EtapaDiagnostico({
    required this.pergunta,
    required this.opcaoSelecionada,
    required this.respondida,
  });
}
