
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

class ItemHistoricoPagamentoWidget extends StatelessWidget {
  final Map<String, dynamic> pagamento;

  const ItemHistoricoPagamentoWidget({
    super.key,
    required this.pagamento,
  });

  @override
  Widget build(BuildContext context) {
    final valor = (pagamento['valor'] as num?)?.toDouble() ?? 0;

    final dataTexto = pagamento['data_pagamento']?.toString();

    DateTime? data;

    if (dataTexto != null) {
      data = DateTime.tryParse(dataTexto);
    }

    final forma = pagamento['forma_pagamento']?.toString();
    final observacoes = pagamento['observacoes']?.toString();

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.green.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.check_rounded,
          color: Colors.greenAccent,
        ),
      ),
      title: Text(
        FormatadoresContasRecorrentes.formatarMoeda(valor),
        style: const TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.bold,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (data != null)
            Text(
              'Registrado em '
              '${FormatadoresContasRecorrentes.formatarData(data.toLocal())} '
              '${data.toLocal().hour.toString().padLeft(2, '0')}:'
              '${data.toLocal().minute.toString().padLeft(2, '0')}',
            ),
          if (forma != null && forma.isNotEmpty)
            Text('Forma: $forma'),
          if (observacoes != null && observacoes.isNotEmpty)
            Text('Obs.: $observacoes'),
        ],
      ),
    );
  }
}
