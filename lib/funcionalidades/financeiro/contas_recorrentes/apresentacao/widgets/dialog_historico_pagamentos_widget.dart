
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dados/modelos/pagamento_recorrente_model.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';
import 'item_historico_pagamento_widget.dart';

class DialogHistoricoPagamentosWidget extends StatelessWidget {
  final PagamentoRecorrenteModel pagamento;
  final List<Map<String, dynamic>> historico;

  const DialogHistoricoPagamentosWidget({
    super.key,
    required this.pagamento,
    required this.historico,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppCores.cardEscuro,
      title: const Text(
        'Histórico de pagamentos',
        style: TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: SizedBox(
        width: 520,
        height: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vencimento: '
              '${FormatadoresContasRecorrentes.formatarData(pagamento.dataVencimento)}',
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Total pago: '
              '${FormatadoresContasRecorrentes.formatarMoeda(pagamento.valorPago)}',
              style: const TextStyle(
                color: Colors.greenAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Divider(
              color: AppCores.bordaEscura,
              height: 25,
            ),
            Expanded(
              child: historico.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum pagamento registrado.',
                        style: TextStyle(
                          color: AppCores.textoSecundario,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: historico.length,
                      separatorBuilder: (_, _) => const Divider(
                        color: AppCores.bordaEscura,
                      ),
                      itemBuilder: (context, index) {
                        return ItemHistoricoPagamentoWidget(
                          pagamento: historico[index],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
