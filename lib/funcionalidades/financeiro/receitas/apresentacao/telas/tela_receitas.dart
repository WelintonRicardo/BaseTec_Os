import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../compartilhado/layouts/layout_erp.dart';
import '../../../../../compartilhado/tema_cores.dart';
import '../../../aplicacao/lancamentos_controller.dart';
import '../../../dominio/modelos/lancamento_model.dart';
import '../../../widgets/modal_novo_lancamento.dart';
import '../../aplicacao/metas_receitas_controller.dart';
import '../../aplicacao/receitas_controller.dart';
import '../../dominio/modelos/resumo_receitas_model.dart';
import '../widgets/painel_desempenho_tecnicos.dart';
import '../widgets/painel_metas_receitas.dart';

/// Painel de Receitas.
///
/// Em telas largas e altas o painel inteiro cabe na janela (sem rolagem):
/// banner, filtro de período, indicadores, comparativo, resumo e ações
/// rápidas. Metas, desempenho por técnico e receitas manuais ficam em abas.
/// No celular (ou janela baixa) a tela empilha os blocos e rola.
class TelaReceitas extends StatefulWidget {
  const TelaReceitas({super.key});

  @override
  State<TelaReceitas> createState() => _TelaReceitasState();
}

class _TelaReceitasState extends State<TelaReceitas> {
  late final ReceitasController controller;
  late final MetasReceitasController metasController;

  int _aba = 0;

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

  static const List<String> _mesesCurtos = [
    'Jan',
    'Fev',
    'Mar',
    'Abr',
    'Mai',
    'Jun',
    'Jul',
    'Ago',
    'Set',
    'Out',
    'Nov',
    'Dez',
  ];

  // Índices das páginas na Central Financeira (LayoutErp).
  static const int _paginaDespesas = 3;
  static const int _paginaRecorrentes = 4;
  static const int _paginaRelatorios = 6;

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

  void _atualizarIndicadoresMetas() {
    // As metas só existem para períodos mensais e anuais.
    if (controller.periodicidade == 'dia') return;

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
  // FILTRO DE PERÍODO
  // ==========================================================

  void _alterarPeriodicidade(String periodicidade) {
    if (periodicidade == 'dia') {
      controller.selecionarIntervalo(
        inicio: controller.dataInicio,
        fim: controller.dataFim,
      );
    } else {
      controller.selecionarPeriodo(
        novaPeriodicidade: periodicidade,
        novaReferencia: controller.dataReferencia,
      );
    }

    _atualizarIndicadoresMetas();
  }

  void _alterarMes(int mes) {
    final referencia = controller.dataReferencia;

    controller.selecionarPeriodo(
      novaPeriodicidade: 'mensal',
      novaReferencia: DateTime(referencia.year, mes, 1),
    );

    _atualizarIndicadoresMetas();
  }

  void _alterarAno(int ano) {
    final referencia = controller.dataReferencia;

    controller.selecionarPeriodo(
      novaPeriodicidade: controller.periodicidade,
      novaReferencia: DateTime(ano, referencia.month, 1),
    );

    _atualizarIndicadoresMetas();
  }

  Future<void> _escolherData({required bool inicio}) async {
    final atual = inicio ? controller.dataInicio : controller.dataFim;

    final escolhida = await showDatePicker(
      context: context,
      initialDate: atual,
      firstDate: DateTime(2019),
      lastDate: DateTime(DateTime.now().year + 2, 12, 31),
      helpText: inicio ? 'Data inicial' : 'Data final',
    );

    if (escolhida == null || !mounted) return;

    var ini = inicio ? escolhida : controller.dataInicio;
    var fim = inicio ? controller.dataFim : escolhida;

    if (fim.isBefore(ini)) {
      if (inicio) {
        fim = ini;
      } else {
        ini = fim;
      }
    }

    controller.selecionarIntervalo(inicio: ini, fim: fim);

    _atualizarIndicadoresMetas();
  }

  // ==========================================================
  // DESCRIÇÕES
  // ==========================================================

  String get _descricaoPeriodo {
    final referencia = controller.dataReferencia;

    if (controller.periodicidade == 'dia') {
      return controller.descricaoPeriodo;
    }

    if (controller.periodicidade == 'anual') {
      return 'Ano ${referencia.year}';
    }

    return '${_meses[referencia.month - 1]} ${referencia.year}';
  }

  String get _descricaoPeriodoAnterior {
    final referencia = controller.dataReferencia;

    if (controller.periodicidade == 'dia') {
      return controller.descricaoPeriodoAnterior;
    }

    if (controller.periodicidade == 'anual') {
      return 'Ano ${referencia.year - 1}';
    }

    final anterior = DateTime(referencia.year, referencia.month - 1, 1);

    return '${_meses[anterior.month - 1]} ${anterior.year}';
  }

  /// Nome curto para legendas: "Dez/2026", "2026" ou "01/12/2026 a 15/12/2026".
  String _legenda({required bool anterior}) {
    final referencia = controller.dataReferencia;

    if (controller.periodicidade == 'dia') {
      return anterior
          ? controller.descricaoPeriodoAnterior
          : controller.descricaoPeriodo;
    }

    if (controller.periodicidade == 'anual') {
      return '${referencia.year - (anterior ? 1 : 0)}';
    }

    final data = anterior
        ? DateTime(referencia.year, referencia.month - 1, 1)
        : referencia;

    return '${_mesesCurtos[data.month - 1]}/${data.year}';
  }

  String get _tituloComparativo {
    switch (controller.periodicidade) {
      case 'anual':
        return 'Comparativo anual';
      case 'dia':
        return 'Comparativo do período';
      default:
        return 'Comparativo mensal';
    }
  }

  // ==========================================================
  // FORMATAÇÃO
  // ==========================================================

  String _inteiroComPontos(int valor) {
    final texto = valor.abs().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < texto.length; i++) {
      if (i > 0 && (texto.length - i) % 3 == 0) buffer.write('.');
      buffer.write(texto[i]);
    }

    return valor < 0 ? '-$buffer' : buffer.toString();
  }

