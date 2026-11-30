
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/despesas_controller.dart';

class ResumoDespesas extends StatelessWidget {
  final DespesasController controller;

  const ResumoDespesas({
    super.key,
    required this.controller,
  });

  String _moeda(double valor) {
    final partes = valor.toStringAsFixed(2).split('.');
    final inteiro = partes[0];
    final buffer = StringBuffer();

    for (int i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(inteiro[i]);
    }

    return 'R\$ ${buffer.toString()},${partes[1]}';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 700;
        final largura = mobile
            ? constraints.maxWidth
            : (constraints.maxWidth - 24) / 3;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: largura,
              child: _CardResumo(
                titulo: 'Despesas aprovadas',
                valor: _moeda(controller.totalAprovado),
                quantidade: controller.quantidadeAprovada,
                descricao: 'Total efetivo de despesas',
                icone: Icons.check_circle_outline_rounded,
                cor: AppCores.receita,
              ),
            ),
            SizedBox(
              width: largura,
              child: _CardResumo(
                titulo: 'Despesas pendentes',
                valor: _moeda(controller.totalPendente),
                quantidade: controller.quantidadePendente,
                descricao: 'Aguardando aprovação',
                icone: Icons.schedule_rounded,
                cor: AppCores.primaria,
              ),
            ),
            SizedBox(
              width: largura,
              child: _CardResumo(
                titulo: 'Despesas rejeitadas',
                valor: _moeda(controller.totalRejeitado),
                quantidade: controller.quantidadeRejeitada,
                descricao: 'Não contabilizadas',
                icone: Icons.cancel_outlined,
                cor: AppCores.despesa,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CardResumo extends StatelessWidget {
  final String titulo;
  final String valor;
  final int quantidade;
  final String descricao;
  final IconData icone;
  final Color cor;

  const _CardResumo({
    required this.titulo,
    required this.valor,
    required this.quantidade,
    required this.descricao,
    required this.icone,
    required this.cor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(18),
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
                    color: AppCores.textoCinza,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: TextStyle(
                color: cor,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '$quantidade lançamento(s)',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            descricao,
            style: const TextStyle(
              color: AppCores.textoCinza,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

