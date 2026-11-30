import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/receitas_controller.dart';
import '../../aplicacao/metas_receitas_controller.dart';
import '../../dominio/modelos/resumo_receitas_model.dart';
import '../widgets/grafico_comparativo_receitas.dart';
import '../widgets/painel_metas_receitas.dart';
import '../widgets/painel_desempenho_tecnicos.dart';

class TelaReceitas extends StatefulWidget {
  const TelaReceitas({super.key});

  @override
  State<TelaReceitas> createState() => _TelaReceitasState();
}

class _TelaReceitasState extends State<TelaReceitas> {
  late final ReceitasController controller;
  late final MetasReceitasController metasController;

  static const List<String> _meses = [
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

  @override
  void initState() {
    super.initState();

    controller = ReceitasController();
    metasController = MetasReceitasController();

    _carregarDados();
  }

  @override
  void dispose() {
    controller.dispose();
    metasController.dispose();
    super.dispose();
  }

  // ==========================================================
  // CARREGAR RECEITAS
  // ==========================================================

  Future<void> _carregarDados() async {
    await controller.carregarReceitas();

    if (!mounted) return;

    _atualizarIndicadoresMetas();

    await metasController.carregarMetas();
  }

  // ==========================================================
  // ATUALIZAR INDICADORES DAS METAS
  // ==========================================================

  void _atualizarIndicadoresMetas() {
    final resumo = controller.resumo;

    metasController.atualizarIndicadores(
      faturamentoMensal: resumo.valorServicosConcluidosMesAtual,
      recebimentosMensais: resumo.valorRecebidoOSMesAtual,
      faturamentoAnual: controller.faturamentoAnoAtual,
      recebimentosAnuais: controller.recebimentosAnoAtual,
      referencia: controller.dataReferencia,
      periodicidade: controller.periodicidade,
    );
  }

  // ==========================================================
  // SELECIONAR PERIODICIDADE
  // ==========================================================

  void _alterarPeriodicidade(String periodicidade) {
    final referencia = controller.dataReferencia;

    controller.selecionarPeriodo(
      novaPeriodicidade: periodicidade,
      novaReferencia: referencia,
    );

    _atualizarIndicadoresMetas();
  }

  // ==========================================================
  // SELECIONAR MÊS
  // ==========================================================

  void _alterarMes(int mes) {
    final referencia = controller.dataReferencia;

    controller.selecionarPeriodo(
      novaPeriodicidade: 'mensal',
      novaReferencia: DateTime(referencia.year, mes, 1),
    );

    _atualizarIndicadoresMetas();
  }

  // ==========================================================
  // SELECIONAR ANO
  // ==========================================================

  void _alterarAno(int ano) {
    final referencia = controller.dataReferencia;

    controller.selecionarPeriodo(
      novaPeriodicidade: controller.periodicidade,
      novaReferencia: DateTime(ano, referencia.month, 1),
    );

    _atualizarIndicadoresMetas();
  }

  // ==========================================================
  // DESCRIÇÃO DO PERÍODO
  // ==========================================================

  String get _descricaoPeriodo {
    final referencia = controller.dataReferencia;

    if (controller.periodicidade == 'anual') {
      return 'Ano ${referencia.year}';
    }

    return '${_meses[referencia.month - 1]} ${referencia.year}';
  }

  String get _descricaoPeriodoAnterior {
    final referencia = controller.dataReferencia;

    if (controller.periodicidade == 'anual') {
      return 'Ano ${referencia.year - 1}';
    }

    final anterior = DateTime(referencia.year, referencia.month - 1, 1);

    return '${_meses[anterior.month - 1]} ${anterior.year}';
  }

  String get _descricaoTipoPeriodo {
    return controller.periodicidade == 'anual'
        ? 'Comparativo anual'
        : 'Comparativo mensal';
  }

  // ==========================================================
  // FORMATAR MOEDA
  // ==========================================================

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

  // ==========================================================
  // FORMATAR PERCENTUAL
  // ==========================================================

  String _percentual(double? valor) {
    if (valor == null) {
      return 'Sem base de comparação';
    }

    final sinal = valor > 0 ? '+' : '';
    final formatado = valor.toStringAsFixed(1).replaceAll('.', ',');

    return '$sinal$formatado%';
  }

  Color _corVariacao(double? valor) {
    if (valor == null || valor == 0) {
      return AppCores.textoCinza;
    }

    return valor > 0 ? AppCores.receita : AppCores.despesa;
  }

  IconData _iconeVariacao(double? valor) {
    if (valor == null || valor == 0) {
      return Icons.remove_rounded;
    }

    return valor > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded;
  }

  // ==========================================================
  // TELA PRINCIPAL
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final mobile = largura < 600;
    final compacto = largura < 1000;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final resumo = controller.resumo;

        return Container(
          decoration: const BoxDecoration(gradient: AppCores.gradienteFundo),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(mobile ? 16 : 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1500),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _cabecalho(mobile),

                      const SizedBox(height: 12),

                      Text(
                        'Acompanhe o desempenho das suas receitas, '
                        'serviços concluídos e valores recebidos.',
                        style: TextStyle(
                          color: AppCores.textoCinza,
                          fontSize: mobile ? 13 : 15,
                        ),
                      ),

                      const SizedBox(height: 22),

                      _seletorPeriodo(mobile),

                      const SizedBox(height: 20),

                      if (controller.carregando)
                        const LinearProgressIndicator(minHeight: 3),

                      if (controller.erro != null) ...[
                        const SizedBox(height: 16),
                        _avisoErro(controller.erro!),
                      ],

                      const SizedBox(height: 20),

                      // VISÃO GERAL
                      _tituloSecao('Visão geral'),

                      const SizedBox(height: 6),

                      _textoPeriodo(),

                      const SizedBox(height: 16),

                      _construirCards(
                        resumo,
                        compacto: compacto,
                        largura: largura,
                      ),

                      const SizedBox(height: 30),

                      // COMPARATIVO
                      _tituloSecao(_descricaoTipoPeriodo),

                      const SizedBox(height: 6),

                      Text(
                        'Comparativo entre $_descricaoPeriodo '
                        'e $_descricaoPeriodoAnterior.',
                        style: const TextStyle(
                          color: AppCores.textoCinza,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 16),

                      _construirComparativos(resumo, compacto: compacto),

                      const SizedBox(height: 18),

                      GraficoComparativoReceitas(
                        faturamentoAtual:
                            resumo.valorServicosConcluidosMesAtual,
                        faturamentoAnterior:
                            resumo.valorServicosConcluidosMesAnterior,
                        recebimentosAtual: resumo.valorRecebidoOSMesAtual,
                        recebimentosAnterior: resumo.valorRecebidoOSMesAnterior,
                        mesAtual: _descricaoPeriodo,
                        mesAnterior: _descricaoPeriodoAnterior,
                      ),

                      const SizedBox(height: 30),

                      // METAS
                      _tituloSecao('Metas e crescimento'),

                      const SizedBox(height: 6),

                      Text(
                        'Acompanhe as metas de '
                        '${controller.periodicidade == 'anual' ? 'crescimento anual' : 'crescimento mensal'} '
                        'de faturamento e recebimentos.',
                        style: const TextStyle(
                          color: AppCores.textoCinza,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 16),

                      PainelMetasReceitas(controller: metasController),

                      const SizedBox(height: 30),

                      // RESUMO DO PERÍODO
                      _tituloSecao('Desempenho no período'),

                      const SizedBox(height: 6),

                      _textoPeriodo(),

                      const SizedBox(height: 16),

                      if (compacto)
                        Column(
                          children: [
                            _cardDetalhe(
                              titulo: 'Serviços concluídos',
                              descricao:
                                  'Faturamento de OS no período selecionado',
                              valor: _moeda(resumo.valorServicosConcluidos),
                              quantidade: '${resumo.quantidadeOSConcluidas} OS',
                              icone: Icons.build_circle_outlined,
                              cor: AppCores.primaria,
                            ),
                            const SizedBox(height: 14),
                            _cardDetalhe(
                              titulo: 'Recebimentos de OS',
                              descricao:
                                  'OS com data de recebimento no período',
                              valor: _moeda(resumo.valorRecebidoOS),
                              quantidade: '${resumo.quantidadeOSRecebidas} OS',
                              icone: Icons.account_balance_wallet_outlined,
                              cor: AppCores.receita,
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: _cardDetalhe(
                                titulo: 'Serviços concluídos',
                                descricao:
                                    'Faturamento de OS no período selecionado',
                                valor: _moeda(resumo.valorServicosConcluidos),
                                quantidade:
                                    '${resumo.quantidadeOSConcluidas} OS',
                                icone: Icons.build_circle_outlined,
                                cor: AppCores.primaria,
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: _cardDetalhe(
                                titulo: 'Recebimentos de OS',
                                descricao:
                                    'OS com data de recebimento no período',
                                valor: _moeda(resumo.valorRecebidoOS),
                                quantidade:
                                    '${resumo.quantidadeOSRecebidas} OS',
                                icone: Icons.account_balance_wallet_outlined,
                                cor: AppCores.receita,
                              ),
                            ),
                          ],
                        ),

                      const SizedBox(height: 30),

                      // DESEMPENHO POR TÉCNICO
                      _tituloSecao('Desempenho por técnico'),

                      const SizedBox(height: 6),

                      Text(
                        'Composição do faturamento, recebimentos '
                        'e quilometragem de cada técnico no período.',
                        style: const TextStyle(
                          color: AppCores.textoCinza,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 16),

                      // FILTRO DE TÉCNICO
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: AppCores.gradienteCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppCores.bordaEscura),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Selecionar técnico',
                              style: TextStyle(
                                color: AppCores.textoBranco,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String?>(
                              value: controller.tecnicoSelecionadoId,
                              isExpanded: true,
                              dropdownColor: AppCores.fundoEscuro,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: AppCores.fundoEscuro,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: AppCores.bordaEscura,
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: AppCores.bordaEscura,
                                  ),
                                ),
                              ),
                              style: const TextStyle(
                                color: AppCores.textoBranco,
                                fontSize: 13,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Todos os técnicos'),
                                ),
                                ...controller.desempenhoPorTecnico.map((
                                  tecnico,
                                ) {
                                  return DropdownMenuItem<String?>(
                                    value: tecnico.tecnicoId,
                                    child: Text(tecnico.nomeTecnico),
                                  );
                                }),
                              ],
                              onChanged: controller.selecionarTecnico,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      PainelDesempenhoTecnicos(
                        tecnicos: controller.desempenhoPorTecnicoFiltrado,
                        formatarMoeda: _moeda,
                      ),

                      const SizedBox(height: 30),

                      // RECEITAS MANUAIS
                      _tituloSecao('Receitas manuais'),

                      const SizedBox(height: 6),

                      _textoPeriodo(),

                      const SizedBox(height: 16),

                      _cardReceitasManuais(resumo),

                      const SizedBox(height: 24),

                      _avisoPeriodo(),

                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ==========================================================
  // SELETOR GLOBAL DE PERÍODO
  // ==========================================================

  Widget _seletorPeriodo(bool mobile) {
    final referencia = controller.dataReferencia;
    final anoAtual = DateTime.now().year;

    final anos = List<int>.generate(
      anoAtual + 3 - 2019,
      (index) => 2019 + index,
    );

    if (!anos.contains(referencia.year)) {
      anos.add(referencia.year);
      anos.sort();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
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
              const Icon(
                Icons.calendar_month_rounded,
                color: AppCores.primaria,
                size: 22,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Filtrar período',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                _descricaoPeriodo,
                style: const TextStyle(
                  color: AppCores.primaria,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _botaoPeriodicidade(
                titulo: 'Mensal',
                selecionado: controller.periodicidade == 'mensal',
                onTap: () => _alterarPeriodicidade('mensal'),
              ),
              _botaoPeriodicidade(
                titulo: 'Anual',
                selecionado: controller.periodicidade == 'anual',
                onTap: () => _alterarPeriodicidade('anual'),
              ),
            ],
          ),

          const SizedBox(height: 16),

          if (controller.periodicidade == 'mensal')
            if (mobile)
              Column(
                children: [
                  _campoSelecao(
                    titulo: 'Mês',
                    valor: referencia.month,
                    itens: List.generate(12, (index) => index + 1),
                    descricao: (valor) => _meses[valor - 1],
                    aoAlterar: _alterarMes,
                  ),
                  const SizedBox(height: 12),
                  _campoSelecao(
                    titulo: 'Ano',
                    valor: referencia.year,
                    itens: anos,
                    descricao: (valor) => valor.toString(),
                    aoAlterar: _alterarAno,
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: _campoSelecao(
                      titulo: 'Mês',
                      valor: referencia.month,
                      itens: List.generate(12, (index) => index + 1),
                      descricao: (valor) => _meses[valor - 1],
                      aoAlterar: _alterarMes,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _campoSelecao(
                      titulo: 'Ano',
                      valor: referencia.year,
                      itens: anos,
                      descricao: (valor) => valor.toString(),
                      aoAlterar: _alterarAno,
                    ),
                  ),
                ],
              )
          else
            SizedBox(
              width: mobile ? double.infinity : 260,
              child: _campoSelecao(
                titulo: 'Ano',
                valor: referencia.year,
                itens: anos,
                descricao: (valor) => valor.toString(),
                aoAlterar: _alterarAno,
              ),
            ),
        ],
      ),
    );
  }

  // ==========================================================
  // BOTÃO DE PERIODICIDADE
  // ==========================================================

  Widget _botaoPeriodicidade({
    required String titulo,
    required bool selecionado,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        decoration: BoxDecoration(
          color: selecionado
              ? AppCores.primaria.withOpacity(0.15)
              : AppCores.fundo,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selecionado ? AppCores.primaria : AppCores.bordaEscura,
          ),
        ),
        child: Text(
          titulo,
          style: TextStyle(
            color: selecionado ? AppCores.primaria : AppCores.textoCinza,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // CAMPO DE SELEÇÃO
  // ==========================================================

  Widget _campoSelecao({
    required String titulo,
    required int valor,
    required List<int> itens,
    required String Function(int) descricao,
    required ValueChanged<int> aoAlterar,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoCinza,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppCores.fundoEscuro,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: itens.contains(valor) ? valor : null,
              isExpanded: true,
              dropdownColor: AppCores.fundoEscuro,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppCores.primaria,
              ),
              style: const TextStyle(color: AppCores.textoBranco, fontSize: 14),
              items: itens.map((item) {
                return DropdownMenuItem<int>(
                  value: item,
                  child: Text(descricao(item)),
                );
              }).toList(),
              onChanged: (novoValor) {
                if (novoValor != null) {
                  aoAlterar(novoValor);
                }
              },
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // TEXTO DO PERÍODO
  // ==========================================================

  Widget _textoPeriodo() {
    return Text(
      'Dados referentes a $_descricaoPeriodo.',
      style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
    );
  }

  // ==========================================================
  // CABEÇALHO
  // ==========================================================

  Widget _cabecalho(bool mobile) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Inteligência de Receita',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: mobile ? 22 : 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Gestão e análise de desempenho',
                style: TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: mobile ? 12 : 14,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Atualizar receitas',
          onPressed: controller.carregando ? null : () => _carregarDados(),
          icon: const Icon(
            Icons.refresh_rounded,
            color: AppCores.textoBranco,
            size: 26,
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // TÍTULO DE SEÇÃO
  // ==========================================================

  Widget _tituloSecao(String titulo) {
    return Text(
      titulo,
      style: const TextStyle(
        color: AppCores.textoBranco,
        fontSize: 19,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  // ==========================================================
  // CARDS DA VISÃO GERAL
  // ==========================================================

  Widget _construirCards(
    ResumoReceitasModel resumo, {
    required bool compacto,
    required double largura,
  }) {
    final cards = [
      _cardIndicador(
        titulo: 'Serviços concluídos',
        valor: _moeda(resumo.valorServicosConcluidos),
        detalhe: '${resumo.quantidadeOSConcluidas} ordens concluídas',
        icone: Icons.handyman_outlined,
        cor: AppCores.primaria,
      ),
      _cardIndicador(
        titulo: 'Total recebido',
        valor: _moeda(resumo.totalRecebido),
        detalhe: 'OS e receitas manuais recebidas',
        icone: Icons.payments_outlined,
        cor: AppCores.receita,
      ),
      _cardIndicador(
        titulo: 'Receitas manuais',
        valor: _moeda(resumo.valorReceitasManuais),
        detalhe: '${resumo.quantidadeReceitasManuais} lançamentos',
        icone: Icons.add_card_rounded,
        cor: AppCores.graficoAzul,
      ),
      _cardIndicador(
        titulo: 'Receitas pendentes',
        valor: _moeda(resumo.valorReceitasManuaisPendentes),
        detalhe: 'Aguardando recebimento',
        icone: Icons.pending_actions_rounded,
        cor: AppCores.despesa,
      ),
    ];

    if (!compacto) {
      return Row(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i != cards.length - 1) const SizedBox(width: 14),
          ],
        ],
      );
    }

    final umaColuna = largura < 430;
    final larguraCard = umaColuna ? largura - 32 : (largura - 60) / 2;

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final card in cards) SizedBox(width: larguraCard, child: card),
      ],
    );
  }

  // ==========================================================
  // CONSTRUIR COMPARATIVOS
  // ==========================================================

  Widget _construirComparativos(
    ResumoReceitasModel resumo, {
    required bool compacto,
  }) {
    final cardFaturamento = _cardComparativo(
      titulo: 'Faturamento',
      descricao: 'OS concluídas no período',
      valorAtual: resumo.valorServicosConcluidosMesAtual,
      valorAnterior: resumo.valorServicosConcluidosMesAnterior,
      quantidade: resumo.quantidadeOSConcluidasMesAtual,
      variacao: resumo.variacaoFaturamentoPercentual,
      icone: Icons.trending_up_rounded,
      cor: AppCores.primaria,
    );

    final cardRecebimentos = _cardComparativo(
      titulo: 'Recebimentos',
      descricao: 'Valores recebidos de OS no período',
      valorAtual: resumo.valorRecebidoOSMesAtual,
      valorAnterior: resumo.valorRecebidoOSMesAnterior,
      quantidade: resumo.quantidadeOSRecebidasMesAtual,
      variacao: resumo.variacaoRecebimentosPercentual,
      icone: Icons.account_balance_wallet_outlined,
      cor: AppCores.receita,
    );

    if (!compacto) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: cardFaturamento),
          const SizedBox(width: 18),
          Expanded(child: cardRecebimentos),
        ],
      );
    }

    return Column(
      children: [cardFaturamento, const SizedBox(height: 14), cardRecebimentos],
    );
  }

