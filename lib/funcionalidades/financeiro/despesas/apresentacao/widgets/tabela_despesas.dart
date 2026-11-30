
import 'package:flutter/material.dart';

import '../../aplicacao/despesas_controller.dart';
import '../../../../../compartilhado/tema_cores.dart';

class TabelaDespesas extends StatelessWidget {
  final DespesasController controller;

  const TabelaDespesas({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final despesas = controller.despesasFiltradas;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppCores.bordaEscura,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.receipt_long,
                color: AppCores.textoCinza,
                size: 20,
              ),
              const SizedBox(width: 10),
              Text(
                'Despesas registradas',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Text(
                '${despesas.length} registros',
                style: TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (despesas.isEmpty)
            _construirEstadoVazio()
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 48,
                dataRowMinHeight: 58,
                dataRowMaxHeight: 72,
                horizontalMargin: 12,
                columnSpacing: 28,
                headingTextStyle: TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                dataTextStyle: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 12,
                ),
                columns: const [
                  DataColumn(label: Text('DATA')),
                  DataColumn(label: Text('DESCRIÇÃO')),
                  DataColumn(label: Text('CATEGORIA')),
                  DataColumn(label: Text('TÉCNICO')),
                  DataColumn(label: Text('PAGAMENTO')),
                  DataColumn(label: Text('STATUS')),
                  DataColumn(
                    label: Text('VALOR'),
                    numeric: true,
                  ),
                ],
                rows: despesas.map((despesa) {
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(_formatarData(despesa.dataGasto)),
                      ),
                      DataCell(
                        SizedBox(
                          width: 170,
                          child: Text(
                            despesa.descricao.isEmpty
                                ? 'Sem descrição'
                                : despesa.descricao,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(despesa.categoria),
                      ),
                      DataCell(
                        SizedBox(
                          width: 120,
                          child: Text(
                            despesa.tecnicoNome,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          despesa.formaPagamento?.isNotEmpty == true
                              ? despesa.formaPagamento!
                              : '---',
                        ),
                      ),
                      DataCell(
                        _construirStatus(despesa.status),
                      ),
                      DataCell(
                        Text(
                          _formatarMoeda(despesa.valor),
                          style: TextStyle(
                            color: _corStatus(despesa.status),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _construirEstadoVazio() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 45),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 42,
              color: AppCores.textoCinza,
            ),
            const SizedBox(height: 12),
            Text(
              'Nenhuma despesa encontrada',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Altere os filtros para consultar outros lançamentos.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppCores.textoCinza,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirStatus(String status) {
    final cor = _corStatus(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cor.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        _nomeStatus(status),
        style: TextStyle(
          color: cor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Color _corStatus(String status) {
    switch (status.toLowerCase()) {
      case 'aprovado':
        return AppCores.receita;
      case 'pendente':
        return AppCores.primaria;
      case 'rejeitado':
        return AppCores.despesa;
      default:
        return AppCores.textoCinza;
    }
  }

  String _nomeStatus(String status) {
    switch (status.toLowerCase()) {
      case 'aprovado':
        return 'Aprovado';
      case 'pendente':
        return 'Pendente';
      case 'rejeitado':
        return 'Rejeitado';
      default:
        return status;
    }
  }

  String _formatarData(DateTime data) {
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    return '$dia/$mes/${data.year}';
  }

  String _formatarMoeda(double valor) {
    final partes = valor.toStringAsFixed(2).split('.');
    final inteiro = partes[0];
    final decimal = partes[1];

    final buffer = StringBuffer();

    for (var i = 0; i < inteiro.length; i++) {
      buffer.write(inteiro[i]);

      final restante = inteiro.length - i - 1;

      if (restante > 0 && restante % 3 == 0) {
        buffer.write('.');
      }
    }

    return 'R\$ ${buffer.toString()},$decimal';
  }
}

