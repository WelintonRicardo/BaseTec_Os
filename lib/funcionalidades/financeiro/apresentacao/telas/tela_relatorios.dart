import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/fluxo_caixa_dados.dart';
import '../../aplicacao/relatorios_dados.dart';
import '../../widgets/fluxo_caixa_graficos.dart';

/// Relatórios gerenciais: números e alertas para apoiar decisões.
class TelaRelatorios extends StatefulWidget {
  const TelaRelatorios({super.key});

  @override
  State<TelaRelatorios> createState() => _TelaRelatoriosState();
}

class _TelaRelatoriosState extends State<TelaRelatorios> {
  PeriodoFluxo _periodo = PeriodoFluxo.mes;
  int _deslocamento = 0;
  int _aba = 0;

  RelatorioGerencial? _r;
  bool _carregando = true;
  String? _erro;

  // Evita que uma resposta antiga sobrescreva uma mais nova.
  int _carga = 0;

  static const _abas = [
    'Visão geral',
    'Serviços e clientes',
    'Equipe',
    'Rotas e custos',
  ];

  @override
  void initState() {
    super.initState();

    _carregar();
  }

  Future<void> _carregar() async {
    final minhaCarga = ++_carga;

    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final r = await RelatoriosDados.carregar(
        _periodo,
        deslocamento: _deslocamento,
      );

      if (!mounted || minhaCarga != _carga) return;

      setState(() {
        _r = r;
        _carregando = false;
      });
    } catch (e) {
      debugPrint('Erro nos relatórios: $e');

      if (!mounted || minhaCarga != _carga) return;

      setState(() {
        _erro = 'Não foi possível montar os relatórios agora.';
        _carregando = false;
      });
    }
  }

  void _trocarPeriodo(PeriodoFluxo p) {
    if (p == _periodo) return;

    setState(() {
      _periodo = p;
      _deslocamento = 0;
    });

    _carregar();
  }

  void _mudarMes(int delta) {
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
          'Relatórios',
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
                        const SizedBox(height: 14),
                        _seletorAba(),
                        const SizedBox(height: 16),

                        if (_carregando) ...[
                          const LinearProgressIndicator(minHeight: 3),
                          const SizedBox(height: 16),
                        ],

                        if (_erro != null)
                          _blocoErro()
                        else if (_r != null)
                          Opacity(
                            opacity: _carregando ? 0.5 : 1,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: _conteudoDaAba(_r!, w, mobile),
                            ),
                          ),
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

  List<Widget> _conteudoDaAba(RelatorioGerencial r, double w, bool mobile) {
    switch (_aba) {
      case 1:
        return _abaServicos(r, w, mobile);
      case 2:
        return _abaEquipe(r, w, mobile);
      case 3:
        return _abaRotas(r, w, mobile);
      default:
        return _abaVisaoGeral(r, w, mobile);
    }
  }

  // ==========================================================
  // SELETORES
  // ==========================================================

  Widget _seletorPeriodo(bool mobile) {
    final inicio = FluxoCaixaDados.inicioDe(_periodo, deslocamento: _deslocamento);
    final fim = FluxoCaixaDados.fimDe(_periodo, deslocamento: _deslocamento);
    final ultimo = DateTime(fim.year, fim.month - 1, 1);

    final texto = _periodo == PeriodoFluxo.mes
        ? '${FluxoCaixaDados.nomeMes(inicio.month)} de ${inicio.year}'
        : '${FluxoCaixaDados.nomeMes(inicio.month)}/${inicio.year}'
            '  até  ${FluxoCaixaDados.nomeMes(ultimo.month)}/${ultimo.year}';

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
          texto,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _seletorAba() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < _abas.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: GestureDetector(
                onTap: () => setState(() => _aba = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: i == _aba
                        ? AppCores.primaria.withOpacity(0.18)
                        : Colors.white.withOpacity(0.03),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: i == _aba
                          ? AppCores.primaria
                          : AppCores.bordaEscura,
                    ),
                  ),
                  child: Text(
                    _abas[i],
                    style: TextStyle(
                      color: i == _aba
                          ? AppCores.textoBranco
                          : AppCores.textoSecundario,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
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
  // ABA 1 - VISÃO GERAL
  // ==========================================================

  List<Widget> _abaVisaoGeral(RelatorioGerencial r, double w, bool mobile) {
    final c = r.caixa;
    final a = r.caixaAnterior;

    final temAnterior = a.quantidade > 0;

    double? v(double atual, double ant) =>
        temAnterior ? variacaoPct(atual, ant) : null;

    final comp = <List<String>>[
      _linhaComp('Entradas', c.totalEntradas, a.totalEntradas, moeda: true),
      _linhaComp('Saídas', c.totalSaidas, a.totalSaidas, moeda: true),
      _linhaComp('Lucro', c.saldo, a.saldo, moeda: true),
      _linhaComp('OS concluídas', r.qtdConcluidas.toDouble(),
          r.concluidasAnt.toDouble()),
      _linhaComp('Valor médio por serviço', r.ticketMedio, r.ticketMedioAnt,
          moeda: true),
    ];

    return [
      // ---------- ALERTAS ----------
      _secao(
        titulo: 'O que merece sua atenção',
        subtitulo: 'Pontos encontrados automaticamente nos seus números.',
        child: Column(
          children: [for (final al in r.alertas) _cartaoAlerta(al)],
        ),
      ),

      const SizedBox(height: 18),

      // ---------- KPIs ----------
      _grade(
        largura: w,
        colunasLargo: 3,
        itens: [
          _kpi(
            icone: Icons.south_west_rounded,
            titulo: 'Entradas',
            valor: moedaBR(c.totalEntradas),
            cor: AppCores.receita,
            variacao: v(c.totalEntradas, a.totalEntradas),
          ),
          _kpi(
            icone: Icons.north_east_rounded,
            titulo: 'Saídas',
            valor: moedaBR(c.totalSaidas),
            cor: AppCores.despesa,
            variacao: v(c.totalSaidas, a.totalSaidas),
            menorMelhor: true,
          ),
          _kpi(
            icone: Icons.account_balance_wallet_rounded,
            titulo: 'Lucro',
            valor: moedaBR(c.saldo),
            cor: c.saldo >= 0 ? AppCores.graficoAzul : AppCores.despesa,
            variacao: v(c.saldo, a.saldo),
          ),
          _kpi(
            icone: Icons.percent_rounded,
            titulo: 'Margem de lucro',
            valor: '${c.margem.toStringAsFixed(1).replaceAll('.', ',')}%',
            cor: c.margem >= 0 ? AppCores.graficoRoxo : AppCores.despesa,
            detalhe: temAnterior
                ? 'Período anterior: ${a.margem.toStringAsFixed(1).replaceAll('.', ',')}%'
                : 'Do que entra, sobra essa parte',
          ),
          _kpi(
            icone: Icons.build_circle_rounded,
            titulo: 'OS concluídas',
            valor: '${r.qtdConcluidas}',
            cor: AppCores.graficoAzul,
            variacao: r.concluidasAnt == 0
                ? null
                : variacaoPct(
                    r.qtdConcluidas.toDouble(), r.concluidasAnt.toDouble()),
          ),
          _kpi(
            icone: Icons.sell_rounded,
            titulo: 'Valor médio por serviço',
            valor: moedaBR(r.ticketMedio),
            cor: AppCores.graficoLaranja,
            variacao: variacaoPct(r.ticketMedio, r.ticketMedioAnt),
          ),
        ],
      ),

      if (r.regras.metaLucroMensal > 0) ...[
        const SizedBox(height: 18),
        _metaSecao(r),
      ],

      const SizedBox(height: 18),

      // ---------- GRÁFICO ----------
      _secao(
        titulo: 'Entradas x Saídas',
        subtitulo: 'Toque nas barras para ver os valores.',
        acao: const LegendaFluxo(),
        child: c.semMovimento
            ? _vazio('Ainda não há lançamentos neste período.')
            : GraficoEntradasSaidas(
                pontos: c.pontos,
                altura: mobile ? 250 : 320,
              ),
      ),

      const SizedBox(height: 18),

      // ---------- EQUILÍBRIO ----------
      _equilibrio(r),

      const SizedBox(height: 18),

      // ---------- COMPARATIVO ----------
      _secao(
        titulo: 'Comparativo com o período anterior',
        subtitulo: temAnterior
            ? 'Mesma duração, imediatamente antes deste período.'
            : 'Ainda não há dados no período anterior para comparar.',
        child: _tabela(
          cab: const ['Indicador', 'Agora', 'Antes', 'Variação'],
          larg: const [190, 130, 130, 110],
          linhas: comp,
          cor: (l, col) {
            if (col != 3) return null;

            final txt = comp[l][3];

            if (txt == '-') return AppCores.textoSecundario;

            final sobe = txt.startsWith('+');

            // Saídas: subir é ruim.
            final ruim = l == 1 ? sobe : !sobe;

            return ruim ? AppCores.despesa : AppCores.receita;
          },
        ),
      ),

      const SizedBox(height: 18),

      // ---------- COMPOSIÇÃO ----------
      _composicao(r),
    ];
  }

  List<String> _linhaComp(
    String nome,
    double atual,
    double ant, {
    bool moeda = false,
  }) {
    String f(double x) => moeda ? moedaBR(x) : x.toStringAsFixed(0);

    final v = variacaoPct(atual, ant);

    return [
      nome,
      f(atual),
      f(ant),
      v == null ? '-' : '${v >= 0 ? '+' : '-'}${v.abs().toStringAsFixed(0)}%',
    ];
  }

  Widget _metaSecao(RelatorioGerencial r) {
    final meta = r.metaLucroPeriodo;
    final pct = meta == 0 ? 0.0 : r.lucro / meta;
    final batida = r.lucro >= meta;
    final cor = batida ? AppCores.receita : AppCores.graficoAzul;

    return _secao(
      titulo: 'Meta de lucro',
      subtitulo: 'Definida em Configurações financeiras.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 28,
            runSpacing: 12,
            children: [
              _numero('Meta do período', moedaBR(meta), AppCores.textoBranco),
              _numero('Lucro até agora', moedaBR(r.lucro), cor),
              if (r.periodoEmAndamento && !batida)
                _numero(
                  'Projeção no ritmo atual',
                  moedaBR(r.lucroProjetado),
                  r.lucroProjetado >= meta ? AppCores.receita : AppCores.alerta,
                ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: pct.clamp(0.0, 1.0),
              minHeight: 12,
              backgroundColor: Colors.white.withOpacity(0.07),
              valueColor: AlwaysStoppedAnimation<Color>(cor),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            batida
                ? 'Meta batida! ${(pct * 100).toStringAsFixed(0)}% do objetivo.'
                : '${(pct * 100).clamp(0, 999).toStringAsFixed(0)}% da meta. '
                    'Faltam ${moedaBR(meta - r.lucro)}.',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _equilibrio(RelatorioGerencial r) {
    final alvo = r.pontoEquilibrio;
    final media = r.entradasMediaMensal;

    if (alvo <= 0) {
      return _secao(
        titulo: 'Ponto de equilíbrio',
        child: _vazio(
          'Cadastre suas contas recorrentes e lance despesas para calcular '
          'quanto precisa faturar por mês.',
        ),
      );
    }

    final pct = media / alvo;
    final acima = pct >= 1;
    final cor = acima ? AppCores.receita : AppCores.alerta;

    return _secao(
      titulo: 'Ponto de equilíbrio',
      subtitulo: 'Quanto precisa entrar por mês para pagar todas as despesas.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 28,
            runSpacing: 12,
            children: [
              _numero('Precisa faturar', moedaBR(alvo), AppCores.textoBranco),
              _numero('Faturamento médio por mês', moedaBR(media), cor),
              if (r.fixosMensais > 0)
                _numero(
                  'Contas fixas por mês',
                  moedaBR(r.fixosMensais),
                  AppCores.alerta,
                ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: pct.clamp(0.0, 1.0),
              minHeight: 12,
              backgroundColor: Colors.white.withOpacity(0.07),
              valueColor: AlwaysStoppedAnimation<Color>(cor),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            acima
                ? 'Você está ${(pct * 100 - 100).toStringAsFixed(0)}% acima do '
                    'ponto de equilíbrio: sobra ${moedaBR(media - alvo)} por mês.'
                : 'Faltam ${moedaBR(alvo - media)} por mês para empatar '
                    '(${(pct * 100).toStringAsFixed(0)}% do necessário).',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _composicao(RelatorioGerencial r) {
    final total = r.receitaOs;

    if (total <= 0) {
      return _secao(
        titulo: 'De onde vem a receita das OS',
        child: _vazio('Nenhuma OS concluída com valor neste período.'),
      );
    }

    final itens = [
      ('Mão de obra', r.receitaMao, AppCores.graficoAzul),
      ('Deslocamento', r.receitaDeslocamento, AppCores.graficoLaranja),
      ('Peças e serviços', r.receitaPecas, AppCores.graficoRoxo),
    ];

    return _secao(
      titulo: 'De onde vem a receita das OS',
      subtitulo: 'Total de ${moedaBR(total)} em ${r.qtdConcluidas} OS concluídas.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 16,
              child: Row(
                children: [
                  for (final i in itens)
                    if (i.$2 > 0)
                      Expanded(
                        flex: (i.$2 / total * 1000).round().clamp(1, 1000).toInt(),
                        child: Container(color: i.$3),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 28,
            runSpacing: 12,
            children: [
              for (final i in itens)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: i.$3,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${i.$1}: ${moedaBR(i.$2)} '
                      '(${(i.$2 / total * 100).toStringAsFixed(0)}%)',
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // ABA 2 - SERVIÇOS E CLIENTES
  // ==========================================================

  List<Widget> _abaServicos(RelatorioGerencial r, double w, bool mobile) {
    if (r.qtdConcluidas == 0) {
      return [
        _secao(
          titulo: 'Serviços e clientes',
          child: _vazio('Nenhuma OS concluída neste período.'),
        ),
      ];
    }

    final porResultado = [...r.servicos]
      ..sort((a, b) => b.resultado.compareTo(a.resultado));

    final porQtd = [...r.servicos]..sort((a, b) => b.qtd.compareTo(a.qtd));

    final melhor = porResultado.first;
    final pior = porResultado.last;
    final maisVendido = porQtd.first;

    final totalReceita = r.receitaOs;

    final top3 = r.clientes.take(3).fold<double>(0, (a, c) => a + c.receita);

    final recorrentes = r.clientes.where((c) => c.qtd >= 2).length;

    return [
      _grade(
        largura: w,
        colunasLargo: 4,
        itens: [
          _kpi(
            icone: Icons.emoji_events_rounded,
            titulo: 'Serviço mais lucrativo',
            valor: melhor.nome,
            cor: AppCores.receita,
            detalhe: 'Resultado de ${moedaBR(melhor.resultado)}',
            texto: true,
          ),
          _kpi(
            icone: Icons.shopping_bag_rounded,
            titulo: 'Serviço mais vendido',
            valor: maisVendido.nome,
            cor: AppCores.graficoAzul,
            detalhe: '${maisVendido.qtd} atendimentos',
            texto: true,
          ),
          _kpi(
            icone: Icons.trending_down_rounded,
            titulo: r.servicos.length > 1
                ? 'Serviço de menor resultado'
                : 'Resultado do serviço',
            valor: pior.nome,
            cor: pior.resultado < 0 ? AppCores.despesa : AppCores.alerta,
            detalhe: 'Resultado de ${moedaBR(pior.resultado)}',
            texto: true,
          ),
          _kpi(
            icone: Icons.people_alt_rounded,
            titulo: 'Clientes que voltaram',
            valor: '$recorrentes de ${r.clientes.length}',
            cor: AppCores.graficoRoxo,
            detalhe: 'Com 2 ou mais atendimentos',
          ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        titulo: 'Lucro por tipo de serviço',
        subtitulo:
            'Resultado = receita da OS menos os gastos de técnicos ligados a ela.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tabela(
              cab: const [
                'Serviço', 'Qtd', 'Receita', 'Valor médio', 'Gastos',
                'Resultado', 'Margem',
              ],
              larg: const [200, 60, 120, 120, 110, 120, 80],
              linhas: [
                for (final s in r.servicos)
                  [
                    s.nome,
                    '${s.qtd}',
                    moedaBR(s.receita),
                    moedaBR(s.ticket),
                    moedaBR(s.gastos),
                    moedaBR(s.resultado),
                    '${s.margem.toStringAsFixed(0)}%',
                  ],
              ],
              cor: (l, col) {
                final s = r.servicos[l];

                if (col == 5) {
                  return s.resultado >= 0 ? AppCores.receita : AppCores.despesa;
                }

                if (col == 6) {
                  return s.margem >= 30
                      ? AppCores.receita
                      : s.margem >= 10
                          ? AppCores.alerta
                          : AppCores.despesa;
                }

                return null;
              },
            ),
            if (r.gastosSemOs > 0) ...[
              const SizedBox(height: 12),
              Text(
                '${moedaBR(r.gastosSemOs)} em gastos de técnicos não estão '
                'ligados a nenhuma OS e por isso não entram na conta de cada serviço.',
                style: const TextStyle(
                  color: AppCores.textoCinza,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),

      const SizedBox(height: 18),

      _secao(
        titulo: 'Clientes e seguradoras que mais faturam',
        subtitulo: r.clientes.length >= 3
            ? 'Os 3 maiores respondem por '
                '${(top3 / totalReceita * 100).toStringAsFixed(0)}% da receita das OS.'
            : null,
        child: Column(
          children: [
            for (final c in r.clientes.take(8))
              _linhaBarra(
                nome: c.nome,
                detalhe: '${c.qtd} OS • média ${moedaBR(c.ticket)}',
                valor: moedaBR(c.receita),
                fracao: totalReceita == 0 ? 0 : c.receita / totalReceita,
                cor: AppCores.graficoAzul,
              ),
          ],
        ),
      ),
    ];
  }

  // ==========================================================
  // ABA 3 - EQUIPE
  // ==========================================================

  List<Widget> _abaEquipe(RelatorioGerencial r, double w, bool mobile) {
    if (r.tecnicos.isEmpty) {
      return [
        _secao(
          titulo: 'Equipe',
          child: _vazio('Nenhum atendimento de técnicos neste período.'),
        ),
      ];
    }

    final maior = r.tecnicos.first.receita;

    final comOs = r.tecnicos.where((t) => t.qtd > 0).toList();

    final osPorDia = comOs.isEmpty
        ? 0.0
        : comOs.fold<double>(0, (a, t) => a + t.osPorDia) / comOs.length;

    final maisRapido = comOs.where((t) => t.comTempo > 0).toList()
      ..sort((a, b) => a.minutosMedios.compareTo(b.minutosMedios));

    final melhorResultado = [...comOs]
      ..sort((a, b) => b.resultado.compareTo(a.resultado));

    return [
      _grade(
        largura: w,
        colunasLargo: 4,
        itens: [
          _kpi(
            icone: Icons.groups_rounded,
            titulo: 'Técnicos atendendo',
            valor: '${comOs.length}',
            cor: AppCores.graficoAzul,
          ),
          _kpi(
            icone: Icons.calendar_view_day_rounded,
            titulo: 'Média de OS por dia trabalhado',
            valor: osPorDia.toStringAsFixed(1).replaceAll('.', ','),
            cor: AppCores.graficoRoxo,
            detalhe: 'Por técnico',
          ),
          if (melhorResultado.isNotEmpty)
            _kpi(
              icone: Icons.emoji_events_rounded,
              titulo: 'Maior resultado',
              valor: melhorResultado.first.nome,
              cor: AppCores.receita,
              detalhe: moedaBR(melhorResultado.first.resultado),
              texto: true,
            ),
          if (maisRapido.isNotEmpty)
            _kpi(
              icone: Icons.timer_rounded,
              titulo: 'Atendimento mais rápido',
              valor: maisRapido.first.nome,
              cor: AppCores.graficoLaranja,
              detalhe: '${maisRapido.first.minutosMedios.toStringAsFixed(0)} min em média',
              texto: true,
            ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        titulo: 'Quem mais gerou receita',
        child: Column(
          children: [
            for (final t in r.tecnicos.where((t) => t.qtd > 0))
              _linhaBarra(
                nome: t.nome,
                detalhe: '${t.qtd} OS • média ${moedaBR(t.ticket)}',
                valor: moedaBR(t.receita),
                fracao: maior == 0 ? 0 : t.receita / maior,
                cor: AppCores.receita,
              ),
          ],
        ),
      ),

      const SizedBox(height: 18),

      _secao(
        titulo: 'Desempenho de cada técnico',
        subtitulo:
            'Gastos = despesas aprovadas do técnico. Tempo = duração média '
            'das execuções registradas no app.',
        child: _tabela(
          cab: const [
            'Técnico', 'OS', 'Receita', 'Gastos', 'Resultado', 'Gasto por OS',
            'Tempo médio', 'OS por dia', 'Ausências',
          ],
          larg: const [170, 50, 120, 110, 120, 110, 100, 90, 90],
          linhas: [
            for (final t in r.tecnicos)
              [
                t.nome,
                '${t.qtd}',
                moedaBR(t.receita),
                moedaBR(t.gastos),
                moedaBR(t.resultado),
                moedaBR(t.gastoPorOs),
                t.comTempo == 0 ? '-' : _duracao(t.minutosMedios),
                t.dias.isEmpty ? '-' : t.osPorDia.toStringAsFixed(1).replaceAll('.', ','),
                '${t.ausentes}',
              ],
          ],
          cor: (l, col) {
            final t = r.tecnicos[l];

            if (col == 4) {
              return t.resultado >= 0 ? AppCores.receita : AppCores.despesa;
            }

            if (col == 8 && t.ausentes > 0) return AppCores.alerta;

            return null;
          },
        ),
      ),

      const SizedBox(height: 18),

      _secao(
        titulo: 'Como usar isto',
        child: const Text(
          'Compare o resultado e o gasto por OS entre os técnicos: quem gera '
          'muita receita com pouco gasto é referência para o resto da equipe. '
          'Quem tem muitas ausências ou gasto alto precisa de uma conversa '
          'sobre rota e confirmação do atendimento. Se todos já fazem muitas '
          'OS por dia e ainda sobra serviço agendado, é sinal de que vale '
          'avaliar um novo técnico.',
          style: TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ),
    ];
  }

  String _duracao(double minutos) {
    final m = minutos.round();

    if (m < 60) return '$m min';

    return '${m ~/ 60}h${(m % 60).toString().padLeft(2, '0')}';
  }

  // ==========================================================
  // ABA 4 - ROTAS E CUSTOS
  // ==========================================================

  List<Widget> _abaRotas(RelatorioGerencial r, double w, bool mobile) {
    final cobrado = r.receitaDeslocamento;
    final gasto = r.gastosVeiculo;

    final saldoDesl = cobrado - gasto;

    return [
      _grade(
        largura: w,
        colunasLargo: 3,
        itens: [
          _kpi(
            icone: Icons.route_rounded,
            titulo: 'Quilômetros rodados',
            valor: '${r.kmTotal.toStringAsFixed(0)} km',
            cor: AppCores.graficoAzul,
            detalhe: r.qtdConcluidas == 0
                ? null
                : '${r.kmPorOs.toStringAsFixed(1).replaceAll('.', ',')} km por OS concluída',
          ),
          _kpi(
            icone: Icons.payments_rounded,
            titulo: 'Receita por km',
            valor: r.kmTotal == 0 ? '-' : moedaBR(r.receitaPorKm),
            cor: AppCores.receita,
            detalhe: 'Quanto cada km rodado trouxe',
          ),
          _kpi(
            icone: Icons.local_gas_station_rounded,
            titulo: 'Gasto com veículo por km',
            valor: r.kmTotal == 0 ? '-' : moedaBR(r.veiculoPorKm),
            cor: AppCores.alerta,
            detalhe: 'Combustível, pedágio e similares',
          ),
          _kpi(
            icone: Icons.person_off_rounded,
            titulo: 'Visitas perdidas',
            valor: '${r.ausentes + r.canceladas}',
            cor: (r.ausentes + r.canceladas) == 0
                ? AppCores.receita
                : AppCores.despesa,
            detalhe: '${r.ausentes} ausentes, ${r.canceladas} canceladas '
                '(${r.taxaPerda.toStringAsFixed(0)}% das OS)',
          ),
          _kpi(
            icone: Icons.alt_route_rounded,
            titulo: 'Km em visitas perdidas',
            valor: '${r.kmPerdido.toStringAsFixed(0)} km',
            cor: r.kmPerdido == 0 ? AppCores.receita : AppCores.despesa,
            detalhe: r.kmTotal == 0
                ? null
                : '${(r.kmPerdido / r.kmTotal * 100).toStringAsFixed(0)}% do total rodado',
          ),
          _kpi(
            icone: Icons.hourglass_bottom_rounded,
            titulo: 'Gastos aguardando aprovação',
            valor: moedaBR(r.gastosPendentes),
            cor: r.gastosPendentes > 0 ? AppCores.alerta : AppCores.receita,
          ),
        ],
      ),

      const SizedBox(height: 18),

      _secao(
        titulo: 'O deslocamento se paga?',
        subtitulo:
            'Compara o que foi cobrado do cliente com o gasto de veículo dos técnicos.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 28,
              runSpacing: 12,
              children: [
                _numero('Cobrado de deslocamento', moedaBR(cobrado), AppCores.receita),
                _numero('Gasto com veículo', moedaBR(gasto), AppCores.despesa),
                _numero(
                  saldoDesl >= 0 ? 'Sobra' : 'Falta',
                  moedaBR(saldoDesl.abs()),
                  saldoDesl >= 0 ? AppCores.receita : AppCores.despesa,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              saldoDesl >= 0
                  ? 'A taxa de deslocamento cobre o gasto com veículo.'
                  : 'A taxa de deslocamento não cobre o gasto com veículo. '
                      'Vale revisar o valor cobrado por km ou a organização das rotas.',
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'O gasto com veículo é estimado pelas categorias dos gastos '
              '(combustível, pedágio, estacionamento etc.).',
              style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
            ),
          ],
        ),
      ),

      const SizedBox(height: 18),

      if (r.tecnicos.isNotEmpty)
        _secao(
          titulo: 'Rotas de cada técnico',
          child: _tabela(
            cab: const [
              'Técnico', 'Km', 'Km por OS', 'Receita por km', 'Veículo por km',
              'Km perdidos',
            ],
            larg: const [170, 80, 90, 120, 120, 100],
            linhas: [
              for (final t in r.tecnicos)
                [
                  t.nome,
                  t.km.toStringAsFixed(0),
                  t.qtd == 0 ? '-' : t.kmPorOs.toStringAsFixed(1).replaceAll('.', ','),
                  t.km == 0 ? '-' : moedaBR(t.receitaPorKm),
                  t.km == 0 ? '-' : moedaBR(t.veiculoPorKm),
                  t.kmPerdido.toStringAsFixed(0),
                ],
            ],
            cor: (l, col) {
              final t = r.tecnicos[l];

              if (col == 5 && t.kmPerdido > 0) return AppCores.alerta;

              if (col == 4 && t.km > 0 && t.veiculoPorKm > t.receitaPorKm) {
                return AppCores.despesa;
              }

              return null;
            },
          ),
        ),

      const SizedBox(height: 18),

      _secao(
        titulo: 'Onde mais se gasta',
        subtitulo: 'Maiores categorias de despesa do período (todas as despesas).',
        child: r.caixa.topDespesas.isEmpty
            ? _vazio('Nenhuma despesa neste período.')
            : Column(
                children: [
                  for (final c in r.caixa.topDespesas)
                    _linhaBarra(
                      nome: c.nome,
                      detalhe: '${c.percentual.toStringAsFixed(0)}% das despesas',
                      valor: moedaBR(c.valor),
                      fracao: c.percentual / 100,
                      cor: AppCores.despesa,
                    ),
                ],
              ),
      ),
    ];
  }

  // ==========================================================
  // PEÇAS REUTILIZÁVEIS
  // ==========================================================

  Widget _cartaoAlerta(AlertaRel a) {
    final cor = switch (a.nivel) {
      NivelAlerta.critico => AppCores.despesa,
      NivelAlerta.atencao => AppCores.alerta,
      NivelAlerta.info => AppCores.graficoAzul,
      NivelAlerta.positivo => AppCores.receita,
    };

    final icone = switch (a.nivel) {
      NivelAlerta.critico => Icons.error_rounded,
      NivelAlerta.atencao => Icons.warning_amber_rounded,
      NivelAlerta.info => Icons.info_rounded,
      NivelAlerta.positivo => Icons.check_circle_rounded,
    };

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withOpacity(0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: cor, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.titulo,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  a.texto,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _numero(String titulo, String valor, Color cor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          valor,
          style: TextStyle(
            color: cor,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _linhaBarra({
    required String nome,
    required String detalhe,
    required String valor,
    required double fracao,
    required Color cor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  nome,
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
                valor,
                style: TextStyle(
                  color: cor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            detalhe,
            style: const TextStyle(
              color: AppCores.textoCinza,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: fracao.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.white.withOpacity(0.06),
              valueColor: AlwaysStoppedAnimation<Color>(cor),
            ),
          ),
        ],
      ),
    );
  }

  /// Tabela com rolagem horizontal (cabe em qualquer tela).
  Widget _tabela({
    required List<String> cab,
    required List<List<String>> linhas,
    required List<double> larg,
    Color? Function(int linha, int coluna)? cor,
  }) {
    if (linhas.isEmpty) return _vazio('Sem dados no período.');

    Widget cel(String t, int i, {Color? c, bool negrito = false, bool cabecalho = false}) {
      return SizedBox(
        width: larg[i],
        child: Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: i == 0 ? TextAlign.left : TextAlign.right,
            style: TextStyle(
              color: c ??
                  (cabecalho
                      ? AppCores.textoSecundario
                      : AppCores.textoBranco),
              fontSize: cabecalho ? 12.5 : 13.5,
              fontWeight: negrito || cabecalho ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                for (var i = 0; i < cab.length; i++)
                  cel(cab[i], i, cabecalho: true),
              ],
            ),
          ),
          Divider(color: Colors.white.withOpacity(0.08), height: 1),
          for (var l = 0; l < linhas.length; l++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.white.withOpacity(0.05)),
                ),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < cab.length; i++)
                    cel(
                      linhas[l][i],
                      i,
                      c: cor?.call(l, i),
                      negrito: i == 0,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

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
    double? variacao,
    bool menorMelhor = false,
    bool texto = false,
  }) {
    Widget? chip;

    if (variacao != null) {
      final neutro = variacao.abs() < 0.5;
      final bom = menorMelhor ? variacao < 0 : variacao > 0;

      final corChip = neutro
          ? AppCores.textoSecundario
          : bom
              ? AppCores.receita
              : AppCores.despesa;

      chip = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            neutro
                ? Icons.remove_rounded
                : variacao > 0
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
            size: 14,
            color: corChip,
          ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              '${variacao.abs().toStringAsFixed(0)}% vs. período anterior',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: corChip, fontSize: 11.5),
            ),
          ),
        ],
      );
    }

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
                if (texto)
                  Text(
                    valor,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cor,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                else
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
                if (chip != null) ...[
                  const SizedBox(height: 4),
                  chip,
                ],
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
