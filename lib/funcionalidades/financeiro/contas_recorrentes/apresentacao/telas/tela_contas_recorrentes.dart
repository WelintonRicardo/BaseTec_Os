
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/contas_recorrentes_controller.dart';
import '../../dados/modelos/conta_recorrente_model.dart';
import '../../dados/modelos/pagamento_recorrente_model.dart';
import '../../dados/repositorios/contas_recorrentes_repository.dart';
import '../widgets/cabecalho_contas_widget.dart';
import '../widgets/indicadores_contas_widget.dart';
import '../widgets/pesquisa_contas_widget.dart';
import '../widgets/filtros_frequencia_widget.dart';
import '../widgets/card_conta_recorrente_widget.dart';
import '../widgets/card_vencimento_widget.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';
import '../widgets/dialog_registrar_pagamento_widget.dart';
import '../widgets/dialog_historico_pagamentos_widget.dart';
import '../widgets/dialog_cadastro_conta_recorrente_widget.dart';

class TelaContasRecorrentes extends StatefulWidget {
  const TelaContasRecorrentes({super.key});

  @override
  State<TelaContasRecorrentes> createState() =>
      _TelaContasRecorrentesState();
}

class _TelaContasRecorrentesState
    extends State<TelaContasRecorrentes> {
  late final ContasRecorrentesController _controller;

  final TextEditingController _pesquisaController =
      TextEditingController();

  static const List<String> _formasPagamento = [
    'PIX',
    'Dinheiro',
    'Cartão de crédito',
    'Cartão de débito',
    'Boleto',
    'Transferência',
    'Débito automático',
    'Outro',
  ];

  @override
  void initState() {
    super.initState();

    _controller = ContasRecorrentesController();
    _controller.carregarContas();
  }

  @override
  void dispose() {
    _pesquisaController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _mostrarMensagem(
    String mensagem, {
    bool erro = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem),
        backgroundColor:
            erro ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  // ==========================================================
  // ORGANIZAÇÃO DOS VENCIMENTOS
  // ==========================================================

  bool _ehPagamentoPendente(
    PagamentoRecorrenteModel pagamento,
  ) {
    final status = pagamento.status.toLowerCase().trim();

    final foiPago = status == 'pago';
    final foiCancelado = status == 'cancelado';

    return !foiPago &&
        !foiCancelado &&
        pagamento.valorRestante > 0;
  }

  DateTime _dataSemHorario(DateTime data) {
    return DateTime(
      data.year,
      data.month,
      data.day,
    );
  }

  List<PagamentoRecorrenteModel> _ordenarPagamentos(
    List<PagamentoRecorrenteModel> lista,
  ) {
    final resultado = List<PagamentoRecorrenteModel>.from(lista);

    resultado.sort((a, b) {
      final aPendente = _ehPagamentoPendente(a);
      final bPendente = _ehPagamentoPendente(b);

      if (aPendente != bPendente) {
        return aPendente ? -1 : 1;
      }

      final dataA = _dataSemHorario(a.dataVencimento);
      final dataB = _dataSemHorario(b.dataVencimento);

      return dataA.compareTo(dataB);
    });

    return resultado;
  }

  // ==========================================================
  // CADASTRO
  // ==========================================================

  Future<void> _abrirCadastro() async {
    final resultado = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return DialogCadastroContaRecorrenteWidget(
          aoSalvar: (conta) async {
            try {
              await _controller.cadastrarConta(conta);
              return 'sucesso';
            } on ContaRecorrenteSalvaSemVencimentosException {
              return 'salva_sem_vencimentos';
            }
          },
        );
      },
    );

    if (!mounted) return;

    if (resultado == 'sucesso') {
      _mostrarMensagem(
        'Conta cadastrada e vencimentos gerados com sucesso!',
      );
    } else if (resultado == 'salva_sem_vencimentos') {
      _mostrarMensagem(
        'A conta foi salva, mas não foi possível gerar os vencimentos.',
        erro: true,
      );

      await _controller.carregarContas();
    }
  }

  // ==========================================================
  // EDITAR CONTA
  // ==========================================================

  Future<void> _abrirEdicao(
    ContaRecorrenteModel conta,
  ) async {
    if (conta.id == null) {
      _mostrarMensagem(
        'Não foi possível identificar esta conta.',
        erro: true,
      );
      return;
    }

    final resultado = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return DialogCadastroContaRecorrenteWidget(
          conta: conta,
          aoSalvar: (contaEditada) async {
            await _controller.editarContaRecorrente(contaEditada);
            return 'sucesso';
          },
        );
      },
    );

    if (!mounted) return;

    if (resultado == 'sucesso') {
      _mostrarMensagem(
        'Conta recorrente atualizada com sucesso!',
      );
    }
  }

  // ==========================================================
  // EXCLUIR CONTA
  // ==========================================================

  Future<void> _confirmarExclusao(
    ContaRecorrenteModel conta,
  ) async {
    if (conta.id == null) {
      _mostrarMensagem(
        'Não foi possível identificar esta conta.',
        erro: true,
      );
      return;
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: const Text(
            'Excluir conta recorrente?',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text.rich(
            TextSpan(
              style: const TextStyle(
                color: AppCores.textoSecundario,
                height: 1.5,
              ),
              children: [
                const TextSpan(
                  text: 'Deseja realmente excluir a conta ',
                ),
                TextSpan(
                  text: conta.nome,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const TextSpan(
                  text:
                      '?\n\nA conta será desativada e não gerará novos vencimentos.\n\n'
                      'Pagamentos realizados, pagamentos parciais, históricos '
                      'e vencimentos atrasados serão preservados.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancelar'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Excluir conta'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmar != true) return;

    try {
      await _controller.excluirContaRecorrente(conta.id!);

      if (!mounted) return;

      _mostrarMensagem(
        'Conta desativada com sucesso!',
      );
    } catch (e) {
      if (!mounted) return;

      _mostrarMensagem(
        'Não foi possível excluir a conta: $e',
        erro: true,
      );
    }
  }

  // ==========================================================
  // ABRIR VENCIMENTOS
  // ==========================================================

  Future<void> _abrirVencimentos(
    ContaRecorrenteModel conta,
  ) async {
    if (conta.id == null) return;

    List<PagamentoRecorrenteModel> pagamentos;

    try {
      final carregados =
          await _controller.listarPagamentos(conta.id!);

      pagamentos = _ordenarPagamentos(carregados);
    } catch (e) {
      _mostrarMensagem(
        'Não foi possível carregar os vencimentos: $e',
        erro: true,
      );
      return;
    }

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, atualizarDialog) {
            final indicePrioritario = pagamentos.indexWhere(
              _ehPagamentoPendente,
            );

            return AlertDialog(
              backgroundColor: AppCores.cardEscuro,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    conta.nome,
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Histórico de vencimentos',
                    style: TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 13,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 650,
                height: 480,
                child: pagamentos.isEmpty
                    ? const Center(
                        child: Text(
                          'Nenhum vencimento encontrado.',
                          style: TextStyle(
                            color: AppCores.textoSecundario,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: pagamentos.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final pagamento = pagamentos[index];

                          return CardVencimentoWidget(
                            pagamento: pagamento,
                            destaque: index == indicePrioritario,
                            aoPagar: () async {
                              final resultado =
                                  await _abrirPagamento(pagamento);

                              if (resultado != true) return;

                              try {
                                final atualizados =
                                    await _controller.listarPagamentos(
                                  conta.id!,
                                );

                                if (!dialogContext.mounted) return;

                                atualizarDialog(() {
                                  pagamentos =
                                      _ordenarPagamentos(atualizados);
                                });
                              } catch (e) {
                                if (!dialogContext.mounted) return;

                                ScaffoldMessenger.of(
                                  dialogContext,
                                ).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Pagamento registrado, mas houve '
                                      'um erro ao atualizar a lista: $e',
                                    ),
                                  ),
                                );
                              }
                            },
                            aoVerHistorico: () {
                              _abrirHistorico(pagamento);
                            },
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Fechar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==========================================================
  // REGISTRAR PAGAMENTO
  // ==========================================================

  Future<bool?> _abrirPagamento(
    PagamentoRecorrenteModel pagamento,
  ) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return DialogRegistrarPagamentoWidget(
          pagamento: pagamento,
          formasPagamento: _formasPagamento,
          aoConfirmar: ({
            required double valor,
            required String formaPagamento,
            String? observacoes,
          }) {
            return _controller.registrarPagamento(
              pagamentoId: pagamento.id!,
              valor: valor,
              formaPagamento: formaPagamento,
              observacoes: observacoes,
            );
          },
        );
      },
    );
  }

  // ==========================================================
  // HISTÓRICO DE PAGAMENTOS
  // ==========================================================

  Future<void> _abrirHistorico(
    PagamentoRecorrenteModel pagamento,
  ) async {
    if (pagamento.id == null) return;

    List<Map<String, dynamic>> historico;

    try {
      historico = await _controller.listarHistorico(
        pagamento.id!,
      );
    } catch (e) {
      _mostrarMensagem(
        'Não foi possível carregar o histórico: $e',
        erro: true,
      );
      return;
    }

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return DialogHistoricoPagamentosWidget(
          pagamento: pagamento,
          historico: historico,
          aoEstornar: (movimentacaoId) {
            return _controller.estornarPagamento(movimentacaoId);
          },
          aoRecarregar: () {
            return _controller.listarHistorico(pagamento.id!);
          },
        );
      },
    );
  }

  // ==========================================================
  // TELA
  // ==========================================================

  // ==========================================================
  // LISTA AGRUPADA POR SITUAÇÃO (atrasadas, em breve, em dia)
  // ==========================================================

  Widget _listaAgrupada(List<ContaRecorrenteModel> contas) {
    final grupos = <int, List<ContaRecorrenteModel>>{1: [], 2: [], 3: []};

    for (final conta in contas) {
      final p = _controller.prioridadeDaConta(conta);

      (grupos[p] ?? grupos[3]!).add(conta);
    }

    const titulos = {
      1: 'Atrasadas',
      2: 'Vencem em breve',
      3: 'Em dia',
    };

    return LayoutBuilder(
      builder: (context, c) {
        const espaco = 14.0;

        final colunas = c.maxWidth >= 1100
            ? 3
            : c.maxWidth >= 700
                ? 2
                : 1;

        final larguraCard = (c.maxWidth - espaco * (colunas - 1)) / colunas;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in const [1, 2, 3])
              if (grupos[p]!.isNotEmpty) ...[
                _cabecalhoGrupo(titulos[p]!, p, grupos[p]!),
                const SizedBox(height: 12),
                Wrap(
                  spacing: espaco,
                  runSpacing: espaco,
                  children: [
                    for (final conta in grupos[p]!)
                      SizedBox(
                        width: larguraCard,
                        child: CardContaRecorrenteWidget(
                          conta: conta,
                          prioridade: p,
                          onAbrirVencimentos: () => _abrirVencimentos(conta),
                          onEditar: () => _abrirEdicao(conta),
                          onExcluir: () => _confirmarExclusao(conta),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 26),
              ],
          ],
        );
      },
    );
  }

  Widget _cabecalhoGrupo(
    String titulo,
    int prioridade,
    List<ContaRecorrenteModel> contas,
  ) {
    final cor = FormatadoresContasRecorrentes.corPrioridade(prioridade);

    final total = contas.fold<double>(0, (a, c) => a + c.valor);

    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '${contas.length}',
            style: TextStyle(
              color: cor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const Spacer(),
        Text(
          FormatadoresContasRecorrentes.formatarMoeda(total),
          style: TextStyle(
            color: cor,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.of(context).size.width;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final contas = _controller.contasFiltradas;

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: RefreshIndicator(
            onRefresh: _controller.carregarContas,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.all(
                largura < 600 ? 16 : 28,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CabecalhoContasWidget(
                    onAtualizar: _controller.carregarContas,
                    onNovaConta: _abrirCadastro,
                  ),

                  const SizedBox(height: 28),

                  IndicadoresContasWidget(
                    quantidadeContas:
                        _controller.quantidadeContas,
                    totalCadastrado:
                        _controller.totalCadastrado,
                    quantidadeAtrasadas:
                        _controller.quantidadeAtrasadas,
                    quantidadeProximas:
                        _controller.quantidadeProximas,
                  ),

                  const SizedBox(height: 28),

                  PesquisaContasWidget(
                    controller: _pesquisaController,
                    onChanged: _controller.definirPesquisa,
                  ),

                  const SizedBox(height: 18),

                  FiltrosFrequenciaWidget(
                    filtroSelecionado:
                        _controller.filtroFrequencia,
                    onFiltroAlterado:
                        _controller.definirFiltro,
                  ),

                  const SizedBox(height: 22),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Suas contas',
                          style: TextStyle(
                            color: AppCores.textoBranco,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        '${contas.length} registros',
                        style: const TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 15),

                  if (_controller.carregando)
                    const Padding(
                      padding: EdgeInsets.all(50),
                      child: Center(
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_controller.erro != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(25),
                      decoration: BoxDecoration(
                        color: AppCores.cardEscuro,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.redAccent.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: Colors.redAccent,
                            size: 35,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _controller.erro!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppCores.textoBranco,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: _controller.carregarContas,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    )
                  else if (contas.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(35),
                      decoration: BoxDecoration(
                        color: AppCores.cardEscuro,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppCores.bordaEscura,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 42,
                            color: AppCores.textoCinza,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Nenhuma conta encontrada',
                            style: TextStyle(
                              color: AppCores.textoBranco,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Cadastre uma conta ou altere os filtros.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppCores.textoSecundario,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _listaAgrupada(contas),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
