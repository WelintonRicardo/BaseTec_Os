import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dados/modelos/pagamento_recorrente_model.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';
import 'item_historico_pagamento_widget.dart';

class DialogHistoricoPagamentosWidget extends StatefulWidget {
  final PagamentoRecorrenteModel pagamento;
  final List<Map<String, dynamic>> historico;

  /// Desfaz um pagamento registrado por engano (recebe o id do pagamento).
  final Future<void> Function(String movimentacaoId)? aoEstornar;

  /// Recarrega o histórico depois de um estorno.
  final Future<List<Map<String, dynamic>>> Function()? aoRecarregar;

  const DialogHistoricoPagamentosWidget({
    super.key,
    required this.pagamento,
    required this.historico,
    this.aoEstornar,
    this.aoRecarregar,
  });

  @override
  State<DialogHistoricoPagamentosWidget> createState() =>
      _DialogHistoricoPagamentosWidgetState();
}

class _DialogHistoricoPagamentosWidgetState
    extends State<DialogHistoricoPagamentosWidget> {
  late List<Map<String, dynamic>> _historico;

  bool _processando = false;

  @override
  void initState() {
    super.initState();
    _historico = List<Map<String, dynamic>>.from(widget.historico);
  }

  double get _totalPago {
    var total = 0.0;

    for (final item in _historico) {
      if (item['estornado'] == true) continue;

      total += (item['valor'] as num?)?.toDouble() ?? 0;
    }

    return total;
  }

  Future<void> _estornar(Map<String, dynamic> item) async {
    final id = item['id']?.toString();

    if (id == null || widget.aoEstornar == null || _processando) return;

    final valor = (item['valor'] as num?)?.toDouble() ?? 0;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Desfazer pagamento?',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'O pagamento de '
          '${FormatadoresContasRecorrentes.formatarMoeda(valor)} será '
          'desfeito: o vencimento volta a ficar em aberto e a despesa '
          'sai dos painéis financeiros. O registro fica no histórico '
          'como estornado.',
          style: const TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desfazer pagamento'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    setState(() => _processando = true);

    try {
      await widget.aoEstornar!(id);

      if (widget.aoRecarregar != null) {
        final novo = await widget.aoRecarregar!();

        if (mounted) {
          setState(() => _historico = novo);
        }
      } else if (mounted) {
        setState(() => item['estornado'] = true);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pagamento desfeito com sucesso.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('Não foi possível desfazer o pagamento: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.of(context).size;
    final largura = (tela.width - 80).clamp(240.0, 520.0);
    final altura = (tela.height * 0.55).clamp(260.0, 420.0);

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
        width: largura,
        height: altura,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vencimento: '
              '${FormatadoresContasRecorrentes.formatarData(widget.pagamento.dataVencimento)}',
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Total pago: '
              '${FormatadoresContasRecorrentes.formatarMoeda(_totalPago)}',
              style: const TextStyle(
                color: Colors.greenAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (_processando) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 2),
            ],
            const Divider(
              color: AppCores.bordaEscura,
              height: 25,
            ),
            Expanded(
              child: _historico.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum pagamento registrado.',
                        style: TextStyle(
                          color: AppCores.textoSecundario,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _historico.length,
                      separatorBuilder: (_, _) => const Divider(
                        color: AppCores.bordaEscura,
                      ),
                      itemBuilder: (context, index) {
                        final item = _historico[index];

                        return ItemHistoricoPagamentoWidget(
                          pagamento: item,
                          aoEstornar: widget.aoEstornar == null ||
                                  _processando
                              ? null
                              : () => _estornar(item),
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
