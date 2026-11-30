
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

import '../../aplicacao/lancamentos_controller.dart';
import '../../aplicacao/financeiro_controller.dart';

import '../../dominio/modelos/lancamento_model.dart';

import '../../widgets/card_resumo.dart';
import '../../widgets/fluxo_caixa.dart';
import '../../widgets/grafico_pizza.dart';
import '../../widgets/lista_transacoes.dart';
import '../../widgets/proximas_contas.dart';
import '../../widgets/ranking_despesas.dart';
import '../../widgets/saldo_meta.dart';
import '../../widgets/modal_novo_lancamento.dart';

import '../../dados/servicos/financeiro_service.dart';
import '../../dominio/modelos/transacao_model.dart';

class TelaFinanceiro extends StatefulWidget {
  const TelaFinanceiro({super.key});

  @override
  State<TelaFinanceiro> createState() => _TelaFinanceiroState();
}

class _TelaFinanceiroState extends State<TelaFinanceiro> {
  final FinanceiroService financeiroService = FinanceiroService();

  final FinanceiroController financeiroController =
      FinanceiroController();

  final LancamentosController lancamentosController =
      LancamentosController();

  bool carregando = false;

  static const int limiteUltimasTransacoes = 5;

  static const List<String> meses = [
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

  String get periodoSelecionado {
    return '${meses[financeiroController.mesSelecionado - 1]} '
        '${financeiroController.anoSelecionado}';
  }

  // ==========================================================
  // ÚLTIMAS 5 TRANSAÇÕES
  // ==========================================================

  List<Transacao> get ultimasTransacoes {
  final transacoes = List<Transacao>.from(
    financeiroController.transacoes,
  );

  transacoes.sort(
    (a, b) => b.data.compareTo(a.data),
  );

  return transacoes.take(5).toList();
}

  @override
  void initState() {
    super.initState();
    carregarFinanceiro();
  }

  // ==========================================================
  // CARREGAR FINANCEIRO
  // ==========================================================

  Future<void> carregarFinanceiro() async {
    if (carregando) return;

    if (mounted) {
      setState(() {
        carregando = true;
      });
    }

    try {
      await financeiroService.iniciar();

      // A sincronização de OS antigas permanece desativada.
      // Não reativar até corrigirmos a geração de receitas históricas.

      final transacoes = await financeiroService.buscarTransacoes(
        dataInicial: financeiroController.dataInicial,
        dataFinal: financeiroController.dataFinal,
      );

      if (!mounted) return;

      financeiroController.carregarTransacoes(transacoes);

      debugPrint(
        'FINANCEIRO CARREGADO: ${transacoes.length} transações',
      );

      debugPrint(
        'RECEITAS: ${financeiroController.totalReceitas}',
      );

      debugPrint(
        'DESPESAS APROVADAS: ${financeiroController.totalDespesas}',
      );

      debugPrint(
        'GASTOS PENDENTES: ${financeiroController.totalGastosPendentes}',
      );
    } catch (e, stackTrace) {
      debugPrint('ERRO AO CARREGAR FINANCEIRO: $e');
      debugPrint('$stackTrace');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao carregar financeiro: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          carregando = false;
        });
      }
    }
  }

  // ==========================================================
  // NOVO LANÇAMENTO
  // ==========================================================

  void _abrirNovoLancamento() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return ModalNovoLancamento(
          onSalvar: (LancamentoModel lancamento) async {
            // Aguarda a gravação no Supabase.
            await lancamentosController.adicionarLancamento(
              lancamento,
            );

            // Atualiza o dashboard após salvar.
            if (mounted) {
              await carregarFinanceiro();
            }
          },
        );
      },
    );
  }

  // ==========================================================
  // NAVEGAR ENTRE MESES
  // ==========================================================

  Future<void> _mesAnterior() async {
    if (carregando) return;

    financeiroController.mesAnterior();

    await carregarFinanceiro();
  }

  Future<void> _proximoMes() async {
    if (carregando) return;

    financeiroController.proximoMes();

    await carregarFinanceiro();
  }

  // ==========================================================
  // DISPOSE
  // ==========================================================

  @override
  void dispose() {
    financeiroService.dispose();
    super.dispose();
  }

  // ==========================================================
  // BUILD PRINCIPAL
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final larguraTela = MediaQuery.sizeOf(context).width;

    final bool mobile = larguraTela < 600;
    final bool compacto = larguraTela < 1000;

    return AnimatedBuilder(
      animation: financeiroController,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppCores.fundoEscuro,
          appBar: AppBar(
            elevation: 0,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            toolbarHeight: mobile ? 58 : 70,
            title: Text(
              mobile ? 'Financeiro' : 'Dashboard Financeiro',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.bold,
                fontSize: mobile ? 20 : 26,
              ),
            ),
            actions: [
              if (mobile)
                IconButton(
                  tooltip: 'Novo lançamento',
                  onPressed: _abrirNovoLancamento,
                  icon: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: AppCores.receita,
                    size: 29,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 20),
                  child: ElevatedButton.icon(
                    onPressed: _abrirNovoLancamento,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Novo lançamento'),
                  ),
                ),
              if (mobile) const SizedBox(width: 8),
            ],
          ),
          body: Container(
            decoration: const BoxDecoration(
              gradient: AppCores.gradienteFundo,
            ),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final largura = constraints.maxWidth;

                  final double paddingHorizontal = largura < 380
                      ? 12
                      : largura < 600
                          ? 16
                          : largura < 1000
                              ? 22
                              : 24;

                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      paddingHorizontal,
                      12,
                      paddingHorizontal,
                      32,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 1600,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ======================================
                            // SELETOR DE PERÍODO
                            // ======================================

                            _construirSeletorPeriodo(
                              mobile: mobile,
                            ),

                            const SizedBox(height: 20),

                            if (carregando) ...[
                              const LinearProgressIndicator(
                                minHeight: 3,
                              ),
                              const SizedBox(height: 16),
                            ],

                            // ======================================
                            // CARDS DE RESUMO
                            // ======================================

                            _construirCardsResumo(
                              largura: largura,
                              compacto: compacto,
                            ),

                            const SizedBox(height: 24),

                            // ======================================
                            // VISÃO PRINCIPAL
                            // ======================================

                            if (compacto)
                              Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  SaldoMeta(
                                    controller: financeiroController,
                                    metaMensal: 15000,
                                  ),

                                  const SizedBox(height: 18),

                                  _secao(
                                    titulo: 'Visão Geral de Gastos',
                                    child: GraficoPizza(
                                      controller: financeiroController,
                                    ),
                                  ),

                                  const SizedBox(height: 18),

                                  _secao(
                                    titulo: 'Últimas Transações',
                                    child: ListaTransacoes(
                                      transacoes: ultimasTransacoes,
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: SaldoMeta(
                                      controller: financeiroController,
                                      metaMensal: 15000,
                                    ),
                                  ),

                                  const SizedBox(width: 18),

                                  Expanded(
                                    child: _secao(
                                      titulo: 'Visão Geral de Gastos',
                                      child: GraficoPizza(
                                        controller: financeiroController,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(width: 18),

                                  Expanded(
                                    child: _secao(
                                      titulo: 'Últimas Transações',
                                      child: ListaTransacoes(
                                        transacoes: ultimasTransacoes,
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                            const SizedBox(height: 24),

                            // ======================================
                            // CONTAS E RANKING
                            // ======================================

                            if (compacto)
                              Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  _secao(
                                    titulo: 'Próximas Contas',
                                    child: ProximasContas(
                                      contas: [
                                        {
                                          'descricao': 'Conta de Luz',
                                          'valor': 300.0,
                                          'data': '15/06/2026',
                                        },
                                        {
                                          'descricao': 'Internet',
                                          'valor': 120.0,
                                          'data': '20/06/2026',
                                        },
                                        {
                                          'descricao': 'Cartão de Crédito',
                                          'valor': 1500.0,
                                          'data': '25/06/2026',
                                        },
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 18),

                                  _secao(
                                    titulo: 'Ranking de Despesas',
                                    child: RankingDespesas(
                                      controller: financeiroController,
                                    ),
                                  ),
                                ],
                              )
                            else
                              Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _secao(
                                      titulo: 'Próximas Contas',
                                      child: ProximasContas(
                                        contas: [
                                          {
                                            'descricao': 'Conta de Luz',
                                            'valor': 300.0,
                                            'data': '15/06/2026',
                                          },
                                          {
                                            'descricao': 'Internet',
                                            'valor': 120.0,
                                            'data': '20/06/2026',
                                          },
                                          {
                                            'descricao': 'Cartão de Crédito',
                                            'valor': 1500.0,
                                            'data': '25/06/2026',
                                          },
                                        ],
                                      ),
                                    ),
                                  ),

                                  const SizedBox(width: 18),

                                  Expanded(
                                    child: _secao(
                                      titulo: 'Ranking de Despesas',
                                      child: RankingDespesas(
                                        controller: financeiroController,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                            const SizedBox(height: 24),

                            // ======================================
                            // FLUXO DE CAIXA
                            // ======================================

                            _secao(
                              titulo: 'Fluxo de Caixa',
                              child: SizedBox(
                                height: mobile
                                    ? 280
                                    : compacto
                                        ? 330
                                        : 380,
                                width: double.infinity,
                                child: FluxoCaixa(
                                  controller: financeiroController,
                                ),
                              ),
                            ),

                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  // ==========================================================
  // CARDS DE RESUMO
  // ==========================================================

  Widget _construirCardsResumo({
    required double largura,
    required bool compacto,
  }) {
    final cards = [
      CardResumo(
        titulo: 'Receitas',
        valor:
            '+ R\$ ${financeiroController.totalReceitas.toStringAsFixed(2)}',
        cor: AppCores.receita,
      ),
      CardResumo(
        titulo: 'Despesas aprovadas',
        valor:
            '- R\$ ${financeiroController.totalDespesas.toStringAsFixed(2)}',
        cor: AppCores.despesa,
      ),
      CardResumo(
        titulo: 'Aguardando aprovação',
        valor:
            'R\$ ${financeiroController.totalGastosPendentes.toStringAsFixed(2)}',
        cor: AppCores.despesa,
      ),
    ];

    if (!compacto) {
      return Row(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i != cards.length - 1)
              const SizedBox(width: 18),
          ],
        ],
      );
    }

    final bool umaColuna = largura < 430;
    const double espacamento = 12;

    final double larguraCard = umaColuna
        ? largura
        : (largura - espacamento) / 2;

    return Wrap(
      spacing: espacamento,
      runSpacing: 12,
      children: [
        for (final card in cards)
          SizedBox(
            width: larguraCard,
            child: card,
          ),
      ],
    );
  }

  // ==========================================================
  // SELETOR DE MÊS
  // ==========================================================

  Widget _construirSeletorPeriodo({
    required bool mobile,
  }) {
    final periodo = Text(
      periodoSelecionado,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: AppCores.textoBranco,
        fontSize: mobile ? 15 : 17,
        fontWeight: FontWeight.bold,
      ),
    );

    final navegacao = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: carregando ? null : _mesAnterior,
          icon: const Icon(
            Icons.chevron_left_rounded,
            color: AppCores.textoBranco,
            size: 30,
          ),
        ),

        ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: 120,
            maxWidth: 155,
          ),
          child: Center(
            child: periodo,
          ),
        ),

        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: carregando ? null : _proximoMes,
          icon: const Icon(
            Icons.chevron_right_rounded,
            color: AppCores.textoBranco,
            size: 30,
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 14 : 20,
        vertical: mobile ? 14 : 16,
      ),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(
          mobile ? 18 : 20,
        ),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: mobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Text(
                  'PERÍODO FINANCEIRO',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),

                const SizedBox(height: 8),

                navegacao,
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Período financeiro',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                navegacao,
              ],
            ),
    );
  }

  // ==========================================================
  // CONTAINER PADRÃO DAS SEÇÕES
  // ==========================================================

  Widget _secao({
    required String titulo,
    required Widget child,
  }) {
    final largura = MediaQuery.sizeOf(context).width;
    final bool mobile = largura < 600;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(
        mobile ? 16 : 24,
      ),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(
          mobile ? 20 : 28,
        ),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: mobile ? 14 : 30,
            offset: Offset(
              0,
              mobile ? 6 : 15,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              color: AppCores.textoBranco,
              fontSize: mobile ? 18 : 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
            ),
          ),

          SizedBox(
            height: mobile ? 16 : 24,
          ),

          child,
        ],
      ),
    );
  }
}
