import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../compartilhado/layouts/banner_financeiro.dart';
import '../../../../compartilhado/layouts/layout_erp.dart';
import '../../../../compartilhado/tema_cores.dart';

import '../../aplicacao/financeiro_controller.dart';
import '../../aplicacao/fluxo_caixa_dados.dart';
import '../../aplicacao/lancamentos_controller.dart';
import '../../aplicacao/regras_financeiras.dart';

import '../../aprovacao_gastos/tela_aprovacao_gastos.dart';
import '../../contas_recorrentes/dados/repositorios/contas_recorrentes_repository.dart';
import '../../dados/servicos/financeiro_service.dart';
import '../../dominio/modelos/lancamento_model.dart';
import '../../dominio/modelos/transacao_model.dart';

import '../../widgets/modal_novo_lancamento.dart';
import '../../widgets/proximas_contas.dart';
import '../../widgets/ranking_despesas.dart';
import '../../widgets/saldo_meta.dart';

import 'tela_fluxo_caixa.dart';

class TelaFinanceiro extends StatefulWidget {
  const TelaFinanceiro({super.key});

  @override
  State<TelaFinanceiro> createState() => _TelaFinanceiroState();
}

class _TelaFinanceiroState extends State<TelaFinanceiro> {
  final FinanceiroService financeiroService = FinanceiroService();

  final FinanceiroController financeiroController = FinanceiroController();

  final LancamentosController lancamentosController = LancamentosController();

  bool carregando = false;

  // Meta mensal definida em Configurações financeiras (0 = sem meta).
  double _metaLucro = 0;

  // Próximas contas (vêm das contas recorrentes da empresa).
  List<Map<String, dynamic>> proximasContas = [];

  // Últimos 6 meses (gráfico de evolução).
  ResumoFluxo? _fluxo;

  // Totais do mês anterior (variação dos cards).
  double? _receitasAnterior;
  double? _despesasAnterior;

  // Aba do painel inferior.
  int _aba = 0;

  static const double _alturaLinha = 48;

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

  @override
  void initState() {
    super.initState();
    carregarFinanceiro();
  }

  @override
  void dispose() {
    financeiroService.dispose();
    super.dispose();
  }

  // ==========================================================
  // DADOS
  // ==========================================================

  List<Transacao> get ultimasTransacoes {
    final lista = List<Transacao>.from(financeiroController.transacoes);

    lista.sort((a, b) => b.data.compareTo(a.data));

    return lista;
  }

  bool _despesaAprovada(Transacao t) {
    if (t.isReceita) return false;

    if (t.origem == 'gasto_tecnico') return t.status == 'aprovado';

    return true;
  }

  Future<void> _carregarProximasContas() async {
    try {
      final contas =
          await ContasRecorrentesRepository().listarProximasContas();

      if (!mounted) return;

      setState(() => proximasContas = contas);
    } catch (e) {
      debugPrint('Erro ao carregar próximas contas: $e');
    }
  }

  Future<void> _carregarMesAnterior() async {
    try {
      final inicio = DateTime(
        financeiroController.anoSelecionado,
        financeiroController.mesSelecionado - 1,
        1,
      );

      final anteriores = await financeiroService.buscarTransacoes(
        dataInicial: inicio,
        dataFinal: financeiroController.dataInicial,
      );

      double rec = 0;
      double desp = 0;

      for (final t in anteriores) {
        if (t.isReceita) {
          rec += t.valor;
        } else if (_despesaAprovada(t)) {
          desp += t.valor;
        }
      }

      if (!mounted) return;

      setState(() {
        _receitasAnterior = rec;
        _despesasAnterior = desp;
      });
    } catch (e) {
      debugPrint('Erro ao carregar mês anterior: $e');
    }
  }

  Future<void> _carregarFluxo() async {
    try {
      final r = await FluxoCaixaDados.carregar(PeriodoFluxo.seisMeses);

      if (!mounted) return;

      setState(() => _fluxo = r);
    } catch (e) {
      debugPrint('Erro ao carregar fluxo do dashboard: $e');
    }
  }

