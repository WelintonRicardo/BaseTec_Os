import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/widgets/config_blocos.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/widgets/operacao_base.dart';
import '../dados/margem_repositorio.dart';
import 'tela_custos_tecnico.dart';

/// Formata valores em reais: R$ 1.234,56
String moedaMargem(double v) {
  final neg = v < 0;
  final p = v.abs().toStringAsFixed(2).split('.');
  final inteiro = p[0];
  final b = StringBuffer();
  for (var i = 0; i < inteiro.length; i++) {
    if (i > 0 && (inteiro.length - i) % 3 == 0) b.write('.');
    b.write(inteiro[i]);
  }
  return '${neg ? '-' : ''}R\$ $b,${p[1]}';
}

String _pct(double? v) => v == null ? '--' : '${v.toStringAsFixed(0)}%';

String _dia(DateTime? d) => d == null
    ? ''
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

/// Cor e rótulo da saúde financeira de uma OS ou grupo.
(Color, String) _faixa(double lucro, double? margem, {bool semCustos = false}) {
  if (semCustos) return (AppCores.textoSecundario, 'Faltam custos');
  if (lucro < 0) return (Colors.redAccent, 'Prejuízo');
  if (margem == null) return (AppCores.textoCinza, 'Sem valor');
  if (margem < MargemFaixas.baixa) return (Colors.redAccent, 'Margem baixa');
  if (margem < MargemFaixas.boa) return (AppCores.alerta, 'Margem média');
  return (AppCores.concluido, 'Margem boa');
}

enum _Periodo { mes, mesPassado, dias30, outro }

class TelaMargemOs extends StatefulWidget {
  /// Quando informado, mostra só as OS deste técnico.
  final String? tecnicoId;
  final String? tecnicoNome;

  const TelaMargemOs({super.key, this.tecnicoId, this.tecnicoNome});

  @override
  State<TelaMargemOs> createState() => _TelaMargemOsState();
}

