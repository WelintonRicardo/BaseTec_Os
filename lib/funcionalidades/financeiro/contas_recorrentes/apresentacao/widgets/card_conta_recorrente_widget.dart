
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dados/modelos/conta_recorrente_model.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

enum _AcaoContaRecorrente {
  editar,
  excluir,
}

class CardContaRecorrenteWidget extends StatelessWidget {
  final ContaRecorrenteModel conta;
  final int prioridade;
  final VoidCallback onAbrirVencimentos;
  final VoidCallback? onEditar;
  final VoidCallback? onExcluir;

  const CardContaRecorrenteWidget({
    super.key,
    required this.conta,
    required this.prioridade,
    required this.onAbrirVencimentos,
    this.onEditar,
    this.onExcluir,
  });

  // ==========================================================
  // PARCELA ATUAL
  // ==========================================================

  String get _textoParcela {
    final frequencia = conta.frequencia.toLowerCase();

    if (frequencia == 'recorrente') {
      return 'Recorrente';
    }

    final quantidade = conta.quantidadePeriodos;

    if (quantidade == null || quantidade <= 0) {
      return 'Quantidade não definida';
    }

    final total = frequencia == 'anual'
        ? quantidade * 12
        : quantidade;

    final primeiro = conta.primeiroVencimento;
    final proximo = conta.proximoVencimento;

    final inicio = DateTime(
      primeiro.year,
      primeiro.month,
      primeiro.day,
    );

    final vencimento = DateTime(
      proximo.year,
      proximo.month,
      proximo.day,
    );

    int parcela;

    switch (frequencia) {
      case 'semanal':
        parcela = (vencimento.difference(inicio).inDays ~/ 7) + 1;
        break;

      case 'quinzenal':
        parcela = (vencimento.difference(inicio).inDays ~/ 14) + 1;
        break;

      case 'mensal':
      case 'anual':
        parcela = (
          (vencimento.year - inicio.year) * 12 +
          vencimento.month -
          inicio.month
        ) + 1;
        break;

      default:
        return 'Frequência não identificada';
    }

    parcela = parcela.clamp(1, total);

    return '$parcela/$total';
  }

  // ==========================================================
  // MENU DE AÇÕES
  // ==========================================================

  Widget _buildMenuAcoes() {
    if (onEditar == null && onExcluir == null) {
      return const SizedBox.shrink();
    }

    return PopupMenuButton<_AcaoContaRecorrente>(
      tooltip: 'Ações da conta',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: AppCores.textoSecundario,
      ),
      color: AppCores.cardEscuro,
      onSelected: (acao) {
        switch (acao) {
          case _AcaoContaRecorrente.editar:
            onEditar?.call();
            break;

          case _AcaoContaRecorrente.excluir:
            onExcluir?.call();
            break;
        }
      },
      itemBuilder: (context) => [
        if (onEditar != null)
          const PopupMenuItem<_AcaoContaRecorrente>(
            value: _AcaoContaRecorrente.editar,
            child: Row(
              children: [
                Icon(
                  Icons.edit_rounded,
                  color: Colors.blueAccent,
                  size: 19,
                ),
                SizedBox(width: 10),
                Text(
                  'Editar',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        if (onExcluir != null)
          const PopupMenuItem<_AcaoContaRecorrente>(
            value: _AcaoContaRecorrente.excluir,
            child: Row(
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                  size: 19,
                ),
                SizedBox(width: 10),
                Text(
                  'Excluir',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final cor =
        FormatadoresContasRecorrentes.corPrioridade(prioridade);

    final vencimento = conta.proximoVencimento;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: prioridade == 3
              ? AppCores.bordaEscura
              : cor.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  color: cor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conta.nome,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${conta.categoria} • '
                      '${FormatadoresContasRecorrentes.capitalizar(conta.frequencia)}',
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blueAccent.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.blueAccent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        _textoParcela,
                        style: const TextStyle(
                          color: Colors.blueAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 13,
                          color: cor,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Próximo vencimento: '
                            '${FormatadoresContasRecorrentes.formatarData(vencimento)}',
                            style: TextStyle(
                              color: cor,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        FormatadoresContasRecorrentes.formatarMoeda(
                          conta.valor,
                        ),
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      _buildMenuAcoes(),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: cor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      FormatadoresContasRecorrentes.textoPrioridade(
                        prioridade,
                      ),
                      style: TextStyle(
                        color: cor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 15),
          const Divider(
            color: AppCores.bordaEscura,
            height: 1,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onAbrirVencimentos,
              icon: const Icon(
                Icons.event_note_rounded,
                size: 18,
              ),
              label: const Text(
                'Ver vencimentos e pagamentos',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.blueAccent,
                side: const BorderSide(
                  color: Colors.blueAccent,
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