  Future<void> carregarFinanceiro() async {
    if (carregando) return;

    if (mounted) setState(() => carregando = true);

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

      await _carregarProximasContas();
      await _carregarMesAnterior();
      await _carregarFluxo();

      final regras = await RegrasFinanceirasRepositorio.obterOuPadrao();

      if (mounted) setState(() => _metaLucro = regras.metaLucroMensal);

      debugPrint('FINANCEIRO CARREGADO: ${transacoes.length} transações');
    } catch (e, stackTrace) {
      debugPrint('ERRO AO CARREGAR FINANCEIRO: $e');
      debugPrint('$stackTrace');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar financeiro: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  // ==========================================================
  // AÇÕES
  // ==========================================================

  void _abrirNovoLancamento() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return ModalNovoLancamento(
          onSalvar: (LancamentoModel lancamento) async {
            await lancamentosController.adicionarLancamento(lancamento);

            if (mounted) await carregarFinanceiro();
          },
        );
      },
    );
  }

  Future<void> _abrirRevisaoGastos() async {
    final alterou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TelaAprovacaoGastos(
          mes: financeiroController.mesSelecionado,
          ano: financeiroController.anoSelecionado,
        ),
      ),
    );

    if (alterou == true && mounted) await carregarFinanceiro();
  }

  void _abrirFluxoCompleto() {
    if (LayoutErp.irParaPagina(5)) return;

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TelaFluxoCaixa()),
    );
  }

  void _verTodasTransacoes() {
    LayoutErp.irParaPagina(1);
  }

  Future<void> _selecionarPeriodo({int? mes, int? ano}) async {
    if (carregando) return;

    financeiroController.selecionarPeriodo(
      mes: mes ?? financeiroController.mesSelecionado,
      ano: ano ?? financeiroController.anoSelecionado,
    );

    await carregarFinanceiro();
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: financeiroController,
      builder: (context, _) {
        return Material(
          color: Colors.transparent,
          child: Container(
            decoration: const BoxDecoration(
              gradient: AppCores.gradienteFundo,
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final h = c.maxHeight;

                final mobile = w < 600;
                final fit = w >= 980 && h >= 620;
                final baixo = h < 760;
                final pad = mobile ? 12.0 : 18.0;

                final banner = BannerFinanceiro(
                  titulo: 'Dashboard Financeiro',
                  subtitulo: 'Acompanhe entradas, saídas e o desempenho '
                      'financeiro da sua empresa.',
                  icone: Icons.dashboard_rounded,
                  altura: mobile ? 72 : (baixo ? 72 : 88),
                  mobile: mobile,
                  arte: ArteBanner.barras,
                );

                final progresso = SizedBox(
                  height: 3,
                  child: carregando
                      ? const LinearProgressIndicator(minHeight: 3)
                      : null,
                );

                if (fit) {
                  return Padding(
                    padding: EdgeInsets.all(pad),
                    child: Column(
                      children: [
                        progresso,
                        const SizedBox(height: 4),
                        banner,
                        const SizedBox(height: 10),
                        _cardPeriodo(w, mobile),
                        const SizedBox(height: 10),
                        _cardsIndicadores(w, mobile, true, baixo),
                        const SizedBox(height: 10),
                        Expanded(
                          flex: 11,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 6, child: _painelFluxo()),
                              const SizedBox(width: 12),
                              Expanded(flex: 4, child: _painelCategorias()),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Expanded(flex: 10, child: _painelAbas(true)),
                      ],
                    ),
                  );
                }

                final largo = w >= 760;

                return SingleChildScrollView(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    children: [
                      progresso,
                      const SizedBox(height: 4),
                      banner,
                      const SizedBox(height: 10),
                      _cardPeriodo(w, mobile),
                      const SizedBox(height: 10),
                      _cardsIndicadores(w, mobile, false, false),
                      const SizedBox(height: 10),
                      if (largo)
                        SizedBox(
                          height: 310,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 6, child: _painelFluxo()),
                              const SizedBox(width: 12),
                              Expanded(flex: 4, child: _painelCategorias()),
                            ],
                          ),
                        )
                      else ...[
                        SizedBox(height: 290, child: _painelFluxo()),
                        const SizedBox(height: 10),
                        SizedBox(height: 340, child: _painelCategorias()),
                      ],
                      const SizedBox(height: 10),
                      _painelAbas(false),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  // ==========================================================
  // PERÍODO
  // ==========================================================

  Widget _cardPeriodo(double w, bool mobile) {
    final anoAtual = DateTime.now().year;
    final anos = [for (int a = anoAtual - 4; a <= anoAtual + 1; a++) a];

    final mesDrop = _dropdown<int>(
      rotulo: 'Mês',
      valor: financeiroController.mesSelecionado,
      itens: [
        for (int i = 1; i <= 12; i++)
          DropdownMenuItem(value: i, child: Text(meses[i - 1])),
      ],
      aoMudar: (v) {
        if (v != null) _selecionarPeriodo(mes: v);
      },
    );

    final anoDrop = _dropdown<int>(
      rotulo: 'Ano',
      valor: financeiroController.anoSelecionado,
      itens: [
        for (final a in anos) DropdownMenuItem(value: a, child: Text('$a')),
      ],
      aoMudar: (v) {
        if (v != null) _selecionarPeriodo(ano: v);
      },
    );

    final botao = SizedBox(
      height: 46,
      child: ElevatedButton.icon(
        onPressed: _abrirNovoLancamento,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('Novo lançamento'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppCores.primaria,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );

    final atualizar = SizedBox(
      width: 46,
      height: 46,
      child: OutlinedButton(
        onPressed: carregando ? null : carregarFinanceiro,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          side: const BorderSide(color: AppCores.bordaEscura),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: const Tooltip(
          message: 'Atualizar',
          child: Icon(
            Icons.refresh_rounded,
            color: AppCores.primaria,
            size: 22,
          ),
        ),
      ),
    );

    final titulo = const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.calendar_month_rounded, color: AppCores.primaria),
        SizedBox(width: 10),
        Text(
          'Período de análise',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
      ],
    );

    final empilhado = w < 900;

    return Container(
      padding: EdgeInsets.all(mobile ? 10 : 12),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: empilhado
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!mobile) ...[titulo, const SizedBox(height: 10)],
                Row(
                  children: [
                    Expanded(flex: 3, child: mesDrop),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: anoDrop),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: botao),
                    const SizedBox(width: 8),
                    atualizar,
                  ],
                ),
              ],
            )
          : Row(
              children: [
                titulo,
                const Spacer(),
                SizedBox(width: 170, child: mesDrop),
                const SizedBox(width: 10),
                SizedBox(width: 120, child: anoDrop),
                const SizedBox(width: 12),
                atualizar,
                const SizedBox(width: 8),
                botao,
              ],
            ),
    );
  }

  Widget _dropdown<T>({
    required String rotulo,
    required T valor,
    required List<DropdownMenuItem<T>> itens,
    required ValueChanged<T?> aoMudar,
  }) {
    return SizedBox(
      height: 46,
      child: DropdownButtonFormField<T>(
        value: valor,
        isExpanded: true,
        dropdownColor: AppCores.cardEscuro,
        style: const TextStyle(color: AppCores.textoBranco, fontSize: 14),
        decoration: InputDecoration(
          labelText: rotulo,
          labelStyle: const TextStyle(
            color: AppCores.textoCinza,
            fontSize: 13,
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          filled: true,
          fillColor: Colors.white.withOpacity(0.04),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        items: itens,
        onChanged: carregando ? null : aoMudar,
      ),
    );
  }

  // ==========================================================
  // INDICADORES
  // ==========================================================

  Widget _cardsIndicadores(double w, bool mobile, bool fit, bool baixo) {
    final rec = financeiroController.totalReceitas;
    final desp = financeiroController.totalDespesas;
    final saldo = financeiroController.saldo;
    final pend = financeiroController.totalGastosPendentes;

    final qtdPend = financeiroController.transacoes
        .where((t) => t.origem == 'gasto_tecnico' && t.status == 'pendente')
        .length;

    final margem = financeiroController.percentualLucro;

    final altura = mobile ? 96.0 : (baixo ? 92.0 : 106.0);

    final entradas = _fluxo?.pontos.map((p) => p.entradas).toList();

    final cards = <Widget>[
      _cardIndicador(
        titulo: 'Receitas',
        valor: moedaBR(rec),
        cor: AppCores.receita,
        icone: Icons.trending_up_rounded,
        altura: altura,
        mobile: mobile,
        rodape: _variacao(rec, _receitasAnterior, maisEhBom: true),
        sparkline: mobile ? null : entradas,
      ),
      _cardIndicador(
        titulo: 'Despesas aprovadas',
        valor: moedaBR(desp),
        cor: AppCores.despesa,
        icone: Icons.trending_down_rounded,
        altura: altura,
        mobile: mobile,
        rodape: _variacao(desp, _despesasAnterior, maisEhBom: false),
      ),
      _cardIndicador(
        titulo: 'Saldo do mês',
        valor: moedaBR(saldo),
        cor: saldo >= 0 ? AppCores.primaria : AppCores.despesa,
        icone: Icons.account_balance_wallet_outlined,
        altura: altura,
        mobile: mobile,
        rodape: _textoRodape(
          rec <= 0
              ? 'Sem receitas no período'
              : '${margem.toStringAsFixed(1).replaceAll('.', ',')}% de margem',
        ),
        progresso: _metaLucro > 0
            ? (saldo / _metaLucro).clamp(0.0, 1.0).toDouble()
            : null,
        rotuloProgresso: _metaLucro > 0
            ? '${((saldo / _metaLucro) * 100).clamp(0, 999).toStringAsFixed(0)}'
                '% da meta'
            : null,
      ),
      _cardIndicador(
        titulo: 'Aguardando aprovação',
        valor: moedaBR(pend),
        cor: Colors.orange,
        icone: Icons.hourglass_bottom_rounded,
        altura: altura,
        mobile: mobile,
        rodape: _textoRodape(
          qtdPend == 0
              ? 'Nenhum gasto pendente'
              : '$qtdPend gasto${qtdPend == 1 ? '' : 's'} · toque para revisar',
        ),
        aoTocar: _abrirRevisaoGastos,
      ),
    ];

    // Cards da mesma linha ficam sempre com a mesma altura.
    Widget linha(List<Widget> itens, double espaco) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < itens.length; i++) ...[
              if (i > 0) SizedBox(width: espaco),
              Expanded(child: itens[i]),
            ],
          ],
        ),
      );
    }

    if (mobile || w < 760) {
      return Column(
        children: [
          linha(cards.sublist(0, 2), 10),
          const SizedBox(height: 10),
          linha(cards.sublist(2), 10),
        ],
      );
    }

    return linha(cards, 12);
  }

  Widget _textoRodape(String texto, {Color? cor}) {
    return Text(
      texto,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: cor ?? AppCores.textoCinza,
        fontSize: 11.5,
      ),
    );
  }

  Widget _variacao(double atual, double? anterior, {required bool maisEhBom}) {
    if (anterior == null) return _textoRodape('Comparando com o mês anterior…');

    if (anterior == 0) {
      return _textoRodape(
        atual == 0 ? 'Sem movimento nos 2 meses' : 'Sem dados no mês anterior',
      );
    }

    final pct = ((atual - anterior) / anterior) * 100;
    final subiu = pct >= 0;
    final bom = subiu == maisEhBom;
    final cor = pct == 0
        ? AppCores.textoCinza
        : (bom ? AppCores.receita : AppCores.despesa);

    final txt = '${subiu ? '+' : ''}${pct.toStringAsFixed(1).replaceAll('.', ',')}%';

    return Row(
      children: [
        Icon(
          subiu ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
          color: cor,
          size: 20,
        ),
        Text(
          txt,
          style: TextStyle(
            color: cor,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            'vs. mês anterior',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppCores.textoCinza,
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _cardIndicador({
    required String titulo,
    required String valor,
    required Color cor,
    required IconData icone,
    required double altura,
    required bool mobile,
    required Widget rodape,
    List<double>? sparkline,
    double? progresso,
    String? rotuloProgresso,
    VoidCallback? aoTocar,
  }) {
    final tamIcone = mobile ? 34.0 : 42.0;

    // Altura mínima, não fixa: o card cresce se a fonte do aparelho ou o zoom
    // do navegador pedirem mais espaço (altura fixa estourava embaixo).
    final conteudo = Container(
      constraints: BoxConstraints(minHeight: altura),
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 10 : 14,
        vertical: mobile ? 8 : 10,
      ),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withOpacity(0.45)),
      ),
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (sparkline != null && sparkline.length > 1)
            Positioned(
              right: 0,
              bottom: 2,
              width: 84,
              height: 34,
              child: CustomPaint(painter: _SparklinePainter(sparkline, cor)),
            ),
          Row(
            children: [
              Container(
                width: tamIcone,
                height: tamIcone,
                decoration: BoxDecoration(
                  color: cor.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cor.withOpacity(0.5)),
                ),
                child: Icon(icone, color: cor, size: tamIcone * 0.52),
              ),
              SizedBox(width: mobile ? 8 : 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: mobile ? 11.5 : 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        valor,
                        maxLines: 1,
                        style: TextStyle(
                          color: AppCores.textoBranco,
                          fontSize: mobile ? 16 : 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (progresso != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progresso,
                          minHeight: 5,
                          backgroundColor: Colors.white.withOpacity(0.08),
                          valueColor: AlwaysStoppedAnimation(cor),
                        ),
                      ),
                      const SizedBox(height: 3),
                      _textoRodape(rotuloProgresso ?? ''),
                    ] else
                      rodape,
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (aoTocar == null) return conteudo;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: aoTocar,
      child: conteudo,
    );
  }

  // ==========================================================
  // PAINEL PADRÃO
  // ==========================================================

  Widget _painel({
    required String titulo,
    required String subtitulo,
    required IconData icone,
    required Widget corpo,
    Widget? acao,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: AppCores.primaria, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      subtitulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (acao != null) acao,
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: corpo),
        ],
      ),
    );
  }

  Widget _botaoLink(String texto, VoidCallback aoTocar) {
    return OutlinedButton(
      onPressed: aoTocar,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: const BorderSide(color: AppCores.primaria),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.arrow_forward_rounded,
            color: AppCores.primaria,
            size: 15,
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // EVOLUÇÃO (ENTRADAS x SAÍDAS)
  // ==========================================================

  Widget _painelFluxo() {
    final r = _fluxo;

    Widget corpo;

    if (r == null) {
      corpo = Center(
        child: carregando
            ? const CircularProgressIndicator(color: AppCores.primaria)
            : const Text(
                'Não foi possível carregar a evolução.',
                style: TextStyle(color: AppCores.textoSecundario),
              ),
      );
    } else if (r.semMovimento) {
      corpo = const Center(
        child: Text(
          'Sem lançamentos nos últimos 6 meses.',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
      );
    } else {
      corpo = Column(
        children: [
          Row(
            children: [
              _legenda('Entradas', AppCores.graficoAzul),
              const SizedBox(width: 14),
              _legenda('Saídas', AppCores.despesa),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: SizedBox.expand(
              child: CustomPaint(
                painter: _GraficoFluxoPainter(
                  pontos: r.pontos,
                  mesDestaque: financeiroController.mesSelecionado,
                  anoDestaque: financeiroController.anoSelecionado,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return _painel(
      titulo: 'Evolução do fluxo de caixa',
      subtitulo: 'Entradas e saídas dos últimos 6 meses.',
      icone: Icons.bar_chart_rounded,
      acao: _botaoLink('Ver completo', _abrirFluxoCompleto),
      corpo: corpo,
    );
  }

  Widget _legenda(String texto, Color cor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: cor,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          texto,
          style: const TextStyle(color: AppCores.textoCinza, fontSize: 12),
        ),
      ],
    );
  }

  // ==========================================================
  // DESPESAS POR CATEGORIA
  // ==========================================================

  static const List<Color> _coresCategorias = [
    AppCores.graficoAzul,
    AppCores.graficoRoxo,
    AppCores.graficoVerde,
    AppCores.graficoLaranja,
    AppCores.despesa,
  ];

  Widget _painelCategorias() {
    final mapa = financeiroController.gastosParaGrafico();
    final total = mapa.values.fold<double>(0, (a, b) => a + b);

    Widget corpo;

    if (total <= 0) {
      corpo = const Center(
        child: Text(
          'Sem despesas aprovadas neste período.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppCores.textoSecundario),
        ),
      );
    } else {
      final ordenado = mapa.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      corpo = LayoutBuilder(
        builder: (context, c) {
          final horizontal = c.maxWidth >= 360;

          final tamanho = math.max(
            90.0,
            horizontal
                ? math.min(c.maxHeight, c.maxWidth * 0.46)
                : math.min(c.maxWidth, c.maxHeight * 0.5),
          );

          final disponivel =
              horizontal ? c.maxHeight : (c.maxHeight - tamanho - 8);

          int linhas = (disponivel / 30).floor();
          if (linhas < 2) linhas = 2;
          if (linhas > 5) linhas = 5;

          final fatias = <MapEntry<String, double>>[];

          if (ordenado.length <= linhas) {
            fatias.addAll(ordenado);
          } else {
            fatias.addAll(ordenado.take(linhas - 1));

            final resto = ordenado
                .skip(linhas - 1)
                .fold<double>(0, (a, e) => a + e.value);

            fatias.add(MapEntry('Outras', resto));
          }

          final donut = SizedBox(
            width: tamanho,
            height: tamanho,
            child: CustomPaint(
              painter: _DonutPainter(
                valores: [for (final f in fatias) f.value],
                cores: _coresCategorias,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 11,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tamanho * 0.2,
                        ),
                        child: Text(
                          moedaBR(total),
                          style: const TextStyle(
                            color: AppCores.textoBranco,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

          final legenda = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < fatias.length; i++)
                _linhaLegenda(
                  fatias[i].key,
                  fatias[i].value,
                  (fatias[i].value / total) * 100,
                  _coresCategorias[i % _coresCategorias.length],
                ),
            ],
          );

          if (horizontal) {
            return Row(
              children: [
                donut,
                const SizedBox(width: 14),
                Expanded(child: Center(child: legenda)),
              ],
            );
          }

          return Column(
            children: [
              donut,
              const SizedBox(height: 8),
              Expanded(child: Center(child: legenda)),
            ],
          );
        },
      );
    }

    return _painel(
      titulo: 'Despesas por categoria',
      subtitulo: 'Distribuição das despesas no período.',
      icone: Icons.donut_large_rounded,
      corpo: corpo,
    );
  }

  Widget _linhaLegenda(String nome, double valor, double pct, Color cor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            moedaBR(valor),
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          SizedBox(
            width: 46,
            child: Text(
              '${pct.toStringAsFixed(1).replaceAll('.', ',')}%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppCores.textoCinza,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // PAINEL COM ABAS
  // ==========================================================

  Widget _painelAbas(bool fit) {
    const nomes = [
      'Últimas transações',
      'Próximas contas',
      'Ranking de despesas',
      'Meta do mês',
    ];

    final pills = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < nomes.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => setState(() => _aba = i),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _aba == i
                      ? AppCores.primaria
                      : Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _aba == i
                        ? AppCores.primaria
                        : AppCores.bordaEscura,
                  ),
                ),
                child: Text(
                  nomes[i],
                  style: TextStyle(
                    color: _aba == i
                        ? Colors.white
                        : AppCores.textoCinza,
                    fontWeight:
                        _aba == i ? FontWeight.bold : FontWeight.normal,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final corpo = LayoutBuilder(
      builder: (context, c) {
        Widget conteudo;

        if (_aba == 0) {
          int n = 5;

          if (fit) {
            n = ((c.maxHeight - 36) / _alturaLinha).floor();
            if (n < 1) n = 1;
            if (n > 8) n = 8;
          }

          return _tabelaTransacoes(n, c.maxWidth);
        }

        switch (_aba) {
          case 1:
            conteudo = ProximasContas(contas: proximasContas);
            break;
          case 2:
            conteudo = RankingDespesas(controller: financeiroController);
            break;
          default:
            conteudo = SaldoMeta(
              controller: financeiroController,
              metaMensal: _metaLucro,
            );
        }

        if (fit) {
          return SingleChildScrollView(child: conteudo);
        }

        return conteudo;
      },
    );

    final cabecalho = Row(
      children: [
        Expanded(child: pills),
        if (_aba == 0) ...[
          const SizedBox(width: 10),
          _botaoLink('Ver todas', _verTodasTransacoes),
        ],
      ],
    );

    final decoracao = BoxDecoration(
      gradient: AppCores.gradienteCard,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppCores.bordaEscura),
    );

    if (fit) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        decoration: decoracao,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            cabecalho,
            const SizedBox(height: 8),
            Expanded(child: ClipRect(child: corpo)),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: decoracao,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cabecalho,
          const SizedBox(height: 8),
          corpo,
        ],
      ),
    );
  }

  String _nomeOrigem(Transacao t) {
    switch (t.origem) {
      case 'os':
        return 'Ordem de Serviço';
      case 'gasto_tecnico':
        return 'Gasto técnico';
      case 'manual':
      case null:
        return 'Manual';
      default:
        return 'Automático';
    }
  }

  String _data(DateTime d) {
    final dia = d.day.toString().padLeft(2, '0');
    final mes = d.month.toString().padLeft(2, '0');
    return '$dia/$mes/${d.year}';
  }

  Widget _statusMini(String? status) {
    if (status == null || status.isEmpty) {
      return const Text(
        '—',
        style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
      );
    }

    final Color cor;

    switch (status) {
      case 'aprovado':
      case 'pago':
        cor = AppCores.receita;
        break;
      case 'rejeitado':
      case 'vencido':
        cor = AppCores.despesa;
        break;
      default:
        cor = Colors.orange;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status.toUpperCase(),
        maxLines: 1,
        style: TextStyle(
          color: cor,
          fontWeight: FontWeight.bold,
          fontSize: 10.5,
        ),
      ),
    );
  }

  Widget _tabelaTransacoes(int quantidade, double largura) {
    final lista = ultimasTransacoes.take(quantidade).toList();

    if (lista.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(
          child: Text(
            'Nenhuma transação neste período.',
            style: TextStyle(color: AppCores.textoSecundario),
          ),
        ),
      );
    }

    final tabela = largura >= 640;

    const estiloCab = TextStyle(
      color: AppCores.textoCinza,
      fontWeight: FontWeight.bold,
      fontSize: 12,
    );

    Widget cel(int flex, Widget filho, {Alignment al = Alignment.centerLeft}) {
      return Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Align(alignment: al, child: filho),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (tabela)
          SizedBox(
            height: 32,
            child: Row(
              children: [
                cel(30, const Text('Descrição', style: estiloCab)),
                cel(16, const Text('Categoria', style: estiloCab)),
                cel(16, const Text('Valor', style: estiloCab)),
                cel(14, const Text('Status', style: estiloCab)),
                cel(12, const Text('Data', style: estiloCab)),
                cel(16, const Text('Origem', style: estiloCab)),
              ],
            ),
          ),
        for (final t in lista)
          Container(
            height: _alturaLinha,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: AppCores.bordaEscura.withOpacity(0.6),
                ),
              ),
            ),
            child: tabela
                ? Row(
                    children: [
                      cel(
                        30,
                        Text(
                          t.descricao,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: t.origem == 'os'
                                ? AppCores.primaria
                                : AppCores.textoBranco,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      cel(
                        16,
                        Text(
                          t.categoria,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoCinza,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      cel(
                        16,
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${t.isReceita ? '' : '- '}${moedaBR(t.valor)}',
                            style: TextStyle(
                              color: t.isReceita
                                  ? AppCores.receita
                                  : AppCores.despesa,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                      cel(14, _statusMini(t.status)),
                      cel(
                        12,
                        Text(
                          _data(t.data),
                          style: const TextStyle(
                            color: AppCores.textoCinza,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      cel(
                        16,
                        Text(
                          _nomeOrigem(t),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoCinza,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.descricao,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppCores.textoBranco,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${t.categoria} · ${_data(t.data)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppCores.textoCinza,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${t.isReceita ? '+ ' : '- '}${moedaBR(t.valor)}',
                        style: TextStyle(
                          color: t.isReceita
                              ? AppCores.receita
                              : AppCores.despesa,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    );
  }
}

// ============================================================
// PINTORES
// ============================================================

class _SparklinePainter extends CustomPainter {
  final List<double> valores;
  final Color cor;

  _SparklinePainter(this.valores, this.cor);

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = valores.reduce(math.max);
    final minV = valores.reduce(math.min);
    final faixa = (maxV - minV) == 0 ? 1.0 : (maxV - minV);

    final path = Path();

    for (int i = 0; i < valores.length; i++) {
      final x = size.width * i / (valores.length - 1);
      final y = size.height - ((valores[i] - minV) / faixa) * size.height;

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = cor,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter antigo) =>
      antigo.valores != valores || antigo.cor != cor;
}

class _DonutPainter extends CustomPainter {
  final List<double> valores;
  final List<Color> cores;

  _DonutPainter({required this.valores, required this.cores});

  @override
  void paint(Canvas canvas, Size size) {
    final total = valores.fold<double>(0, (a, b) => a + b);

    if (total <= 0) return;

    final espessura = size.shortestSide * 0.16;

    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - espessura / 2,
    );

    double inicio = -math.pi / 2;

    for (int i = 0; i < valores.length; i++) {
      final varredura = (valores[i] / total) * 2 * math.pi;
      final folga = valores.length > 1 ? 0.04 : 0.0;

      canvas.drawArc(
        rect,
        inicio + folga / 2,
        math.max(0.0, varredura - folga),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = espessura
          ..strokeCap = StrokeCap.butt
          ..color = cores[i % cores.length],
      );

      inicio += varredura;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter antigo) =>
      antigo.valores != valores;
}

class _GraficoFluxoPainter extends CustomPainter {
  final List<PontoFluxo> pontos;
  final int mesDestaque;
  final int anoDestaque;

  _GraficoFluxoPainter({
    required this.pontos,
    required this.mesDestaque,
    required this.anoDestaque,
  });

  void _texto(
    Canvas canvas,
    String texto,
    Offset pos, {
    Color cor = AppCores.textoCinza,
    double tamanho = 11,
    bool direita = false,
    bool centro = false,
    FontWeight peso = FontWeight.normal,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: texto,
        style: TextStyle(color: cor, fontSize: tamanho, fontWeight: peso),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    double x = pos.dx;
    if (direita) x -= tp.width;
    if (centro) x -= tp.width / 2;

    tp.paint(canvas, Offset(x, pos.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (pontos.isEmpty) return;

    const margemEsq = 62.0;
    const margemBase = 22.0;
    const margemTopo = 8.0;

    final areaW = size.width - margemEsq;
    final areaH = size.height - margemBase - margemTopo;

    if (areaW <= 0 || areaH <= 0) return;

    double maxV = 0;

    for (final p in pontos) {
      maxV = math.max(maxV, math.max(p.entradas, p.saidas));
    }

    if (maxV <= 0) maxV = 1;

    // Teto "redondo" para o eixo.
    final magnitude = math.pow(10, (math.log(maxV) / math.ln10).floor());
    double teto = (maxV / magnitude).ceil() * magnitude.toDouble();
    if (teto < maxV) teto = maxV;

    const divisoes = 4;

    final linha = Paint()
      ..color = Colors.white.withOpacity(0.07)
      ..strokeWidth = 1;

    for (int i = 0; i <= divisoes; i++) {
      final y = margemTopo + areaH - (areaH * i / divisoes);

      canvas.drawLine(Offset(margemEsq, y), Offset(size.width, y), linha);

      _texto(
        canvas,
        moedaCurta(teto * i / divisoes),
        Offset(margemEsq - 8, y),
        direita: true,
        tamanho: 10.5,
      );
    }

    final slot = areaW / pontos.length;
    final larguraBarra = math.min(26.0, slot * 0.26);

    for (int i = 0; i < pontos.length; i++) {
      final p = pontos[i];
      final centro = margemEsq + slot * i + slot / 2;

      final destaque =
          p.inicio.month == mesDestaque && p.inicio.year == anoDestaque;

      void barra(double valor, double dx, List<Color> cores) {
        final h = (valor / teto) * areaH;

        if (h <= 0) return;

        final r = RRect.fromRectAndCorners(
          Rect.fromLTWH(
            centro + dx,
            margemTopo + areaH - h,
            larguraBarra,
            h,
          ),
          topLeft: const Radius.circular(5),
          topRight: const Radius.circular(5),
        );

        canvas.drawRRect(
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: destaque
                  ? cores
                  : [cores[0].withOpacity(0.7), cores[1].withOpacity(0.7)],
            ).createShader(r.outerRect),
        );
      }

      barra(
        p.entradas,
        -larguraBarra - 2,
        [AppCores.graficoAzul, AppCores.graficoRoxo],
      );

      barra(
        p.saidas,
        2,
        [AppCores.despesa, AppCores.despesa.withOpacity(0.55)],
      );

      _texto(
        canvas,
        p.rotulo,
        Offset(centro, size.height - margemBase / 2 + 2),
        centro: true,
        cor: destaque ? AppCores.textoBranco : AppCores.textoCinza,
        peso: destaque ? FontWeight.bold : FontWeight.normal,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GraficoFluxoPainter antigo) => true;
}
