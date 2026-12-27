
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

class ItemHistoricoPagamentoWidget extends StatelessWidget {
  final Map<String, dynamic> pagamento;
  final VoidCallback? aoEstornar;

  const ItemHistoricoPagamentoWidget({
    super.key,
    required this.pagamento,
    this.aoEstornar,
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
    final estornado = pagamento['estornado'] == true;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: (estornado ? Colors.grey : Colors.green)
              .withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          estornado ? Icons.undo_rounded : Icons.check_rounded,
          color: estornado ? Colors.grey : Colors.greenAccent,
        ),
      ),
      title: Text(
        estornado
            ? '${FormatadoresContasRecorrentes.formatarMoeda(valor)}'
                ' (estornado)'
            : FormatadoresContasRecorrentes.formatarMoeda(valor),
        style: TextStyle(
          color: estornado
              ? AppCores.textoSecundario
              : AppCores.textoBranco,
          fontWeight: FontWeight.bold,
          decoration: estornado ? TextDecoration.lineThrough : null,
        ),
      ),
      trailing: (estornado || aoEstornar == null)
          ? null
          : TextButton.icon(
              onPressed: aoEstornar,
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: const Text('Desfazer'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.orangeAccent,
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