  // ==========================================================
  // CARD COMPARATIVO
  // ==========================================================

  Widget _cardComparativo({
    required String titulo,
    required String descricao,
    required double valorAtual,
    required double valorAnterior,
    required int quantidade,
    required double? variacao,
    required IconData icone,
    required Color cor,
  }) {
    final corVariacao = _corVariacao(variacao);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: cor, size: 25),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            descricao,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
          ),

          const SizedBox(height: 22),

          Text(
            _descricaoPeriodo.toUpperCase(),
            style: const TextStyle(
              color: AppCores.textoCinza,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),

          const SizedBox(height: 6),

          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _moeda(valorAtual),
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 27,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            '$quantidade OS no período',
            style: TextStyle(
              color: cor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 20),

          Container(height: 1, color: AppCores.bordaEscura),

          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _descricaoPeriodoAnterior,
                      style: const TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _moeda(valorAnterior),
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: corVariacao.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: corVariacao.withOpacity(0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _iconeVariacao(variacao),
                      color: corVariacao,
                      size: 17,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _percentual(variacao),
                      style: TextStyle(
                        color: corVariacao,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CARD INDICADOR
  // ==========================================================

  Widget _cardIndicador({
    required String titulo,
    required String valor,
    required String detalhe,
    required IconData icone,
    required Color cor,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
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
              Icon(icone, color: cor, size: 23),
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
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 23,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          const SizedBox(height: 8),

          Text(
            detalhe,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CARD DE DETALHAMENTO
  // ==========================================================

  Widget _cardDetalhe({
    required String titulo,
    required String descricao,
    required String valor,
    required String quantidade,
    required IconData icone,
    required Color cor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: cor, size: 25),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Text(
            descricao,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
          ),

          const SizedBox(height: 16),

          Text(
            valor,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            quantidade,
            style: TextStyle(
              color: cor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // RECEITAS MANUAIS
  // ==========================================================

  Widget _cardReceitasManuais(ResumoReceitasModel resumo) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        children: [
          _linhaValor(
            'Receitas registradas',
            _moeda(resumo.valorReceitasManuais),
            AppCores.textoBranco,
          ),

          const SizedBox(height: 18),

          _linhaValor(
            'Já recebidas',
            _moeda(resumo.valorReceitasManuaisRecebidas),
            AppCores.receita,
          ),

          const SizedBox(height: 18),

          _linhaValor(
            'Pendentes',
            _moeda(resumo.valorReceitasManuaisPendentes),
            AppCores.despesa,
          ),

          const SizedBox(height: 18),

          _linhaValor(
            'Canceladas',
            _moeda(resumo.valorReceitasManuaisCanceladas),
            AppCores.textoCinza,
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // LINHA DE VALORES
  // ==========================================================

  Widget _linhaValor(String titulo, String valor, Color cor) {
    return Row(
      children: [
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
          ),
        ),
        Text(
          valor,
          style: TextStyle(
            color: cor,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // AVISO DE ERRO
  // ==========================================================

  Widget _avisoErro(String erro) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.despesa.withOpacity(0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.despesa.withOpacity(0.35)),
      ),
      child: Text(
        'Não foi possível carregar as receitas: $erro',
        style: const TextStyle(color: AppCores.textoBranco),
      ),
    );
  }

  // ==========================================================
  // AVISO SOBRE OS DADOS
  // ==========================================================

  Widget _avisoPeriodo() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.primaria.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.primaria.withOpacity(0.25)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: AppCores.primaria),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'O faturamento considera a data real de conclusão das '
              'ordens de serviço. Os recebimentos de OS consideram a '
              'data de recebimento registrada. As receitas manuais '
              'consideram a data do lançamento. Ordens sem data de '
              'conclusão não entram nos comparativos por período.',
              style: TextStyle(
                color: AppCores.textoCinza,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