  String _moeda(double valor) {
    final partes = valor.toStringAsFixed(2).split('.');

    return 'R\$ ${_inteiroComPontos(int.parse(partes[0]))},${partes[1]}';
  }

  String _moedaCurta(double valor) {
    return 'R\$ ${_inteiroComPontos(valor.round())}';
  }

  String _percentual(double? valor) {
    if (valor == null) return 'Sem base de comparação';

    final sinal = valor > 0 ? '+' : '';
    final formatado = valor.toStringAsFixed(1).replaceAll('.', ',');

    return '$sinal$formatado%';
  }

  Color _corVariacao(double? valor) {
    if (valor == null || valor == 0) return AppCores.textoSecundario;

    return valor > 0 ? AppCores.receita : AppCores.despesa;
  }

  IconData _iconeVariacao(double? valor) {
    if (valor == null || valor == 0) return Icons.remove_rounded;

    return valor > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded;
  }

  String _data(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  // ==========================================================
  // AÇÕES RÁPIDAS
  // ==========================================================

  void _abrirLancamento(TipoLancamento tipo) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return ModalNovoLancamento(
          tipoInicial: tipo,
          onSalvar: (LancamentoModel lancamento) async {
            await LancamentosController().adicionarLancamento(lancamento);

            if (mounted) await _carregarDados();
          },
        );
      },
    );
  }

  void _irPara(int pagina) {
    LayoutErp.irParaPagina(pagina);
  }

  // ==========================================================
  // TELA PRINCIPAL
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Container(
          decoration: const BoxDecoration(gradient: AppCores.gradienteFundo),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, c) {
                final largura = c.maxWidth;
                final altura = c.maxHeight.isFinite ? c.maxHeight : 0.0;

                // Cabe na janela (sem rolagem) quando há espaço de sobra.
                final fit = largura >= 980 && altura >= 560;
                final baixo = altura < 760;
                final mobile = largura < 600;

                final pad = mobile ? 14.0 : (baixo ? 16.0 : 24.0);

                final conteudo = _conteudo(
                  fit: fit,
                  baixo: baixo,
                  mobile: mobile,
                  largura: largura - pad * 2,
                );

                if (fit) {
                  return Padding(
                    padding: EdgeInsets.all(pad),
                    child: conteudo,
                  );
                }

                return SingleChildScrollView(
                  padding: EdgeInsets.all(pad),
                  child: conteudo,
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _conteudo({
    required bool fit,
    required bool baixo,
    required bool mobile,
    required double largura,
  }) {
    final resumo = controller.resumo;
    final gap = baixo ? 10.0 : 14.0;

    final aba = _abaAtual(
      resumo,
      fit: fit,
      baixo: baixo,
      mobile: mobile,
      largura: largura,
    );

    return Column(
      mainAxisSize: fit ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _banner(baixo: baixo, mobile: mobile),

        SizedBox(height: gap),

        _cardPeriodo(baixo: baixo, mobile: mobile, largura: largura),

        if (controller.carregando) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(minHeight: 3),
        ],

        if (controller.erro != null) ...[
          const SizedBox(height: 8),
          _avisoErro(controller.erro!),
        ],

        SizedBox(height: gap),

        _cabecalhoAbas(mobile: mobile || largura < 820),

        SizedBox(height: gap - 2),

        if (fit) Expanded(child: aba) else aba,

        SizedBox(height: gap),

        _acoesRapidas(baixo: baixo, mobile: mobile, largura: largura),
      ],
    );
  }

  // ==========================================================
  // BANNER
  // ==========================================================

  Widget _banner({required bool baixo, required bool mobile}) {
    final altura = mobile ? 74.0 : (baixo ? 66.0 : 92.0);

    return Container(
      height: altura,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.primaria.withOpacity(0.45)),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF0B1B45), Color(0xFF2B1A6B), Color(0xFF4A1D8F)],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            if (!mobile)
              Positioned(
                right: 18,
                top: 6,
                bottom: 0,
                width: 240,
                child: CustomPaint(painter: _BannerPainter()),
              ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: mobile ? 14 : 22),
              child: Row(
                children: [
                  Container(
                    width: altura * 0.62,
                    height: altura * 0.62,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(
                        colors: [AppCores.primaria, AppCores.secundaria],
                      ),
                    ),
                    child: Icon(
                      Icons.paid_rounded,
                      color: Colors.white,
                      size: altura * 0.34,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Controle de Receitas',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: mobile ? 19 : (baixo ? 21 : 27),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Acompanhe seu faturamento, recebimentos e o '
                          'desempenho do período.',
                          maxLines: mobile ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: mobile ? 11.5 : 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // CARD DE PERÍODO (Mensal | Anual | Dia)
  // ==========================================================

  Widget _cardPeriodo({
    required bool baixo,
    required bool mobile,
    required double largura,
  }) {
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

    final periodicidade = controller.periodicidade;

    final seletores = <Widget>[
      if (periodicidade == 'mensal') ...[
        _campoSelecao(
          titulo: 'Mês',
          valor: referencia.month,
          itens: List.generate(12, (i) => i + 1),
          descricao: (v) => _meses[v - 1],
          aoAlterar: _alterarMes,
          baixo: baixo,
        ),
        _campoSelecao(
          titulo: 'Ano',
          valor: referencia.year,
          itens: anos,
          descricao: (v) => v.toString(),
          aoAlterar: _alterarAno,
          baixo: baixo,
        ),
      ] else if (periodicidade == 'anual')
        _campoSelecao(
          titulo: 'Ano',
          valor: referencia.year,
          itens: anos,
          descricao: (v) => v.toString(),
          aoAlterar: _alterarAno,
          baixo: baixo,
        )
      else ...[
        _campoData(
          titulo: 'De',
          data: controller.dataInicio,
          aoTocar: () => _escolherData(inicio: true),
          baixo: baixo,
        ),
        _campoData(
          titulo: 'Até',
          data: controller.dataFim,
          aoTocar: () => _escolherData(inicio: false),
          baixo: baixo,
        ),
      ],
    ];

    final botaoAtualizar = SizedBox(
      height: baixo ? 40 : 44,
      child: FilledButton.icon(
        onPressed: controller.carregando ? null : _carregarDados,
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: const Text('Atualizar'),
        style: FilledButton.styleFrom(
          backgroundColor: AppCores.primaria,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );

    final titulo = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.calendar_month_rounded,
          color: AppCores.primaria,
          size: 22,
        ),
        const SizedBox(width: 10),
        Text(
          'Período de análise',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontSize: mobile ? 14 : 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );

    final estreito = largura < 900;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 14 : 18,
        vertical: baixo ? 8 : 12,
      ),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: estreito
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titulo,
                const SizedBox(height: 10),
                _seletorModo(),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final s in seletores)
                      SizedBox(
                        width: mobile
                            ? largura - 28
                            : math.max(160, (largura - 60) / 2),
                        child: s,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: botaoAtualizar),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: titulo,
                ),
                const SizedBox(width: 20),
                _seletorModo(),
                const SizedBox(width: 22),
                for (int i = 0; i < seletores.length; i++) ...[
                  Expanded(child: seletores[i]),
                  const SizedBox(width: 14),
                ],
                if (seletores.length == 1) const Spacer(),
                botaoAtualizar,
              ],
            ),
    );
  }

  Widget _seletorModo() {
    const modos = [
      ('mensal', 'Mensal'),
      ('anual', 'Anual'),
      ('dia', 'Dia'),
    ];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final m in modos)
            InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: () => _alterarPeriodicidade(m.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: controller.periodicidade == m.$1
                      ? const LinearGradient(
                          colors: [AppCores.primaria, Color(0xFF2563EB)],
                        )
                      : null,
                ),
                child: Text(
                  m.$2,
                  style: TextStyle(
                    color: controller.periodicidade == m.$1
                        ? Colors.white
                        : AppCores.textoSecundario,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _campoSelecao({
    required String titulo,
    required int valor,
    required List<int> itens,
    required String Function(int) descricao,
    required ValueChanged<int> aoAlterar,
    required bool baixo,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: baixo ? 38 : 42,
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
                color: AppCores.textoBranco,
              ),
              style: const TextStyle(color: AppCores.textoBranco, fontSize: 14),
              items: [
                for (final item in itens)
                  DropdownMenuItem<int>(
                    value: item,
                    child: Text(descricao(item)),
                  ),
              ],
              onChanged: (novo) {
                if (novo != null) aoAlterar(novo);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _campoData({
    required String titulo,
    required DateTime data,
    required VoidCallback aoTocar,
    required bool baixo,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: aoTocar,
          child: Container(
            height: baixo ? 38 : 42,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppCores.fundoEscuro,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.event_rounded,
                  size: 18,
                  color: AppCores.primaria,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _data(data),
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 14,
                    ),
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppCores.textoBranco,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // ABAS
  // ==========================================================

  static const List<String> _tituloAbas = [
    'Visão geral',
    'Metas e crescimento',
    'Desempenho por técnico',
    'Receitas manuais',
  ];

  static const List<String> _rotuloAbas = [
    'Visão geral',
    'Metas',
    'Técnicos',
    'Manuais',
  ];

  Widget _cabecalhoAbas({required bool mobile}) {
    final chips = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < _rotuloAbas.length; i++) ...[
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _aba = i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: _aba == i
                    ? AppCores.primaria.withOpacity(0.18)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _aba == i ? AppCores.primaria : AppCores.bordaEscura,
                ),
              ),
              child: Text(
                _rotuloAbas[i],
                style: TextStyle(
                  color: _aba == i
                      ? AppCores.primaria
                      : AppCores.textoSecundario,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          if (i != _rotuloAbas.length - 1) const SizedBox(width: 8),
        ],
      ],
    );

    final titulo = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.bar_chart_rounded, color: AppCores.primaria, size: 24),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tituloAbas[_aba],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Dados referentes a $_descricaoPeriodo.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (mobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titulo,
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: chips,
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: titulo),
        chips,
      ],
    );
  }

  Widget _abaAtual(
    ResumoReceitasModel resumo, {
    required bool fit,
    required bool baixo,
    required bool mobile,
    required double largura,
  }) {
    switch (_aba) {
      case 1:
        return _rolavel(fit, _abaMetas());
      case 2:
        return _rolavel(fit, _abaTecnicos());
      case 3:
        return _rolavel(fit, _abaManuais(resumo));
      default:
        return _abaVisaoGeral(
          resumo,
          fit: fit,
          baixo: baixo,
          largura: largura,
        );
    }
  }

  Widget _rolavel(bool fit, Widget filho) {
    if (!fit) return filho;

    return SingleChildScrollView(child: filho);
  }

  // ----------------------------------------------------------
  // ABA: VISÃO GERAL
  // ----------------------------------------------------------

  Widget _abaVisaoGeral(
    ResumoReceitasModel resumo, {
    required bool fit,
    required bool baixo,
    required double largura,
  }) {
    final cards = <Widget>[
      _cardIndicador(
        titulo: 'Serviços concluídos',
        valor: _moeda(resumo.valorServicosConcluidos),
        detalhe: '${resumo.quantidadeOSConcluidas} ordens concluídas',
        icone: Icons.handyman_rounded,
        cor: AppCores.primaria,
        baixo: baixo,
      ),
      _cardIndicador(
        titulo: 'Total recebido',
        valor: _moeda(resumo.totalRecebido),
        detalhe: '${resumo.quantidadeOSRecebidas} recebimentos de OS',
        icone: Icons.payments_rounded,
        cor: AppCores.receita,
        baixo: baixo,
      ),
      _cardIndicador(
        titulo: 'Receitas manuais',
        valor: _moeda(resumo.valorReceitasManuais),
        detalhe: '${resumo.quantidadeReceitasManuais} lançamentos',
        icone: Icons.add_card_rounded,
        cor: AppCores.graficoAzul,
        baixo: baixo,
      ),
      _cardIndicador(
        titulo: 'Receitas pendentes',
        valor: _moeda(resumo.valorReceitasManuaisPendentes),
        detalhe: 'Aguardando recebimento',
        icone: Icons.pending_actions_rounded,
        cor: AppCores.alerta,
        baixo: baixo,
      ),
    ];

    final grafico = _cardGrafico(resumo, fit: fit);
    final resumoPeriodo = _cardResumoPeriodo(resumo, baixo: baixo);

    if (fit) {
      return Column(
        children: [
          SizedBox(
            height: baixo ? 104 : 124,
            child: Row(
              children: [
                for (int i = 0; i < cards.length; i++) ...[
                  Expanded(child: cards[i]),
                  if (i != cards.length - 1) const SizedBox(width: 14),
                ],
              ],
            ),
          ),
          SizedBox(height: baixo ? 10 : 14),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: grafico),
                const SizedBox(width: 14),
                Expanded(flex: 2, child: resumoPeriodo),
              ],
            ),
          ),
        ],
      );
    }

    final umaColuna = largura < 430;
    final larguraCard = umaColuna ? largura : (largura - 12) / 2;
    final doisBlocos = largura >= 700;

    return Column(
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final card in cards)
              SizedBox(width: larguraCard, height: 118, child: card),
          ],
        ),
        const SizedBox(height: 14),
        if (doisBlocos)
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 3, child: SizedBox(height: 300, child: grafico)),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: SizedBox(height: 300, child: resumoPeriodo)),
            ],
          )
        else ...[
          SizedBox(height: 320, child: grafico),
          const SizedBox(height: 14),
          SizedBox(height: 250, child: resumoPeriodo),
        ],
      ],
    );
  }

  Widget _cardIndicador({
    required String titulo,
    required String valor,
    required String detalhe,
    required IconData icone,
    required Color cor,
    required bool baixo,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: baixo ? 8 : 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cor.withOpacity(0.35)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cor.withOpacity(0.20), AppCores.cardEscuro],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 0,
            bottom: 0,
            width: 96,
            height: 38,
            child: Opacity(
              opacity: 0.55,
              child: CustomPaint(painter: _SparklinePainter(cor)),
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: cor.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icone, color: cor, size: 15),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: baixo ? 3 : 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  valor,
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: baixo ? 21 : 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detalhe,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cardGrafico(ResumoReceitasModel resumo, {required bool fit}) {
    final atual = _legenda(anterior: false);
    final anterior = _legenda(anterior: true);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: LayoutBuilder(
        builder: (context, cc) {
          final largo = cc.maxWidth >= 540;

          final legendas = [
            _legendaItem(AppCores.graficoAzul, atual),
            _legendaItem(AppCores.graficoRoxo, anterior),
          ];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.bar_chart_rounded,
                    color: AppCores.primaria,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _tituloComparativo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoBranco,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Comparativo entre $_descricaoPeriodo '
                          'e $_descricaoPeriodoAnterior.',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (largo) ...[
                    legendas[0],
                    const SizedBox(width: 8),
                    legendas[1],
                  ],
                ],
              ),
              if (!largo) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 6, children: legendas),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    return CustomPaint(
                      size: Size(c.maxWidth, c.maxHeight),
                      painter: _GraficoBarrasPainter(
                        grupos: [
                          (
                            rotulo: 'Faturamento',
                            atual: resumo.valorServicosConcluidosMesAtual,
                            anterior:
                                resumo.valorServicosConcluidosMesAnterior,
                          ),
                          (
                            rotulo: 'Recebimentos',
                            atual: resumo.valorRecebidoOSMesAtual,
                            anterior: resumo.valorRecebidoOSMesAnterior,
                          ),
                        ],
                        moeda: _moeda,
                        moedaCurta: _moedaCurta,
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _legendaItem(Color cor, String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardResumoPeriodo(ResumoReceitasModel resumo, {required bool baixo}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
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
                Icons.layers_rounded,
                color: AppCores.primaria,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Resumo do período',
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Resultados financeiros de $_descricaoPeriodo.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _linhaResumo(
              titulo: 'Faturamento',
              descricao: 'OS concluídas no período',
              valor: _moeda(resumo.valorServicosConcluidosMesAtual),
              subtitulo:
                  '${resumo.quantidadeOSConcluidasMesAtual} OS no período',
              variacao: resumo.variacaoFaturamentoPercentual,
              icone: Icons.trending_up_rounded,
              baixo: baixo,
            ),
          ),
          Container(height: 1, color: AppCores.bordaEscura),
          Expanded(
            child: _linhaResumo(
              titulo: 'Recebimentos',
              descricao: 'Valores recebidos de OS no período',
              valor: _moeda(resumo.valorRecebidoOSMesAtual),
              subtitulo:
                  '${resumo.quantidadeOSRecebidasMesAtual} recebimentos',
              variacao: resumo.variacaoRecebimentosPercentual,
              icone: Icons.account_balance_wallet_rounded,
              baixo: baixo,
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaResumo({
    required String titulo,
    required String descricao,
    required String valor,
    required String subtitulo,
    required double? variacao,
    required IconData icone,
    required bool baixo,
  }) {
    final corVar = _corVariacao(variacao);

    return Row(
      children: [
        Container(
          width: baixo ? 38 : 46,
          height: baixo ? 38 : 46,
          decoration: BoxDecoration(
            color: AppCores.receita.withOpacity(0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icone, color: AppCores.receita, size: baixo ? 19 : 23),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                descricao,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Icon(_iconeVariacao(variacao), color: corVar, size: 14),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      variacao == null
                          ? _percentual(variacao)
                          : '${_percentual(variacao)} vs período anterior',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: corVar,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                valor,
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: baixo ? 17 : 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitulo,
              style: const TextStyle(
                color: AppCores.receita,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // ABA: METAS
  // ----------------------------------------------------------

  Widget _abaMetas() {
    if (controller.periodicidade == 'dia') {
      return _caixaInfo(
        'As metas de crescimento valem para períodos mensais e anuais. '
        'Selecione "Mensal" ou "Anual" no filtro para acompanhá-las.',
      );
    }

    return PainelMetasReceitas(controller: metasController);
  }

  // ----------------------------------------------------------
  // ABA: TÉCNICOS
  // ----------------------------------------------------------

  Widget _abaTecnicos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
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
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: controller.tecnicoSelecionadoId,
                isExpanded: true,
                dropdownColor: AppCores.fundoEscuro,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppCores.fundoEscuro,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppCores.bordaEscura),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppCores.bordaEscura),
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
                  ...controller.desempenhoPorTecnico.map((tecnico) {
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
        const SizedBox(height: 14),
        PainelDesempenhoTecnicos(
          tecnicos: controller.desempenhoPorTecnicoFiltrado,
          formatarMoeda: _moeda,
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // ABA: RECEITAS MANUAIS
  // ----------------------------------------------------------

  Widget _abaManuais(ResumoReceitasModel resumo) {
    return Column(
      children: [
        _cardReceitasManuais(resumo),
        const SizedBox(height: 14),
        _avisoPeriodo(),
      ],
    );
  }

  Widget _cardReceitasManuais(ResumoReceitasModel resumo) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        children: [
          _linhaValor(
            'Receitas registradas',
            _moeda(resumo.valorReceitasManuais),
            AppCores.textoBranco,
          ),
          const SizedBox(height: 16),
          _linhaValor(
            'Já recebidas',
            _moeda(resumo.valorReceitasManuaisRecebidas),
            AppCores.receita,
          ),
          const SizedBox(height: 16),
          _linhaValor(
            'Pendentes',
            _moeda(resumo.valorReceitasManuaisPendentes),
            AppCores.alerta,
          ),
          const SizedBox(height: 16),
          _linhaValor(
            'Canceladas',
            _moeda(resumo.valorReceitasManuaisCanceladas),
            AppCores.textoSecundario,
          ),
        ],
      ),
    );
  }

  Widget _linhaValor(String titulo, String valor, Color cor) {
    return Row(
      children: [
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 13,
            ),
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

  Widget _caixaInfo(String texto) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.primaria.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.primaria.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, color: AppCores.primaria),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _avisoPeriodo() {
    return _caixaInfo(
      'O faturamento considera a data real de conclusão das ordens de '
      'serviço. Os recebimentos de OS consideram a data de recebimento '
      'registrada. As receitas manuais consideram a data do lançamento. '
      'Ordens sem data de conclusão não entram nos comparativos por período.',
    );
  }

  Widget _avisoErro(String erro) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.despesa.withOpacity(0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.despesa.withOpacity(0.35)),
      ),
      child: Text(
        'Não foi possível carregar as receitas: $erro',
        style: const TextStyle(color: AppCores.textoBranco, fontSize: 12),
      ),
    );
  }

  // ==========================================================
  // AÇÕES RÁPIDAS
  // ==========================================================

  Widget _acoesRapidas({
    required bool baixo,
    required bool mobile,
    required double largura,
  }) {
    final botoes = <Widget>[
      _botaoAcao(
        icone: Icons.add_rounded,
        rotulo: 'Novo lançamento',
        cor: AppCores.primaria,
        baixo: baixo,
        aoTocar: () => _abrirLancamento(TipoLancamento.receita),
      ),
      _botaoAcao(
        icone: Icons.receipt_long_rounded,
        rotulo: 'Registrar receita',
        cor: AppCores.receita,
        baixo: baixo,
        aoTocar: () => _abrirLancamento(TipoLancamento.receita),
      ),
      _botaoAcao(
        icone: Icons.outbox_rounded,
        rotulo: 'Registrar despesa',
        cor: AppCores.despesa,
        baixo: baixo,
        aoTocar: () => _abrirLancamento(TipoLancamento.despesa),
      ),
      _botaoAcao(
        icone: Icons.autorenew_rounded,
        rotulo: 'Nova recorrência',
        cor: AppCores.graficoRoxo,
        baixo: baixo,
        aoTocar: () => _irPara(_paginaRecorrentes),
      ),
      _botaoAcao(
        icone: Icons.bar_chart_rounded,
        rotulo: 'Ver relatórios',
        cor: AppCores.graficoAzul,
        baixo: baixo,
        aoTocar: () => _irPara(_paginaRelatorios),
      ),
    ];

    final mostrarTitulo = largura >= 1150;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: mobile ? 12 : 18,
        vertical: baixo ? 8 : 12,
      ),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: largura < 760
          ? Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final b in botoes)
                  SizedBox(
                    width: math.max(120, (largura - 24 - 10) / 2),
                    child: b,
                  ),
              ],
            )
          : Row(
              children: [
                if (mostrarTitulo) ...[
                  const Icon(
                    Icons.bolt_rounded,
                    color: AppCores.primaria,
                    size: 30,
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Ações rápidas',
                        style: TextStyle(
                          color: AppCores.textoBranco,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Principais funções do financeiro.',
                        style: TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 20),
                ],
                for (int i = 0; i < botoes.length; i++) ...[
                  Expanded(child: botoes[i]),
                  if (i != botoes.length - 1) const SizedBox(width: 10),
                ],
              ],
            ),
    );
  }

  Widget _botaoAcao({
    required IconData icone,
    required String rotulo,
    required Color cor,
    required bool baixo,
    required VoidCallback aoTocar,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: aoTocar,
      child: Container(
        height: baixo ? 44 : 52,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: cor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cor.withOpacity(0.45)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: cor.withOpacity(0.22),
                shape: BoxShape.circle,
              ),
              child: Icon(icone, color: cor, size: 16),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  rotulo,
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// DESENHOS
// ============================================================

typedef _GrupoBarras = ({String rotulo, double atual, double anterior});

class _GraficoBarrasPainter extends CustomPainter {
  _GraficoBarrasPainter({
    required this.grupos,
    required this.moeda,
    required this.moedaCurta,
  });

  final List<_GrupoBarras> grupos;
  final String Function(double) moeda;
  final String Function(double) moedaCurta;

  static const Color _azulTopo = Color(0xFF38BDF8);
  static const Color _azulBase = Color(0xFF2563EB);
  static const Color _roxoTopo = Color(0xFFA855F7);
  static const Color _roxoBase = Color(0xFF6D28D9);

  double _passoBonito(double bruto) {
    if (bruto <= 0) return 1;

    final potencia = math.pow(10, (math.log(bruto) / math.ln10).floor());

    for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (m * potencia >= bruto) return m * potencia.toDouble();
    }

    return 10 * potencia.toDouble();
  }

  void _texto(
    Canvas canvas,
    String texto,
    Offset ponto, {
    required TextStyle estilo,
    TextAlign alinhar = TextAlign.center,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: texto, style: estilo),
      textDirection: TextDirection.ltr,
      textAlign: alinhar,
    )..layout();

    final dx = alinhar == TextAlign.right
        ? ponto.dx - tp.width
        : ponto.dx - tp.width / 2;

    tp.paint(canvas, Offset(dx, ponto.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 120 || size.height < 80) return;

    const esquerda = 66.0;
    const rodape = 24.0;
    const topo = 20.0;

    final area = Rect.fromLTRB(
      esquerda,
      topo,
      size.width - 6,
      size.height - rodape,
    );

    var maior = 0.0;

    for (final g in grupos) {
      maior = math.max(maior, math.max(g.atual, g.anterior));
    }

    final passo = _passoBonito(maior <= 0 ? 1 : maior / 4);
    final valorTopo = passo * 4;

    final linha = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..strokeWidth = 1;

    const estiloEixo = TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5);

    for (int i = 0; i <= 4; i++) {
      final y = area.bottom - area.height * i / 4;

      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), linha);

      _texto(
        canvas,
        moedaCurta(passo * i),
        Offset(esquerda - 8, y - 7),
        estilo: estiloEixo,
        alinhar: TextAlign.right,
      );
    }

    final larguraGrupo = area.width / grupos.length;
    final larguraBarra = math.min(larguraGrupo * 0.26, 84.0);
    const folga = 12.0;
    final compacto = larguraBarra < 72;

    for (int i = 0; i < grupos.length; i++) {
      final g = grupos[i];
      final centro = area.left + larguraGrupo * (i + 0.5);

      void barra(double valor, double x0, Color topoCor, Color baseCor) {
        var altura = area.height * (valorTopo <= 0 ? 0 : valor / valorTopo);

        if (valor > 0 && altura < 3) altura = 3;

        final r = RRect.fromRectAndCorners(
          Rect.fromLTWH(x0, area.bottom - altura, larguraBarra, altura),
          topLeft: const Radius.circular(8),
          topRight: const Radius.circular(8),
        );

        canvas.drawRRect(
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [topoCor, baseCor],
            ).createShader(r.outerRect),
        );

        _texto(
          canvas,
          compacto ? moedaCurta(valor) : moeda(valor),
          Offset(x0 + larguraBarra / 2, math.max(0, r.top - 16)),
          estilo: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
          ),
        );
      }

      barra(g.atual, centro - folga / 2 - larguraBarra, _azulTopo, _azulBase);
      barra(g.anterior, centro + folga / 2, _roxoTopo, _roxoBase);

      _texto(
        canvas,
        g.rotulo,
        Offset(centro, area.bottom + 6),
        estilo: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GraficoBarrasPainter antigo) => true;
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.cor);

  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    const pontos = [0.85, 0.70, 0.78, 0.50, 0.58, 0.28, 0.12];

    final caminho = Path();

    for (int i = 0; i < pontos.length; i++) {
      final x = size.width * i / (pontos.length - 1);
      final y = size.height * pontos[i];

      if (i == 0) {
        caminho.moveTo(x, y);
      } else {
        final xa = size.width * (i - 1) / (pontos.length - 1);
        final ya = size.height * pontos[i - 1];
        final meio = (xa + x) / 2;

        caminho.cubicTo(meio, ya, meio, y, x, y);
      }
    }

    final area = Path.from(caminho)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [cor.withOpacity(0.35), cor.withOpacity(0.0)],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      caminho,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = cor,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter antigo) => antigo.cor != cor;
}

class _BannerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const alturas = [0.30, 0.48, 0.68, 0.92];
    final larguraBarra = size.width * 0.13;

    for (int i = 0; i < alturas.length; i++) {
      final h = size.height * alturas[i] * 0.85;
      final x = size.width * 0.42 + i * (larguraBarra + 8);

      final r = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, size.height - h, larguraBarra, h),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );

      canvas.drawRRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF38BDF8), Color(0xFF6D28D9)],
          ).createShader(r.outerRect),
      );
    }

    final seta = Path()
      ..moveTo(size.width * 0.05, size.height * 0.80)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.65,
        size.width * 0.98,
        size.height * 0.05,
      );

    canvas.drawPath(
      seta,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF60A5FA),
    );
  }

  @override
  bool shouldRepaint(covariant _BannerPainter antigo) => false;
}
