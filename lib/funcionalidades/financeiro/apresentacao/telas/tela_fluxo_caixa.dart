import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/fluxo_caixa_dados.dart';
import '../../contas_recorrentes/dados/repositorios/contas_recorrentes_repository.dart';
import '../../widgets/fluxo_caixa_graficos.dart';

/// Aba completa de Fluxo de Caixa da Central Financeira.
class TelaFluxoCaixa extends StatefulWidget {
  /// Período que abre selecionado (o card do dashboard usa 6 meses).
  final PeriodoFluxo periodoInicial;

  const TelaFluxoCaixa({
    super.key,
    this.periodoInicial = PeriodoFluxo.seisMeses,
  });

  @override
  State<TelaFluxoCaixa> createState() => _TelaFluxoCaixaState();
}

class _TelaFluxoCaixaState extends State<TelaFluxoCaixa> {
  late PeriodoFluxo _periodo;
  int _deslocamento = 0; // só para o período "Mês"

  ResumoFluxo? _resumo;
  List<Map<String, dynamic>> _contasAPagar = [];

  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();

    _periodo = widget.periodoInicial;

    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final resumo = await FluxoCaixaDados.carregar(
        _periodo,
        deslocamento: _deslocamento,
      );

      List<Map<String, dynamic>> contas = [];

      // Previsão só faz sentido olhando o período atual.
      if (_deslocamento == 0) {
        try {
          contas = await ContasRecorrentesRepository().listarProximasContas(
            dias: 30,
            limite: 50,
          );
        } catch (e) {
          debugPrint('Erro ao carregar contas a pagar: $e');
        }
      }

      if (!mounted) return;

