import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/metas_receitas_controller.dart';
import '../../dominio/modelos/desempenho_meta_model.dart';
import '../../dominio/modelos/meta_receita_model.dart';
import 'cadastro_meta_receita_dialog.dart';

class PainelMetasReceitas extends StatelessWidget {
  const PainelMetasReceitas({super.key, required this.controller});

  final MetasReceitasController controller;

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

  String _nomeIndicador(String tipo) {
    switch (tipo) {
      case 'faturamento':
        return 'Faturamento';
      case 'recebimentos':
        return 'Recebimentos';
      default:
        return tipo;
    }
  }

  String _nomePeriodo(String periodicidade) {
    return periodicidade == 'anual' ? 'Anual' : 'Mensal';
  }

  String _periodo(DesempenhoMetaModel desempenho) {
    final data = desempenho.meta.dataReferencia;

    if (desempenho.meta.periodicidade == 'anual') {
      return '${data.year}';
    }

    const meses = [
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];

    return '${meses[data.month - 1]} ${data.year}';
  }

  Future<void> _abrirCadastro(BuildContext context) async {
    await CadastroMetaReceitaDialog.abrir(
      context: context,
      controller: controller,
    );
  }

  Future<void> _editarMeta(BuildContext context, MetaReceitaModel meta) async {
    await CadastroMetaReceitaDialog.abrir(
      context: context,
      controller: controller,
      meta: meta,
    );
  }

  Future<void> _alterarStatus(
    BuildContext context,
    MetaReceitaModel meta,
  ) async {
    final novoStatus = !meta.ativo;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppCores.fundoEscuro,
          title: Text(
            novoStatus ? 'Ativar meta?' : 'Desativar meta?',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            novoStatus
                ? 'A meta voltará a participar dos indicadores de desempenho.'
                : 'A meta deixará de participar dos indicadores de desempenho.',
            style: const TextStyle(color: AppCores.textoCinza),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.primaria,
                foregroundColor: AppCores.textoBranco,
              ),
              child: Text(novoStatus ? 'Ativar' : 'Desativar'),
            ),
          ],
        );
      },
    );

    if (confirmar != true || !context.mounted) return;

    final sucesso = await controller.alterarStatus(
      id: meta.id,
      ativo: novoStatus,
    );

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sucesso
              ? (novoStatus
                    ? 'Meta ativada com sucesso.'
                    : 'Meta desativada com sucesso.')
              : (controller.erro ?? 'Não foi possível alterar a meta.'),
        ),
      ),
    );
  }

  Future<void> _excluirMeta(BuildContext context, MetaReceitaModel meta) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppCores.fundoEscuro,
          title: const Text(
            'Excluir meta?',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'Esta ação excluirá permanentemente a meta cadastrada. Deseja continuar?',
            style: TextStyle(color: AppCores.textoCinza),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.despesa,
                foregroundColor: AppCores.textoBranco,
              ),
              child: const Text('Excluir'),
            ),
          ],
        );
      },
    );

    if (confirmar != true || !context.mounted) return;

    final sucesso = await controller.excluirMeta(meta.id);

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sucesso
              ? 'Meta excluída com sucesso.'
              : (controller.erro ?? 'Não foi possível excluir a meta.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final desempenhos = controller.desempenhos;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                const Text(
                  'Metas e crescimento',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _abrirCadastro(context),
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('Nova meta'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppCores.primaria,
                    foregroundColor: AppCores.textoBranco,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            if (controller.carregando)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),

            if (controller.erro != null) _mensagem(controller.erro!),

            if (!controller.carregando && desempenhos.isEmpty)
              _estadoVazio()
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final largura = constraints.maxWidth;
                  final colunas = largura >= 650 ? 2 : 1;
                  const espacamento = 14.0;

                  final larguraCard =
                      (largura - espacamento * (colunas - 1)) / colunas;

                  return Wrap(
                    spacing: espacamento,
                    runSpacing: espacamento,
                    children: [
                      for (final desempenho in desempenhos)
                        SizedBox(
                          width: larguraCard,
                          child: _cardMeta(context, desempenho),
                        ),
                    ],
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _cardMeta(BuildContext context, DesempenhoMetaModel desempenho) {
    final meta = desempenho.meta;
    final atingiu = desempenho.atingiuMeta;
    final progresso = desempenho.progresso.clamp(0.0, 1.0);
    final percentual = desempenho.percentualAlcancado;

    final cor = atingiu ? AppCores.receita : AppCores.primaria;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  meta.tipoIndicador == 'faturamento'
                      ? Icons.trending_up_rounded
                      : Icons.account_balance_wallet_outlined,
                  color: cor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _nomeIndicador(meta.tipoIndicador),
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_nomePeriodo(meta.periodicidade)} • ${_periodo(desempenho)}',
                      style: const TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Gerenciar meta',
                color: AppCores.fundoEscuro,
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppCores.textoCinza,
                ),
                onSelected: (acao) {
                  switch (acao) {
                    case 'editar':
                      _editarMeta(context, meta);
                      break;
                    case 'status':
                      _alterarStatus(context, meta);
                      break;
                    case 'excluir':
                      _excluirMeta(context, meta);
                      break;
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'editar',
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          color: AppCores.textoBranco,
                          size: 19,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Editar',
                          style: TextStyle(color: AppCores.textoBranco),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'status',
                    child: Row(
                      children: [
                        Icon(
                          meta.ativo
                              ? Icons.pause_circle_outline
                              : Icons.play_circle_outline,
                          color: AppCores.textoBranco,
                          size: 19,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          meta.ativo ? 'Desativar' : 'Ativar',
                          style: const TextStyle(color: AppCores.textoBranco),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'excluir',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline,
                          color: AppCores.despesa,
                          size: 19,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Excluir',
                          style: TextStyle(color: AppCores.despesa),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Icon(
                atingiu ? Icons.check_circle_rounded : Icons.flag_outlined,
                color: atingiu ? AppCores.receita : AppCores.textoCinza,
                size: 21,
              ),
            ],
          ),

          const SizedBox(height: 22),

          const Text(
            'VALOR DA META',
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            _moeda(desempenho.valorMeta),
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 18),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Realizado',
                style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
              ),
              Text(
                _moeda(desempenho.valorRealizado),
                style: TextStyle(
                  color: cor,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progresso,
              minHeight: 9,
              backgroundColor: AppCores.bordaEscura,
              valueColor: AlwaysStoppedAnimation<Color>(cor),
            ),
          ),

          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${percentual.toStringAsFixed(1).replaceAll('.', ',')}% alcançado',
                style: TextStyle(
                  color: cor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                atingiu ? 'Meta atingida' : 'Em andamento',
                style: const TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 11,
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.fundoEscuro,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cor.withOpacity(0.25)),
            ),
            child: Text(
              atingiu
                  ? 'Meta superada em ${_moeda(desempenho.valorExcedente)}.'
                  : 'Faltam ${_moeda(desempenho.valorRestante)} para atingir a meta.',
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _estadoVazio() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: const Column(
        children: [
          Icon(Icons.flag_outlined, color: AppCores.textoCinza, size: 34),
          SizedBox(height: 12),
          Text(
            'Nenhuma meta cadastrada para o período atual.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppCores.textoBranco,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Cadastre metas para acompanhar o crescimento do faturamento e dos recebimentos.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mensagem(String erro) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.despesa.withOpacity(0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.despesa.withOpacity(0.3)),
      ),
      child: Text(
        erro,
        style: const TextStyle(color: AppCores.textoBranco, fontSize: 12),
      ),
    );
  }
}
