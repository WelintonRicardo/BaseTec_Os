
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dados/modelos/pagamento_recorrente_model.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

class CardVencimentoWidget extends StatelessWidget {
  final PagamentoRecorrenteModel pagamento;
  final VoidCallback aoPagar;
  final VoidCallback aoVerHistorico;
  final bool destaque;

  const CardVencimentoWidget({
    super.key,
    required this.pagamento,
    required this.aoPagar,
    required this.aoVerHistorico,
    this.destaque = false,
  });

  @override
  Widget build(BuildContext context) {
    final situacao =
        FormatadoresContasRecorrentes.situacaoPagamento(pagamento);

    final cor =
        FormatadoresContasRecorrentes.corSituacao(pagamento);

    final podePagar =
        pagamento.status != 'pago' &&
        pagamento.status != 'cancelado' &&
        pagamento.valorRestante > 0;

    final corDestaque = pagamento.dataVencimento
            .isBefore(DateTime(
              DateTime.now().year,
              DateTime.now().month,
              DateTime.now().day,
            ))
        ? Colors.redAccent
        : Colors.orangeAccent;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: destaque
            ? corDestaque.withValues(alpha: 0.09)
            : Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: destaque
              ? corDestaque.withValues(alpha: 0.75)
              : AppCores.bordaEscura,
          width: destaque ? 1.6 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (destaque) ...[
            Row(
              children: [
                Icon(
                  Icons.priority_high_rounded,
                  color: corDestaque,
                  size: 16,
                ),
                const SizedBox(width: 5),
                Text(
                  'PRÓXIMO PAGAMENTO PRIORITÁRIO',
                  style: TextStyle(
                    color: corDestaque,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Icon(
                Icons.calendar_month_rounded,
                color: destaque
                    ? corDestaque
                    : AppCores.textoSecundario,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  FormatadoresContasRecorrentes.formatarData(
                    pagamento.dataVencimento,
                  ),
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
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
                  situacao,
                  style: TextStyle(
                    color: cor,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 20,
            runSpacing: 10,
            children: [
              _informacaoPagamento(
                'Previsto',
                FormatadoresContasRecorrentes.formatarMoeda(
                  pagamento.valorPrevisto,
                ),
              ),
              _informacaoPagamento(
                'Pago',
                FormatadoresContasRecorrentes.formatarMoeda(
                  pagamento.valorPago,
                ),
              ),
              _informacaoPagamento(
                'Restante',
                FormatadoresContasRecorrentes.formatarMoeda(
                  pagamento.valorRestante,
                ),
                cor: pagamento.valorRestante > 0
                    ? Colors.orangeAccent
                    : Colors.greenAccent,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (podePagar)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: aoPagar,
                    icon: const Icon(
                      Icons.payments_rounded,
                      size: 17,
                    ),
                    label: const Text('Registrar pagamento'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
              if (podePagar) const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: aoVerHistorico,
                icon: const Icon(
                  Icons.history_rounded,
                  size: 17,
                ),
                label: const Text('Histórico'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppCores.textoBranco,
                  side: BorderSide(
                    color: AppCores.bordaEscura,
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _informacaoPagamento(
    String titulo,
    String valor, {
    Color? cor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoCinza,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          valor,
          style: TextStyle(
            color: cor ?? AppCores.textoBranco,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