      setState(() {
        _resumo = resumo;
        _contasAPagar = contas;
        _carregando = false;
      });
    } catch (e) {
      debugPrint('Erro ao carregar fluxo de caixa: $e');

      if (!mounted) return;

      setState(() {
        _erro = 'Não foi possível carregar o fluxo de caixa.';
        _carregando = false;
      });
    }
  }

  void _trocarPeriodo(PeriodoFluxo p) {
    if (p == _periodo || _carregando) return;

    setState(() {
      _periodo = p;
      _deslocamento = 0;
    });

    _carregar();
  }

  void _mudarMes(int delta) {
    if (_carregando) return;
    if (_deslocamento + delta > 0) return;

    setState(() => _deslocamento += delta);

    _carregar();
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final mobile = largura < 600;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: mobile ? 58 : 70,
        title: Text(
          'Fluxo de Caixa',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
            fontSize: mobile ? 20 : 26,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : _carregar,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppCores.textoSecundario,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppCores.gradienteFundo),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;

              final pad = w < 380
                  ? 12.0
                  : w < 600
                      ? 16.0
                      : w < 1000
                          ? 22.0
                          : 24.0;

              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(pad, 12, pad, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _seletorPeriodo(mobile),

                        const SizedBox(height: 16),

                        if (_carregando) ...[
                          const LinearProgressIndicator(minHeight: 3),
                          const SizedBox(height: 16),
                        ],

                        if (_erro != null)
                          _blocoErro()
                        else if (_resumo != null)
                          ..._conteudo(_resumo!, w, mobile),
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
  }

  // ==========================================================
  // SELETOR DE PERÍODO
  // ==========================================================

  Widget _seletorPeriodo(bool mobile) {
    final inicio = FluxoCaixaDados.inicioDe(
      _periodo,
      deslocamento: _deslocamento,
    );

    final fim = FluxoCaixaDados.fimDe(
      _periodo,
      deslocamento: _deslocamento,
    );

    final ultimoMes = DateTime(fim.year, fim.month - 1, 1);

    final textoPeriodo = _periodo == PeriodoFluxo.mes
        ? '${FluxoCaixaDados.nomeMes(inicio.month)} de ${inicio.year}'
        : '${FluxoCaixaDados.nomeMes(inicio.month)}/${inicio.year}'
            '  até  ${FluxoCaixaDados.nomeMes(ultimoMes.month)}/${ultimoMes.year}';

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final p in PeriodoFluxo.values)
                GestureDetector(
                  onTap: () => _trocarPeriodo(p),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: EdgeInsets.symmetric(
                      horizontal: mobile ? 10 : 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: p == _periodo
                          ? AppCores.primaria
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      p.rotulo,
                      style: TextStyle(
                        color: p == _periodo
                            ? Colors.white
                            : AppCores.textoSecundario,
                        fontWeight: FontWeight.w600,
                        fontSize: mobile ? 12 : 13.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        if (_periodo == PeriodoFluxo.mes)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Mês anterior',
                onPressed: () => _mudarMes(-1),
                icon: const Icon(
                  Icons.chevron_left_rounded,
                  color: AppCores.textoBranco,
                ),
              ),
              IconButton(
                tooltip: 'Próximo mês',
                onPressed: _deslocamento >= 0 ? null : () => _mudarMes(1),
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: _deslocamento >= 0
                      ? AppCores.textoCinza
                      : AppCores.textoBranco,
                ),
              ),
            ],
          ),

        Text(
          textoPeriodo,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _blocoErro() {
    return _secao(
      titulo: 'Ops!',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _erro ?? '',
            style: const TextStyle(color: AppCores.textoSecundario),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _carregar,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar de novo'),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CONTEÚDO
  // ==========================================================

  List<Widget> _conteudo(ResumoFluxo r, double largura, bool mobile) {
    final largo = largura >= 1000;

    final unidade = r.diario ? 'dia' : 'mês';

    final despesas = _secao(
      titulo: 'Para onde foi o dinheiro',
      subtitulo: 'Maiores saídas por categoria',
      child: _categorias(r.topDespesas, AppCores.despesa, 'Nenhuma saída no período.'),
    );

    final receitas = _secao(
      titulo: 'De onde veio o dinheiro',
      subtitulo: 'Maiores entradas por categoria',
      child: _categorias(r.topReceitas, AppCores.receita, 'Nenhuma entrada no período.'),
    );

    return [
      // ---------- RESUMO EM PALAVRAS ----------
      _faixaResumo(r),

      const SizedBox(height: 18),

      // ---------- INDICADORES ----------
      _grade(
        largura: largura,
        colunasLargo: 4,
        itens: [
          _kpi(
            icone: Icons.south_west_rounded,
            titulo: 'Entradas',
            valor: moedaBR(r.totalEntradas),
            cor: AppCores.receita,
            detalhe: 'Média de ${moedaCurta(r.mediaEntradasPorPonto)} por $unidade',
          ),
          _kpi(
            icone: Icons.north_east_rounded,
            titulo: 'Saídas',
            valor: moedaBR(r.totalSaidas),
            cor: AppCores.despesa,
            detalhe: 'Média de ${moedaCurta(r.mediaSaidasPorPonto)} por $unidade',
          ),
          _kpi(
            icone: Icons.account_balance_wallet_rounded,
            titulo: 'Saldo do período',
            valor: moedaBR(r.saldo),
            cor: r.saldo >= 0 ? AppCores.graficoAzul : AppCores.despesa,
            detalhe: r.saldo >= 0 ? 'Entrou mais do que saiu' : 'Saiu mais do que entrou',
          ),
          _kpi(
            icone: Icons.percent_rounded,
            titulo: 'Margem de lucro',
            valor: '${r.margem.toStringAsFixed(1).replaceAll('.', ',')}%',
            cor: r.margem >= 0 ? AppCores.graficoRoxo : AppCores.despesa,
            detalhe: 'Do que entrou, sobrou essa parte',
          ),
        ],
      ),

      const SizedBox(height: 18),

      // ---------- GRÁFICO PRINCIPAL ----------
      _secao(
        titulo: 'Entradas x Saídas',
        subtitulo: r.diario
            ? 'Dia a dia do mês. Toque nas barras para ver os valores.'
            : 'Mês a mês. Toque nas barras para ver os valores.',
        acao: const LegendaFluxo(),
        child: r.semMovimento
            ? _vazio('Ainda não há lançamentos neste período.')
            : GraficoEntradasSaidas(
                pontos: r.pontos,
                altura: mobile ? 260 : 340,
              ),
      ),

      const SizedBox(height: 18),

      // ---------- SALDO ACUMULADO ----------
      _secao(
        titulo: 'Saldo acumulado',
        subtitulo: 'Quanto você foi guardando (ou perdendo) ao longo do período.',
        child: r.semMovimento
            ? _vazio('Sem movimentação para calcular o saldo.')
            : GraficoSaldoAcumulado(
                pontos: r.pontos,
                altura: mobile ? 220 : 280,
              ),
      ),

      const SizedBox(height: 18),

      // ---------- CATEGORIAS ----------
      if (largo)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: receitas),
            const SizedBox(width: 18),
            Expanded(child: despesas),
          ],
        )
      else ...[
        receitas,
        const SizedBox(height: 18),
        despesas,
      ],

      const SizedBox(height: 18),

      // ---------- PREVISÃO ----------
      if (_deslocamento == 0) ...[
        _previsao(r),
        const SizedBox(height: 18),
      ],

      // ---------- DESTAQUES ----------
      _destaques(r, largura),

      const SizedBox(height: 18),

      // ---------- TABELA ----------
      _secao(
        titulo: r.diario ? 'Detalhamento por dia' : 'Detalhamento por mês',
        subtitulo: r.diario ? 'Só os dias com movimento.' : null,
        child: _tabela(r, mobile),
      ),
    ];
  }

  // ==========================================================
  // FAIXA DE RESUMO
  // ==========================================================

  Widget _faixaResumo(ResumoFluxo r) {
    final positivo = r.saldo >= 0;
    final cor = r.semMovimento
        ? AppCores.graficoAzul
        : positivo
            ? AppCores.receita
            : AppCores.despesa;

    String texto;

    if (r.semMovimento) {
      texto = 'Ainda não há movimentação neste período. '
          'Assim que lançar receitas e despesas, o resumo aparece aqui.';
    } else if (positivo) {
      texto = 'No período, entraram ${moedaBR(r.totalEntradas)} e saíram '
          '${moedaBR(r.totalSaidas)}. Sobraram ${moedaBR(r.saldo)}: '
          'as saídas consumiram ${r.comprometimento.toStringAsFixed(0)}% do que entrou.';
    } else {
      texto = 'Atenção: saiu mais dinheiro do que entrou. Entraram '
          '${moedaBR(r.totalEntradas)} e saíram ${moedaBR(r.totalSaidas)}, '
          'uma diferença de ${moedaBR(r.saldo.abs())} no vermelho.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cor.withOpacity(0.16), cor.withOpacity(0.04)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            r.semMovimento
                ? Icons.info_outline_rounded
                : positivo
                    ? Icons.trending_up_rounded
                    : Icons.warning_amber_rounded,
            color: cor,
            size: 26,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 15,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // INDICADORES
  // ==========================================================

  Widget _grade({
    required double largura,
    required int colunasLargo,
    required List<Widget> itens,
  }) {
    final colunas = largura >= 1000
        ? colunasLargo
        : largura >= 600
            ? 2
            : 1;

    return LayoutBuilder(
      builder: (context, c) {
        const espaco = 14.0;

        final w = (c.maxWidth - espaco * (colunas - 1)) / colunas;

        return Wrap(
          spacing: espaco,
          runSpacing: espaco,
          children: [for (final i in itens) SizedBox(width: w, child: i)],
        );
      },
    );
  }

  Widget _kpi({
    required IconData icone,
    required String titulo,
    required String valor,
    required Color cor,
    String? detalhe,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: cor.withOpacity(0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icone, color: cor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    valor,
                    style: TextStyle(
                      color: cor,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (detalhe != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    detalhe,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CATEGORIAS
  // ==========================================================

  Widget _categorias(List<CategoriaFluxo> lista, Color cor, String vazio) {
    if (lista.isEmpty) return _vazio(vazio);

    return Column(
      children: [
        for (final c in lista)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      moedaBR(c.valor),
                      style: TextStyle(
                        color: cor,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${c.percentual.toStringAsFixed(0)}%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (c.percentual / 100).clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: Colors.white.withOpacity(0.06),
                    valueColor: AlwaysStoppedAnimation<Color>(cor),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ==========================================================
  // PREVISÃO (contas a pagar)
  // ==========================================================

  Widget _previsao(ResumoFluxo r) {
    final totalContas = _contasAPagar.fold<double>(
      0,
      (a, c) => a + ((c['valor'] as num?)?.toDouble() ?? 0),
    );

    final vencidas = _contasAPagar.where((c) => c['atrasada'] == true).length;

    // Saldo acumulado do período até hoje menos o que vence nos próximos 30 dias.
    final projetado = r.saldo - totalContas;

    return _secao(
      titulo: 'Previsão dos próximos 30 dias',
      subtitulo: 'Calculada com as suas contas recorrentes ainda não pagas.',
      child: _contasAPagar.isEmpty
          ? _vazio('Nenhuma conta a pagar nos próximos 30 dias.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _grade(
                  largura: MediaQuery.sizeOf(context).width,
                  colunasLargo: 3,
                  itens: [
                    _kpi(
                      icone: Icons.event_note_rounded,
                      titulo: 'Contas a pagar',
                      valor: moedaBR(totalContas),
                      cor: AppCores.alerta,
                      detalhe: vencidas > 0
                          ? '${_contasAPagar.length} contas, $vencidas vencida(s)'
                          : '${_contasAPagar.length} conta(s) a vencer',
                    ),
                    _kpi(
                      icone: Icons.savings_rounded,
                      titulo: 'Saldo atual do período',
                      valor: moedaBR(r.saldo),
                      cor: r.saldo >= 0 ? AppCores.graficoAzul : AppCores.despesa,
                    ),
                    _kpi(
                      icone: Icons.insights_rounded,
                      titulo: 'Saldo após pagar as contas',
                      valor: moedaBR(projetado),
                      cor: projetado >= 0 ? AppCores.receita : AppCores.despesa,
                      detalhe: projetado >= 0
                          ? 'Dá para pagar tudo com folga'
                          : 'Atenção: faltará dinheiro',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final c in _contasAPagar.take(6))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          c['atrasada'] == true
                              ? Icons.error_outline_rounded
                              : Icons.schedule_rounded,
                          size: 18,
                          color: c['atrasada'] == true
                              ? AppCores.despesa
                              : AppCores.textoSecundario,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${c['descricao']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppCores.textoBranco,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          c['atrasada'] == true
                              ? 'venceu ${c['data']}'
                              : '${c['data']}',
                          style: TextStyle(
                            color: c['atrasada'] == true
                                ? AppCores.despesa
                                : AppCores.textoSecundario,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          moedaBR((c['valor'] as num).toDouble()),
                          style: const TextStyle(
                            color: AppCores.alerta,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  // ==========================================================
  // DESTAQUES
  // ==========================================================

  Widget _destaques(ResumoFluxo r, double largura) {
    final melhor = r.melhorPonto;
    final pior = r.piorPonto;

    final itens = <Widget>[
      if (melhor != null)
        _kpi(
          icone: Icons.emoji_events_rounded,
          titulo: r.diario ? 'Melhor dia' : 'Melhor mês',
          valor: moedaBR(melhor.saldo),
          cor: AppCores.receita,
          detalhe: melhor.rotuloLongo,
        ),
      if (pior != null && pior != melhor)
        _kpi(
          icone: Icons.trending_down_rounded,
          titulo: r.diario ? 'Pior dia' : 'Pior mês',
          valor: moedaBR(pior.saldo),
          cor: pior.saldo < 0 ? AppCores.despesa : AppCores.alerta,
          detalhe: pior.rotuloLongo,
        ),
      if (r.maiorReceita != null)
        _kpi(
          icone: Icons.add_circle_outline_rounded,
          titulo: 'Maior entrada',
          valor: moedaBR(r.maiorReceita!.valor),
          cor: AppCores.receita,
          detalhe: r.maiorReceita!.descricao,
        ),
      if (r.maiorDespesa != null)
        _kpi(
          icone: Icons.remove_circle_outline_rounded,
          titulo: 'Maior saída',
          valor: moedaBR(r.maiorDespesa!.valor),
          cor: AppCores.despesa,
          detalhe: r.maiorDespesa!.descricao,
        ),
      _kpi(
        icone: Icons.receipt_long_rounded,
        titulo: 'Lançamentos no período',
        valor: '${r.quantidade}',
        cor: AppCores.graficoAzul,
      ),
      if (r.gastosPendentes > 0)
        _kpi(
          icone: Icons.hourglass_bottom_rounded,
          titulo: 'Gastos aguardando aprovação',
          valor: moedaBR(r.gastosPendentes),
          cor: AppCores.alerta,
          detalhe: 'Ainda não entram nas saídas acima',
        ),
    ];

    return _secao(
      titulo: 'Destaques do período',
      child: _grade(largura: largura, colunasLargo: 3, itens: itens),
    );
  }

  // ==========================================================
  // TABELA
  // ==========================================================

  Widget _tabela(ResumoFluxo r, bool mobile) {
    final linhas = r.diario
        ? r.pontos.where((p) => p.entradas != 0 || p.saidas != 0).toList()
        : r.pontos;

    if (linhas.isEmpty) return _vazio('Nenhum movimento no período.');

    Widget celula(String t, {int flex = 2, Color? cor, bool negrito = false, TextAlign alinhar = TextAlign.right}) {
      return Expanded(
        flex: flex,
        child: Text(
          t,
          textAlign: alinhar,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: cor ?? AppCores.textoBranco,
            fontSize: mobile ? 11.5 : 13.5,
            fontWeight: negrito ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      );
    }

    final cabecalho = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          celula(r.diario ? 'Dia' : 'Mês', flex: 3, cor: AppCores.textoSecundario, alinhar: TextAlign.left),
          celula('Entradas', cor: AppCores.textoSecundario),
          celula('Saídas', cor: AppCores.textoSecundario),
          celula('Saldo', cor: AppCores.textoSecundario),
          if (!mobile) celula('Acumulado', cor: AppCores.textoSecundario),
        ],
      ),
    );

    return Column(
      children: [
        cabecalho,
        Divider(color: Colors.white.withOpacity(0.08), height: 1),
        for (final p in linhas)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Colors.white.withOpacity(0.05)),
              ),
            ),
            child: Row(
              children: [
                celula(
                  mobile && !r.diario ? p.rotulo : p.rotuloLongo,
                  flex: 3,
                  alinhar: TextAlign.left,
                  negrito: true,
                ),
                celula(moedaBR(p.entradas), cor: AppCores.receita),
                celula(moedaBR(p.saidas), cor: AppCores.despesa),
                celula(
                  moedaBR(p.saldo),
                  cor: p.saldo >= 0 ? AppCores.receita : AppCores.despesa,
                  negrito: true,
                ),
                if (!mobile)
                  celula(
                    moedaBR(p.acumulado),
                    cor: p.acumulado >= 0
                        ? AppCores.graficoAzul
                        : AppCores.despesa,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            celula('Total', flex: 3, alinhar: TextAlign.left, negrito: true),
            celula(moedaBR(r.totalEntradas), cor: AppCores.receita, negrito: true),
            celula(moedaBR(r.totalSaidas), cor: AppCores.despesa, negrito: true),
            celula(
              moedaBR(r.saldo),
              cor: r.saldo >= 0 ? AppCores.receita : AppCores.despesa,
              negrito: true,
            ),
            if (!mobile) celula(''),
          ],
        ),
      ],
    );
  }

  // ==========================================================
  // BLOCOS BASE
  // ==========================================================

  Widget _vazio(String texto) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Text(
          texto,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppCores.textoSecundario),
        ),
      ),
    );
  }

  Widget _secao({
    required String titulo,
    String? subtitulo,
    Widget? acao,
    required Widget child,
  }) {
    final mobile = MediaQuery.sizeOf(context).width < 600;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(mobile ? 16 : 24),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(mobile ? 20 : 28),
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: mobile ? 14 : 30,
            offset: Offset(0, mobile ? 6 : 15),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            spacing: 12,
            children: [
              Text(
                titulo,
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: mobile ? 18 : 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (acao != null) acao,
            ],
          ),
          if (subtitulo != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitulo,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 13,
              ),
            ),
          ],
          SizedBox(height: mobile ? 16 : 22),
          child,
        ],
      ),
    );
  }
}
