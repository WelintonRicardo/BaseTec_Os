
import 'package:flutter/material.dart';

import '../../../../../../../compartilhado/tema_cores.dart';
import '../modelos/pergunta_diagnostico.dart';

class CardPerguntaDiagnostico extends StatelessWidget {
  final PerguntaDiagnostico pergunta;
  final String? opcaoSelecionadaId;
  final ValueChanged<String> onSelecionarOpcao;

  const CardPerguntaDiagnostico({
    super.key,
    required this.pergunta,
    required this.onSelecionarOpcao,
    this.opcaoSelecionadaId,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
        boxShadow: AppCores.sombraCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cabecalho(),
          const SizedBox(height: 22),

          Text(
            pergunta.titulo,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),

          if (pergunta.descricao != null &&
              pergunta.descricao!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              pergunta.descricao!,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],

          if (pergunta.alertaSeguranca != null &&
              pergunta.alertaSeguranca!.isNotEmpty) ...[
            const SizedBox(height: 18),
            _alertaSeguranca(pergunta.alertaSeguranca!),
          ],

          const SizedBox(height: 22),

          const Text(
            'Selecione uma resposta',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 12),

          ...pergunta.opcoes.map(_construirOpcao),
        ],
      ),
    );
  }

  Widget _cabecalho() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppCores.primaria.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.search_rounded,
            color: AppCores.primaria,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Text(
            'DIAGNÓSTICO TÉCNICO',
            style: TextStyle(
              color: AppCores.primaria,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const Icon(
          Icons.psychology_alt_outlined,
          color: AppCores.textoSecundario,
          size: 21,
        ),
      ],
    );
  }

  Widget _alertaSeguranca(String mensagem) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppCores.alerta.withOpacity(0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppCores.alerta.withOpacity(0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppCores.alerta,
            size: 21,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              mensagem,
              style: const TextStyle(
                color: AppCores.textoPrincipal,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirOpcao(opcao) {
    final selecionada = opcaoSelecionadaId == opcao.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onSelecionarOpcao(opcao.id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 15,
            ),
            decoration: BoxDecoration(
              color: selecionada
                  ? AppCores.primaria.withOpacity(0.13)
                  : AppCores.superficie,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selecionada
                    ? AppCores.primaria
                    : AppCores.bordaEscura,
                width: selecionada ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selecionada
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selecionada
                      ? AppCores.primaria
                      : AppCores.textoSecundario,
                  size: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    opcao.titulo,
                    style: TextStyle(
                      color: selecionada
                          ? AppCores.textoPrincipal
                          : AppCores.textoSecundario,
                      fontSize: 14,
                      fontWeight: selecionada
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (selecionada)
                  const Icon(
                    Icons.check_circle_rounded,
                    color: AppCores.primaria,
                    size: 19,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