class _TelaMargemOsState extends State<TelaMargemOs>
    with SingleTickerProviderStateMixin {
  late final TabController _abas =
      TabController(length: _porTecnico ? 2 : 3, vsync: this)
    ..addListener(() {
      if (!_abas.indexIsChanging) setState(() {});
    });

  bool get _porTecnico => widget.tecnicoId != null;
  bool _semCustosTecnico = false;

  _Periodo _periodo = _Periodo.mes;
  late DateTime _ini;
  late DateTime _fim;

  bool _carregando = true;
  String? _erro;
  List<MargemOs> _lista = [];

  double _custoHora = 0;
  String? _empresaId;

  String _filtro = 'todas'; // todas | prejuizo | baixa
  final Set<int> _abertas = {};

  @override
  void initState() {
    super.initState();
    _definirPeriodo(_Periodo.mes, carregar: false);
    _carregarCusto();
    _carregar();
  }

  @override
  void dispose() {
    _abas.dispose();
    super.dispose();
  }

  void _definirPeriodo(_Periodo p, {bool carregar = true}) {
    final hoje = DateUtils.dateOnly(DateTime.now());

    switch (p) {
      case _Periodo.mes:
        _ini = DateTime(hoje.year, hoje.month, 1);
        _fim = hoje;
        break;
      case _Periodo.mesPassado:
        _ini = DateTime(hoje.year, hoje.month - 1, 1);
        _fim = DateTime(hoje.year, hoje.month, 0);
        break;
      case _Periodo.dias30:
        _ini = hoje.subtract(const Duration(days: 29));
        _fim = hoje;
        break;
      case _Periodo.outro:
        break;
    }

    _periodo = p;
    if (carregar) _carregar();
  }

  Future<void> _escolherPeriodo() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _ini, end: _fim),
      helpText: 'Escolha o período',
    );
    if (r == null) return;
    _ini = r.start;
    _fim = r.end;
    _definirPeriodo(_Periodo.outro);
  }

  Future<void> _carregarCusto() async {
    try {
      if (_porTecnico) {
        final c = await MargemRepositorio.carregarCustosTecnico(
            widget.tecnicoId!);
        if (!mounted) return;
        setState(() => _semCustosTecnico = c == null);
        return;
      }

      final (id, v) = await MargemRepositorio.carregarCustoHora();
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _custoHora = v;
      });
    } catch (_) {}
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final l = await MargemRepositorio.buscar(_ini, _fim,
          tecnicoId: widget.tecnicoId);
      if (!mounted) return;
      setState(() {
        _lista = l;
        _carregando = false;
        _abertas.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = MargemRepositorio.erro(e);
        _carregando = false;
      });
    }
  }

  Future<void> _abrirCustosTecnico() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TelaCustosTecnico(
          tecnicoId: widget.tecnicoId!,
          nome: widget.tecnicoNome ?? 'Técnico',
        ),
      ),
    );
    if (!mounted) return;
    await _carregarCusto();
    await _carregar();
  }

  Future<void> _informarCustoHora() async {
    if (_porTecnico) return _abrirCustosTecnico();
    final ctrl = TextEditingController(
      text: _custoHora == 0
          ? ''
          : _custoHora.toStringAsFixed(2).replaceAll('.', ','),
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Custo padrão da hora',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Valor usado para os técnicos que ainda não têm custos '
                'cadastrados. Para definir salário, valor por hora ou por km '
                'de cada um, abra o técnico e toque em "Custos do técnico". '
                'Deixe vazio para não considerar.',
                style: TextStyle(
                    color: AppCores.textoSecundario, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9,\.]')),
                ],
                style: const TextStyle(color: AppCores.textoPrincipal),
                decoration: OperacaoBase.deco('Custo por hora', sufixo: 'R\$/h'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Salvar')),
        ],
      ),
    );

    final texto = ctrl.text.trim().replaceAll(',', '.');
    Future.delayed(const Duration(milliseconds: 500), ctrl.dispose);
    if (ok != true || !mounted) return;

    final v = texto.isEmpty ? 0.0 : double.tryParse(texto);
    if (v == null || v < 0 || v > 5000) {
      OperacaoBase.aviso(context, 'Valor inválido (0 a 5000).');
      return;
    }

    try {
      final id = _empresaId ?? await OperacaoBase.empresaId();
      await MargemRepositorio.salvarCustoHora(id, v);
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _custoHora = v;
      });
      await _carregar();
    } catch (e) {
      if (!mounted) return;
      OperacaoBase.aviso(context, 'Erro ao salvar: ${MargemRepositorio.erro(e)}');
    }
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        title: Text(_porTecnico ? 'Margem · ${widget.tecnicoNome ?? 'Técnico'}' : 'Margem por OS'),
        actions: [
          IconButton(
            tooltip: _porTecnico ? 'Custos do técnico' : 'Custo padrão da hora',
            onPressed: _informarCustoHora,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _carregar,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: _conteudo(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _conteudo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeroConfig(
          icone: Icons.trending_up_rounded,
          titulo: _porTecnico
              ? 'Resultado de ${widget.tecnicoNome ?? 'técnico'}'
              : 'Quanto cada OS realmente deixou',
          descricao:
              'Descubra quais atendimentos dão lucro, quais dão pouco e quais '
              'dão prejuízo, para ajustar preço e tempo e ganhar mais.',
        ),
        const SizedBox(height: 14),
        _periodos(),
        const SizedBox(height: 14),
        if (_carregando)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 60),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_erro != null)
          _caixaErro()
        else if (_lista.isEmpty)
          _vazio()
        else ...[
          _resumoCards(),
          const SizedBox(height: 14),
          _insight(),
          if (_porTecnico ? _semCustosTecnico : _custoHora == 0) ...[
            const SizedBox(height: 10),
            _avisoCustoHora(),
          ],
          const SizedBox(height: 16),
          _abasBarra(),
          const SizedBox(height: 14),
          if (_abas.index == 0) _abaOs(),
          if (_abas.index == 1) _abaGrupos(porTecnico: false),
          if (_abas.index == 2 && !_porTecnico) _abaGrupos(porTecnico: true),
          const SizedBox(height: 16),
          _legenda(),
        ],
      ],
    );
  }

  Widget _periodos() {
    Widget chip(_Periodo p, String t) => ChoiceChip(
          label: Text(t),
          selected: _periodo == p,
          onSelected: (_) {
            if (p == _Periodo.outro) {
              _escolherPeriodo();
            } else {
              _definirPeriodo(p);
            }
          },
        );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        chip(_Periodo.mes, 'Este mês'),
        chip(_Periodo.mesPassado, 'Mês passado'),
        chip(_Periodo.dias30, 'Últimos 30 dias'),
        chip(_Periodo.outro,
            _periodo == _Periodo.outro ? '${_dia(_ini)} a ${_dia(_fim)}' : 'Outro período'),
      ],
    );
  }

  Widget _caixaErro() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.redAccent.withValues(alpha: 0.35)),
        ),
        child: Text(_erro!,
            style: const TextStyle(color: AppCores.textoPrincipal, height: 1.4)),
      );

  Widget _vazio() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: const Column(
          children: [
            Icon(Icons.insights_rounded, size: 44, color: AppCores.textoCinza),
            SizedBox(height: 12),
            Text('Nenhuma OS concluída neste período',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w700,
                    fontSize: 15)),
            SizedBox(height: 6),
            Text(
              'Conforme os atendimentos forem concluídos, o lucro de cada um '
              'aparece aqui. Tente outro período acima.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: AppCores.textoSecundario, fontSize: 13, height: 1.4),
            ),
          ],
        ),
      );

  // ---------------------------------------------------------------- resumo

  Widget _resumoCards() {
    final r = ResumoMargem.de(_lista);
    final falta = r.semCustos;
    final (corM, _) = _faixa(r.lucro, r.margem, semCustos: falta);

    final cards = [
      _cartaoNumero(Icons.attach_money_rounded, 'Receita', moedaMargem(r.receita),
          AppCores.primaria, '${r.quantidade} OS'),
      _cartaoNumero(Icons.shopping_cart_outlined, 'Custos',
          falta ? 'Não informados' : moedaMargem(r.custo),
          AppCores.alerta, 'km, gastos e horas'),
      _cartaoNumero(Icons.savings_outlined, 'Lucro',
          falta ? '--' : moedaMargem(r.lucro),
          falta
              ? AppCores.textoSecundario
              : r.lucro < 0
                  ? Colors.redAccent
                  : AppCores.concluido,
          falta
              ? 'informe os custos'
              : r.lucroPorHora == null
                  ? 'no período'
                  : '${moedaMargem(r.lucroPorHora!)} por hora'),
      _cartaoNumero(Icons.percent_rounded, 'Margem',
          falta ? '--' : _pct(r.margem), corM,
          falta ? 'informe os custos' : 'do que entrou'),
    ];

    return LayoutBuilder(builder: (context, c) {
      final colunas = c.maxWidth >= 760 ? 4 : 2;
      final largura = (c.maxWidth - (colunas - 1) * 10) / colunas;

      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [for (final w in cards) SizedBox(width: largura, child: w)],
      );
    });
  }

  Widget _cartaoNumero(
      IconData ic, String rotulo, String valor, Color cor, String sub) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(ic, size: 18, color: cor),
            const SizedBox(width: 6),
            Text(rotulo,
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontSize: 12.5)),
          ]),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valor,
                style: TextStyle(
                    color: cor, fontSize: 22, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 2),
          Text(sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _insight() {
    final r = ResumoMargem.de(_lista);
    final problema = r.prejuizo + r.margemBaixa;
    final semCusto = _lista.where((o) => o.semCustos).length;

    final tudoCerto = problema == 0 && semCusto == 0;
    final cor = tudoCerto ? AppCores.concluido : AppCores.alerta;
    final texto = r.semCustos
        ? 'Faltam os custos para calcular o lucro. Informe quanto custa a hora '
            'de cada técnico e o km, e lance os gastos de cada OS.'
        : problema == 0
        ? semCusto > 0
            ? '$semCusto de ${r.quantidade} OS estão sem nenhum custo lançado. '
                'O lucro real pode ser menor que o mostrado.'
            : 'Ótimo! Nenhuma OS deste período deu prejuízo ou margem baixa.'
        : '${r.prejuizo > 0 ? '${r.prejuizo} OS deram prejuízo' : ''}'
            '${r.prejuizo > 0 && r.margemBaixa > 0 ? ' e ' : ''}'
            '${r.margemBaixa > 0 ? '${r.margemBaixa} tiveram margem baixa' : ''}. '
            'Veja na lista abaixo e reveja o preço ou o tempo desses serviços.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            tudoCerto
                ? Icons.check_circle_outline_rounded
                : Icons.warning_amber_rounded,
            color: cor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(texto,
                style: const TextStyle(
                    color: AppCores.textoPrincipal, fontSize: 13, height: 1.35)),
          ),
          if (problema > 0)
            TextButton(
              onPressed: () => setState(() {
                _abas.index = 0;
                _filtro = r.prejuizo > 0 ? 'prejuizo' : 'baixa';
              }),
              child: const Text('Ver'),
            ),
        ],
      ),
    );
  }

  Widget _avisoCustoHora() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.primaria.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.primaria.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              color: AppCores.primaria, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _porTecnico
                  ? 'Informe quanto você paga a este técnico (por hora ou '
                      'salário, e por km) para a margem ficar fiel.'
                  : 'Para uma margem mais fiel, informe o custo da hora de '
                      'cada técnico (abra o técnico > Custos do técnico) ou '
                      'defina um valor padrão aqui.',
              style: TextStyle(
                  color: AppCores.textoSecundario, fontSize: 12.5, height: 1.35),
            ),
          ),
          TextButton(
            onPressed: _informarCustoHora,
            child: const Text('Informar'),
          ),
        ],
      ),
    );
  }

  Widget _abasBarra() {
    return Container(
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: TabBar(
        controller: _abas,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: AppCores.primaria,
          borderRadius: BorderRadius.circular(12),
        ),
        labelColor: Colors.white,
        unselectedLabelColor: AppCores.textoSecundario,
        dividerColor: Colors.transparent,
        tabs: [
          const Tab(text: 'Por OS'),
          const Tab(text: 'Por serviço'),
          if (!_porTecnico) const Tab(text: 'Por técnico'),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- por OS

  Widget _abaOs() {
    var l = List<MargemOs>.from(_lista);

    if (_filtro == 'prejuizo') {
      l = l.where((o) => o.lucro < 0).toList();
    } else if (_filtro == 'baixa') {
      l = l
          .where((o) =>
              o.lucro >= 0 &&
              o.margem != null &&
              o.margem! < MargemFaixas.baixa)
          .toList();
    }

    // Piores primeiro: é onde o gestor mais tem a ganhar.
    l.sort((a, b) {
      final ma = a.margem ?? 999, mb = b.margem ?? 999;
      final c = (a.lucro < 0 ? -1 : 0).compareTo(b.lucro < 0 ? -1 : 0);
      if (c != 0) return c;
      return ma.compareTo(mb);
    });

    Widget filtro(String id, String t) => ChoiceChip(
          label: Text(t),
          selected: _filtro == id,
          onSelected: (_) => setState(() => _filtro = id),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          filtro('todas', 'Todas (${_lista.length})'),
          filtro('prejuizo', 'Com prejuízo'),
          filtro('baixa', 'Margem baixa'),
        ]),
        const SizedBox(height: 12),
        if (l.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('Nenhuma OS neste filtro.',
                  style: TextStyle(color: AppCores.textoCinza)),
            ),
          )
        else
          for (final o in l) _cartaoOs(o),
      ],
    );
  }

  Widget _cartaoOs(MargemOs o) {
    final (cor, rotulo) = _faixa(o.lucro, o.margem, semCustos: o.semCustos);
    final aberta = _abertas.contains(o.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            aberta ? _abertas.remove(o.id) : _abertas.add(o.id);
          }),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'OS ${o.numero}${o.cliente.isEmpty ? '' : ' · ${o.cliente}'}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: AppCores.textoPrincipal,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              o.servico,
                              if (o.tecnico.isNotEmpty) o.tecnico,
                              _dia(o.data),
                            ].where((e) => e.isNotEmpty).join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: AppCores.textoCinza, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(o.semCustos ? '--' : moedaMargem(o.lucro),
                            style: TextStyle(
                                color: cor,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: cor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            o.margem == null || o.semCustos
                                ? rotulo
                                : '${_pct(o.margem)} · $rotulo',
                            style: TextStyle(
                                color: cor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (aberta) ...[
                  const Divider(height: 22, color: AppCores.bordaEscura),
                  _linhaValor('Mão de obra', o.receitaMaoObra),
                  _linhaValor('Deslocamento cobrado', o.receitaDeslocamento),
                  _linhaValor('Peças cobradas', o.receitaPecas),
                  _linhaValor('Receita total', o.receita, forte: true),
                  const SizedBox(height: 8),
                  _linhaValor('Km rodado', -o.custoKm),
                  _linhaValor('Gastos do técnico', -o.custoGastos),
                  _linhaValor('Horas trabalhadas (${o.horas.toStringAsFixed(1)} h)',
                      -o.custoHora),
                  if (o.custoComissao > 0)
                    _linhaValor('Comissão do técnico', -o.custoComissao),
                  _linhaValor('Custo total', -o.custo, forte: true),
                  if (o.lucroPorHora != null && !o.semCustos) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Lucro por hora trabalhada: ${moedaMargem(o.lucroPorHora!)}',
                      style: const TextStyle(
                          color: AppCores.textoSecundario, fontSize: 12.5),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _linhaValor(String t, double v, {bool forte = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(t,
                style: TextStyle(
                    color: forte
                        ? AppCores.textoPrincipal
                        : AppCores.textoSecundario,
                    fontSize: 12.5,
                    fontWeight: forte ? FontWeight.w700 : FontWeight.w400)),
          ),
          Text(moedaMargem(v),
              style: TextStyle(
                  color: forte
                      ? AppCores.textoPrincipal
                      : AppCores.textoSecundario,
                  fontSize: 12.5,
                  fontWeight: forte ? FontWeight.w700 : FontWeight.w400)),
        ],
      ),
    );
  }

  // ------------------------------------------------- por serviço / técnico

  Widget _abaGrupos({required bool porTecnico}) {
    final grupos = <String, List<MargemOs>>{};

    for (final o in _lista) {
      var chave = porTecnico ? o.tecnico : o.servico;
      if (chave.trim().isEmpty) chave = porTecnico ? 'Sem técnico' : 'Sem tipo';
      grupos.putIfAbsent(chave, () => []).add(o);
    }

    final linhas = grupos.entries
        .map((e) => (e.key, ResumoMargem.de(e.value)))
        .toList()
      ..sort((a, b) => b.$2.lucro.compareTo(a.$2.lucro));

    if (linhas.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          porTecnico
              ? 'Quanto cada técnico deixou de lucro no período.'
              : 'Quais tipos de serviço mais compensam. Se um serviço tem lucro '
                  'por hora baixo, vale rever o preço ou o tempo gasto.',
          style: const TextStyle(
              color: AppCores.textoSecundario, fontSize: 12.5, height: 1.4),
        ),
        const SizedBox(height: 12),
        for (final (nome, r) in linhas) _cartaoGrupo(nome, r),
      ],
    );
  }

  Widget _cartaoGrupo(String nome, ResumoMargem r) {
    final (cor, rotulo) = _faixa(r.lucro, r.margem, semCustos: r.semCustos);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(nome,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
              ),
              Text(r.semCustos ? '--' : moedaMargem(r.lucro),
                  style: TextStyle(
                      color: cor, fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _mini('${r.quantidade} OS'),
              _mini('Receita ${moedaMargem(r.receita)}'),
              _mini(r.semCustos ? rotulo : 'Margem ${_pct(r.margem)} · $rotulo'),
              if (r.lucroPorHora != null && !r.semCustos)
                _mini('${moedaMargem(r.lucroPorHora!)} por hora'),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: r.semCustos ? 0 : ((r.margem ?? 0).clamp(0, 100)) / 100,
              minHeight: 6,
              backgroundColor: AppCores.bordaEscura,
              color: cor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mini(String t) => Text(t,
      style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12.5));

  Widget _legenda() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Como ler este painel',
              style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5)),
          SizedBox(height: 8),
          Text(
            'Verde: margem a partir de 30%. Amarelo: de 10% a 30%. '
            'Vermelho: abaixo de 10% ou prejuízo.\n\n'
            'Lucro = o que a OS cobrou (mão de obra, deslocamento e peças) '
            'menos o km rodado, os gastos que o técnico lançou nela, as horas '
            'trabalhadas e a comissão, conforme o cadastro de custos de cada técnico. Peças que o técnico comprou só entram nos custos se '
            'ele lançar o gasto na OS. Só aparecem OS concluídas.\n\n'
            'Aluguel, contador e outras despesas gerais não entram aqui: por '
            'isso o resultado pode ser diferente do Financeiro.',
            style: TextStyle(
                color: AppCores.textoSecundario, fontSize: 12.5, height: 1.45),
          ),
        ],
      ),
    );
  }
}
