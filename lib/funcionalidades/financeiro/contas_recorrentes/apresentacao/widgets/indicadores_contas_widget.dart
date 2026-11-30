
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

class IndicadoresContasWidget extends StatelessWidget {
  final int quantidadeContas;
  final double totalCadastrado;
  final int quantidadeAtrasadas;
  final int quantidadeProximas;

  const IndicadoresContasWidget({
    super.key,
    required this.quantidadeContas,
    required this.totalCadastrado,
    required this.quantidadeAtrasadas,
    required this.quantidadeProximas,
  });

  Widget _indicador({
    required String titulo,
    required String valor,
    required IconData icone,
    required Color cor,
    required String descricao,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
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
              Icon(icone, color: cor, size: 21),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            valor,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            descricao,
            style: const TextStyle(
              color: AppCores.textoCinza,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.of(context).size.width;

    final colunas = largura >= 1250
        ? 4
        : largura >= 850
            ? 2
            : 1;

    return LayoutBuilder(
      builder: (context, constraints) {
        const espacamento = 14.0;

        final larguraCard =
            (constraints.maxWidth -
                    espacamento * (colunas - 1)) /
                colunas;

        return Wrap(
          spacing: espacamento,
          runSpacing: espacamento,
          children: [
            SizedBox(
              width: larguraCard,
              child: _indicador(
                titulo: 'Contas cadastradas',
                valor: '$quantidadeContas',
                icone: Icons.receipt_long_rounded,
                cor: Colors.blueAccent,
                descricao: 'Contas ativas',
              ),
            ),
            SizedBox(
              width: larguraCard,
              child: _indicador(
                titulo: 'Total cadastrado',
                valor: FormatadoresContasRecorrentes.formatarMoeda(
                  totalCadastrado,
                ),
                icone: Icons.account_balance_wallet_rounded,
                cor: Colors.greenAccent,
                descricao: 'Soma dos valores cadastrados',
              ),
            ),
            SizedBox(
              width: larguraCard,
              child: _indicador(
                titulo: 'Contas atrasadas',
                valor: '$quantidadeAtrasadas',
                icone: Icons.warning_amber_rounded,
                cor: Colors.redAccent,
                descricao: 'Vencimento anterior a hoje',
              ),
            ),
            SizedBox(
              width: larguraCard,
              child: _indicador(
                titulo: 'Vencimentos próximos',
                valor: '$quantidadeProximas',
                icone: Icons.schedule_rounded,
                cor: Colors.amber,
                descricao: 'Hoje e próximos três dias',
              ),
            ),
          ],
        );
      },
    );
  }
}
