import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../dados/repositorios/gastos_repository.dart';
import '../../modelos/gasto_model.dart';

enum _Periodo { tudo, hoje, seteDias, esteMes, mesPassado, personalizado }

class TelaControleGastos extends StatefulWidget {
  /// Quando informada (atalho dentro da OS), o formulário de gasto abre
  /// sozinho já vinculado a esta OS, sem precisar pesquisar o número.
  final Map<String, dynamic>? ordemServicoInicial;

  const TelaControleGastos({super.key, this.ordemServicoInicial});

  @override
  State<TelaControleGastos> createState() =>
      _TelaControleGastosState();
}

class _TelaControleGastosState extends State<TelaControleGastos> {
  static const Color _vermelho = Color(0xFFEF4444);

  final GastosRepository _repository = GastosRepository();
  final TextEditingController _buscaController = TextEditingController();

  List<GastoModel> _gastos = [];

  bool _carregando = true;
  bool _atualizando = false;

  String _busca = '';
  String _filtroStatus = 'todos';
  _Periodo _periodo = _Periodo.tudo;
  DateTimeRange? _intervaloPersonalizado;

  @override
  void initState() {
    super.initState();
    _carregarDados();

    if (widget.ordemServicoInicial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _abrirFormulario();
      });
    }
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------
  // Período
  // ---------------------------------------------------------------

  ({DateTime? ini, DateTime? fim}) get _intervalo {
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);

    switch (_periodo) {
      case _Periodo.tudo:
        return (ini: null, fim: null);
      case _Periodo.hoje:
        return (ini: hoje, fim: hoje);
      case _Periodo.seteDias:
        return (ini: hoje.subtract(const Duration(days: 6)), fim: hoje);
      case _Periodo.esteMes:
        return (ini: DateTime(hoje.year, hoje.month, 1), fim: hoje);
      case _Periodo.mesPassado:
        return (
          ini: DateTime(hoje.year, hoje.month - 1, 1),
          fim: DateTime(hoje.year, hoje.month, 0),
        );
      case _Periodo.personalizado:
        return (
          ini: _intervaloPersonalizado?.start,
          fim: _intervaloPersonalizado?.end,
        );
    }
  }

  String _rotuloPeriodo(_Periodo p) {
    switch (p) {
      case _Periodo.tudo:
        return 'Todo o período';
      case _Periodo.hoje:
        return 'Hoje';
      case _Periodo.seteDias:
        return 'Últimos 7 dias';
      case _Periodo.esteMes:
        return 'Este mês';
      case _Periodo.mesPassado:
        return 'Mês passado';
      case _Periodo.personalizado:
        final r = _intervaloPersonalizado;
        if (r == null) return 'Escolher datas…';
        return '${_dataCurta(r.start)} a ${_dataCurta(r.end)}';
    }
  }

  Future<void> _escolherPeriodo(_Periodo novo) async {
    if (novo == _Periodo.personalizado) {
      final agora = DateTime.now();

      final escolhido = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(agora.year, agora.month, agora.day),
        initialDateRange: _intervaloPersonalizado,
        helpText: 'Escolha o período',
        saveText: 'Aplicar',
      );

      if (escolhido == null || !mounted) return;

      setState(() {
        _intervaloPersonalizado = escolhido;
        _periodo = _Periodo.personalizado;
      });
    } else {
      setState(() => _periodo = novo);
    }

    _carregarDados();
  }

  // ---------------------------------------------------------------
  // Dados
  // ---------------------------------------------------------------

  Future<void> _carregarDados() async {
    if (!_carregando) setState(() => _atualizando = true);

    final i = _intervalo;

    try {
      final lista = await _repository.listarGastos(
        dataInicial: i.ini,
        dataFinal: i.fim,
      );

      if (!mounted) return;

      setState(() {
        _gastos = lista;
        _carregando = false;
        _atualizando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _carregando = false;
        _atualizando = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao carregar gastos: $e'),
        ),
      );
    }
  }

  Future<void> _abrirFormulario() async {
    final resultado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCores.cardEscuro,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (_) => _FormularioGasto(
        repository: _repository,
        osInicial: widget.ordemServicoInicial,
      ),
    );

    if (resultado == true) {
      _carregarDados();
    }
  }

  double _soma(String status) => _gastos
      .where((g) => g.status == status)
      .fold<double>(0, (s, g) => s + g.valor);

  double get _total => _gastos.fold<double>(0, (s, g) => s + g.valor);

  String _semAcento(String t) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const para = 'aaaaaeeeeiiiiooooouuuuc';

    var r = t.toLowerCase();

    for (var i = 0; i < de.length; i++) {
      r = r.replaceAll(de[i], para[i]);
    }

    return r.trim();
  }

  List<GastoModel> get _filtrados {
    final q = _semAcento(_busca);

    return _gastos.where((g) {
      if (_filtroStatus != 'todos' && g.status != _filtroStatus) {
        return false;
      }

      if (q.isEmpty) return true;

      final alvo = _semAcento(
        '${g.categoria} ${g.descricao} ${g.ordemServicoId ?? ''} '
        '${_dataCompleta(g.dataGasto)} ${_moeda(g.valor)}',
      );

      return alvo.contains(q);
    }).toList();
  }

  // ---------------------------------------------------------------
  // Formatação
  // ---------------------------------------------------------------

  String _dois(int n) => n.toString().padLeft(2, '0');

  String _dataCompleta(DateTime d) =>
      '${_dois(d.day)}/${_dois(d.month)}/${d.year}';

  String _dataCurta(DateTime d) => '${_dois(d.day)}/${_dois(d.month)}';

  String _moeda(double v) {
    final partes = v.toStringAsFixed(2).split('.');

    final inteiro = partes[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );

    return 'R\$ $inteiro,${partes[1]}';
  }

  String _percentual(double parte, double total) {
    if (total <= 0) return '0%';

    final p = parte / total * 100;

    return '${p.toStringAsFixed(1).replaceAll('.', ',')}%';
  }

  // ---------------------------------------------------------------
  // Tela
  // ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final estreita = MediaQuery.sizeOf(context).width < 420;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back,
            color: AppCores.textoBranco,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Controle de Gastos',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _abrirFormulario,
              icon: const Icon(Icons.add, size: 20),
              label: Text(estreita ? 'Novo' : 'Novo gasto'),
              style: FilledButton.styleFrom(
                backgroundColor: AppCores.primaria,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
        bottom: _atualizando
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(minHeight: 3),
              )
            : null,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregarDados,
              child: LayoutBuilder(
                builder: (context, c) {
                  final larga = c.maxWidth >= 760;

                  return ListView(
                    padding: EdgeInsets.all(larga ? 20 : 12),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _construirResumo(c.maxWidth),
                              const SizedBox(height: 14),
                              _construirDistribuicao(larga),
                              const SizedBox(height: 22),
                              _construirCabecalhoHistorico(larga),
                              const SizedBox(height: 12),
                              _construirHistorico(larga),
                              const SizedBox(height: 40),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
    );
  }

  BoxDecoration get _moldura => BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      );

  Widget _construirResumo(double largura) {
    final cartoes = [
      _cartaoIndicador(
        'Total registrado',
        _total,
        Icons.account_balance_wallet_outlined,
        AppCores.primaria,
      ),
      _cartaoIndicador(
        'Pendentes',
        _soma('pendente'),
        Icons.schedule_rounded,
        AppCores.pendente,
      ),
      _cartaoIndicador(
        'Aprovados',
        _soma('aprovado'),
        Icons.check_circle_outline_rounded,
        AppCores.concluido,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _moldura,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
            child: Wrap(
              spacing: 10,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Resumo das despesas',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _rotuloPeriodo(_periodo),
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (largura >= 640)
            Row(
              children: [
                for (var i = 0; i < cartoes.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: cartoes[i]),
                ],
              ],
            )
          else
            Column(
              children: [
                for (var i = 0; i < cartoes.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  cartoes[i],
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _cartaoIndicador(
    String titulo,
    double valor,
    IconData icone,
    Color cor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: cor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icone, color: cor, size: 28),
          ),
          const SizedBox(width: 12),
          Container(width: 1, height: 44, color: AppCores.bordaEscura),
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
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _moeda(valor),
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirDistribuicao(bool larga) {
    final total = _total;

    final partes = <({String nome, double valor, Color cor})>[
      (nome: 'Aprovados', valor: _soma('aprovado'), cor: AppCores.primaria),
      (nome: 'Pendentes', valor: _soma('pendente'), cor: const Color(0xFFFBBF24)),
      (nome: 'Rejeitados', valor: _soma('rejeitado'), cor: _vermelho),
    ].where((p) => p.valor > 0).toList();

    final barra = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 32,
        child: total <= 0
            ? Container(color: AppCores.bordaEscura)
            : Row(
                children: [
                  for (final p in partes)
                    Expanded(
                      flex: (p.valor * 100).round().clamp(1, 1 << 30).toInt(),
                      child: Container(
                        color: p.cor,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 10),
                        child: p.valor / total >= 0.08
                            ? Text(
                                _percentual(p.valor, total),
                                maxLines: 1,
                                style: TextStyle(
                                  color: p.cor.computeLuminance() > 0.5
                                      ? Colors.black87
                                      : Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              )
                            : null,
                      ),
                    ),
                ],
              ),
      ),
    );

    final legenda = Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        if (total <= 0)
          const Text(
            'Sem despesas no período',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
          ),
        for (final p in partes)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: p.cor,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${p.nome}  ${_percentual(p.valor, total)}',
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 13,
                ),
              ),
            ],
          ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _moldura,
      child: larga
          ? Row(
              children: [
                const Text(
                  'Distribuição por status',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(child: barra),
                const SizedBox(width: 20),
                Container(width: 1, height: 36, color: AppCores.bordaEscura),
                const SizedBox(width: 20),
                legenda,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Distribuição por status',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                barra,
                const SizedBox(height: 12),
                legenda,
              ],
            ),
    );
  }

  // ---------------------------------------------------------------
  // Filtros + histórico
  // ---------------------------------------------------------------

  Widget _construirCabecalhoHistorico(bool larga) {
    final titulo = const Text(
      'Histórico de despesas',
      style: TextStyle(
        color: AppCores.textoBranco,
        fontSize: 22,
        fontWeight: FontWeight.w800,
      ),
    );

    final busca = _campoBusca();
    final status = _filtroStatusDropdown();
    final periodo = _filtroPeriodoDropdown();

    if (larga) {
      return Row(
        children: [
          Expanded(child: titulo),
          SizedBox(width: 270, child: busca),
          const SizedBox(width: 10),
          SizedBox(width: 170, child: status),
          const SizedBox(width: 10),
          SizedBox(width: 200, child: periodo),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titulo,
        const SizedBox(height: 12),
        busca,
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: status),
            const SizedBox(width: 10),
            Expanded(child: periodo),
          ],
        ),
      ],
    );
  }

  InputDecoration _decoracaoFiltro({String? dica, Widget? icone}) {
    OutlineInputBorder borda(Color cor) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cor),
        );

    return InputDecoration(
      hintText: dica,
      hintStyle: const TextStyle(color: AppCores.textoSecundario),
      prefixIcon: icone,
      filled: true,
      fillColor: AppCores.cardEscuro,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: borda(AppCores.bordaEscura),
      focusedBorder: borda(AppCores.primaria),
      border: borda(AppCores.bordaEscura),
    );
  }

  Widget _campoBusca() {
    return TextField(
      controller: _buscaController,
      style: const TextStyle(color: AppCores.textoBranco),
      onChanged: (v) => setState(() => _busca = v),
      decoration: _decoracaoFiltro(
        dica: 'Buscar despesas',
        icone: const Icon(Icons.search, color: AppCores.textoSecundario),
      ).copyWith(
        suffixIcon: _busca.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close, size: 18),
                color: AppCores.textoSecundario,
                onPressed: () {
                  _buscaController.clear();
                  setState(() => _busca = '');
                },
              ),
      ),
    );
  }

  Widget _filtroStatusDropdown() {
    const itens = {
      'todos': 'Todos os status',
      'pendente': 'Pendentes',
      'aprovado': 'Aprovados',
      'rejeitado': 'Rejeitados',
    };

    return DropdownButtonFormField<String>(
      initialValue: _filtroStatus,
      isExpanded: true,
      dropdownColor: AppCores.cardEscuro,
      style: const TextStyle(color: AppCores.textoBranco, fontSize: 15),
      iconEnabledColor: AppCores.textoBranco,
      decoration: _decoracaoFiltro(),
      items: [
        for (final e in itens.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => _filtroStatus = v ?? 'todos'),
    );
  }

  Widget _filtroPeriodoDropdown() {
    return DropdownButtonFormField<_Periodo>(
      key: ValueKey('${_periodo.name}-${_intervaloPersonalizado?.start}'),
      initialValue: _periodo,
      isExpanded: true,
      dropdownColor: AppCores.cardEscuro,
      style: const TextStyle(color: AppCores.textoBranco, fontSize: 15),
      iconEnabledColor: AppCores.textoBranco,
      decoration: _decoracaoFiltro(
        icone: const Icon(
          Icons.calendar_month_outlined,
          color: AppCores.textoSecundario,
          size: 20,
        ),
      ),
      selectedItemBuilder: (_) => [
        for (final p in _Periodo.values)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _rotuloPeriodo(p),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      items: [
        for (final p in _Periodo.values)
          DropdownMenuItem(
            value: p,
            child: Text(
              p == _Periodo.personalizado
                  ? 'Escolher datas…'
                  : _rotuloPeriodo(p),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) _escolherPeriodo(v);
      },
    );
  }

  Widget _construirHistorico(bool larga) {
    final lista = _filtrados;

    if (lista.isEmpty) {
      final filtrando = _gastos.isNotEmpty ||
          _periodo != _Periodo.tudo ||
          _busca.isNotEmpty;

      return _construirEstadoVazio(filtrando);
    }

    if (!larga) {
      return Column(children: lista.map(_cartaoGasto).toList());
    }

    return Container(
      decoration: _moldura,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _linhaTabela(
            cabecalho: true,
            categoria: const Text('Categoria', style: _estiloCabecalho),
            descricao: const Text('Descrição', style: _estiloCabecalho),
            data: const Text('Data', style: _estiloCabecalho),
            valor: const Text(
              'Valor',
              textAlign: TextAlign.right,
              style: _estiloCabecalho,
            ),
            status: const Text('Status', style: _estiloCabecalho),
          ),
          for (final g in lista)
            _linhaTabela(
              categoria: Row(
                children: [
                  _iconeCategoria(g.categoria, 42),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      g.categoria,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              descricao: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.descricao,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 15,
                    ),
                  ),
                  if (g.ordemServicoId != null)
                    Text(
                      'OS vinculada: ${g.ordemServicoId}',
                      style: const TextStyle(
                        color: AppCores.primaria,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              data: Text(
                _dataCompleta(g.dataGasto),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 15,
                ),
              ),
              valor: Text(
                _moeda(g.valor),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              status: Align(
                alignment: Alignment.centerLeft,
                child: _chipStatus(g.status),
              ),
            ),
        ],
      ),
    );
  }

  static const TextStyle _estiloCabecalho = TextStyle(
    color: AppCores.textoBranco,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  Widget _linhaTabela({
    required Widget categoria,
    required Widget descricao,
    required Widget data,
    required Widget valor,
    required Widget status,
    bool cabecalho = false,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 20,
        vertical: cabecalho ? 16 : 12,
      ),
      decoration: BoxDecoration(
        color: cabecalho ? AppCores.fundoEscuro.withValues(alpha: 0.35) : null,
        border: cabecalho
            ? null
            : const Border(top: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: Row(
        children: [
          Expanded(flex: 26, child: categoria),
          const SizedBox(width: 12),
          Expanded(flex: 38, child: descricao),
          const SizedBox(width: 12),
          Expanded(flex: 16, child: data),
          const SizedBox(width: 12),
          Expanded(flex: 16, child: valor),
          const SizedBox(width: 20),
          Expanded(flex: 17, child: status),
        ],
      ),
    );
  }

  IconData _iconeDaCategoria(String categoria) {
    if (categoria == 'Combustível') return Icons.local_gas_station;

    if (categoria == 'Almoço' ||
        categoria == 'Jantar' ||
        categoria == 'Café da manhã') {
      return Icons.restaurant;
    }

    if (categoria == 'Peças' || categoria == 'Materiais') {
      return Icons.build_outlined;
    }

    if (categoria == 'Pedágio') return Icons.toll;
    if (categoria == 'Estacionamento') return Icons.local_parking;

    return Icons.receipt_long_outlined;
  }

  Widget _iconeCategoria(String categoria, double tamanho) {
    return Container(
      width: tamanho,
      height: tamanho,
      decoration: BoxDecoration(
        color: AppCores.primaria.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Icon(
        _iconeDaCategoria(categoria),
        color: AppCores.primaria,
        size: tamanho * 0.52,
      ),
    );
  }

  Widget _chipStatus(String status) {
    String texto = 'Pendente';
    IconData icone = Icons.schedule_rounded;
    Color cor = AppCores.pendente;

    if (status == 'aprovado') {
      texto = 'Aprovado';
      icone = Icons.check_rounded;
      cor = AppCores.concluido;
    } else if (status == 'rejeitado') {
      texto = 'Rejeitado';
      icone = Icons.close_rounded;
      cor = _vermelho;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 16, color: cor),
          const SizedBox(width: 6),
          Text(
            texto,
            style: TextStyle(
              color: cor,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  /// Versão para celular: um cartão por despesa.
  Widget _cartaoGasto(GastoModel g) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _moldura,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconeCategoria(g.categoria, 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.categoria,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  g.descricao,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 5),
                Text(
                  _dataCompleta(g.dataGasto),
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                  ),
                ),
                if (g.ordemServicoId != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    'OS vinculada: ${g.ordemServicoId}',
                    style: const TextStyle(
                      color: AppCores.primaria,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _moeda(g.valor),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              _chipStatus(g.status),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirEstadoVazio(bool filtrando) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(30),
      decoration: _moldura,
      child: Column(
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            size: 48,
            color: Colors.white54,
          ),
          const SizedBox(height: 14),
          Text(
            filtrando
                ? 'Nenhum gasto encontrado'
                : 'Nenhum gasto registrado',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            filtrando
                ? 'Mude o período, o status ou a busca para ver outras despesas.'
                : 'Toque em Novo gasto para registrar sua primeira despesa.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _FormularioGasto extends StatefulWidget {
  final GastosRepository repository;
  final Map<String, dynamic>? osInicial;

  const _FormularioGasto({
    required this.repository,
    this.osInicial,
  });

  @override
  State<_FormularioGasto> createState() =>
      _FormularioGastoState();
}

class _FormularioGastoState extends State<_FormularioGasto> {
  final _formKey = GlobalKey<FormState>();

  final _descricaoController = TextEditingController();
  final _valorController = TextEditingController();
  final _pesquisaOSController = TextEditingController();

  String _categoria = CategoriasGastos.todas.first;
  String? _formaPagamento;

  List<Map<String, dynamic>> _ordensAtendidas = [];
  List<Map<String, dynamic>> _resultadosOS = [];

  Map<String, dynamic>? _osSelecionada;

  bool _salvando = false;
  bool _carregandoOS = false;
  String? _erroOS;

  bool _mostrarResultadosOS = false;

  // OS recebida de fora (atalho dentro da OS): fica fixa no formulário.
  bool get _osFixa => widget.osInicial != null;

  bool get _exibirReferencia =>
      _osFixa || _categoria == 'Peças' || _categoria == 'Materiais';

  @override
  void initState() {
    super.initState();

    final os = widget.osInicial;

    if (os != null) {
      _osSelecionada = os;
      _categoria = 'Peças';

      final numero = os['numero_os']?.toString() ??
          os['numero_assistencia']?.toString() ??
          os['id'].toString();

      final segurado = os['nome_segurado']?.toString() ??
          os['cliente']?.toString() ??
          'Não informado';

      _pesquisaOSController.text = '$numero - $segurado';
    }
  }

  @override
  void dispose() {
    _descricaoController.dispose();
    _valorController.dispose();
    _pesquisaOSController.dispose();
    super.dispose();
  }

  Future<void> _carregarOrdensAtendidas() async {
    setState(() {
      _carregandoOS = true;
      _erroOS = null;
      _ordensAtendidas = [];
      _resultadosOS = [];
      _osSelecionada = null;
      _pesquisaOSController.clear();
    });

    try {
      final ordens =
          await widget.repository.listarOrdensServicoDoTecnico();

      if (!mounted) return;

      setState(() {
        _ordensAtendidas = ordens;
        _carregandoOS = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _carregandoOS = false;
        _erroOS = 'Não foi possível carregar as OS atendidas.';
      });

      debugPrint('ERRO CARREGAR OS PARA GASTOS: $e');
    }
  }

  void _alterarCategoria(String? valor) {
    if (valor == null) return;

    if (_osFixa) {
      setState(() => _categoria = valor);
      return;
    }

    setState(() {
      _categoria = valor;
      _osSelecionada = null;
      _ordensAtendidas = [];
      _resultadosOS = [];
      _erroOS = null;
      _pesquisaOSController.clear();
      _mostrarResultadosOS = false;
    });

    if (_exibirReferencia) {
      _carregarOrdensAtendidas();
    }
  }

  void _pesquisarOS(String texto) {
    final pesquisa = texto.trim().toLowerCase();

    setState(() {
      _osSelecionada = null;

      if (pesquisa.isEmpty) {
        _resultadosOS = [];
        _mostrarResultadosOS = false;
        return;
      }

      _resultadosOS = _ordensAtendidas.where((ordem) {
        final numero = [
          ordem['numero_os'],
          ordem['numero_assistencia'],
          ordem['id'],
        ].where((v) => v != null).join(' ').toLowerCase();

        final segurado = [
          ordem['nome_segurado'],
          ordem['cliente'],
        ].where((v) => v != null).join(' ').toLowerCase();

        return numero.contains(pesquisa) ||
            segurado.contains(pesquisa);
      }).take(10).toList();

      _mostrarResultadosOS = true;
    });
  }

  void _selecionarOS(Map<String, dynamic> ordem) {
    FocusScope.of(context).unfocus();

    final numero = ordem['numero_os']?.toString() ??
        ordem['numero_assistencia']?.toString() ??
        ordem['id'].toString();

    final segurado = ordem['nome_segurado']?.toString() ??
        ordem['cliente']?.toString() ??
        'Não informado';

    setState(() {
      _osSelecionada = ordem;
      _pesquisaOSController.text = '$numero - $segurado';
      _resultadosOS = [];
      _mostrarResultadosOS = false;
    });
  }

  String _formatarData(dynamic valor) {
    if (valor == null) return 'Data não informada';

    final data = DateTime.tryParse(valor.toString());

    if (data == null) return 'Data não informada';

    final local = data.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;

    final valor = double.tryParse(
      _valorController.text
          .trim()
          .replaceAll('.', '')
          .replaceAll(',', '.'),
    );

    if (valor == null || valor <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe um valor válido.'),
        ),
      );
      return;
    }

    if (_exibirReferencia && _osSelecionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesquise e selecione uma OS atendida.'),
        ),
      );
      return;
    }

    setState(() => _salvando = true);

    try {
      String descricaoFinal = _descricaoController.text.trim();

      int? ordemServicoId;

      if (_exibirReferencia && _osSelecionada != null) {
        final ordem = _osSelecionada!;

        ordemServicoId = (ordem['id'] as num).toInt();

        descricaoFinal +=
            '\nOS: ${ordem['numero_os'] ?? ordem['numero_assistencia'] ?? ordemServicoId}'
            '\nSegurado: ${ordem['nome_segurado'] ?? ordem['cliente'] ?? 'Não informado'}'
            '\nData do atendimento: ${_formatarData(ordem['data_atendimento'])}'
            '\nProduto/serviço verificado: ${ordem['produto_verificado'] ?? 'Não informado'}';
      }

      final gasto = GastoModel(
        empresaId: '',
        tecnicoId: '',
        ordemServicoId: ordemServicoId,
        categoria: _categoria,
        descricao: descricaoFinal,
        valor: valor,
        formaPagamento: _formaPagamento,
        dataGasto: DateTime.now(),
        comprovanteUrl: null,
        status: 'pendente',
        observacaoRevisao: null,
        revisadoPor: null,
        revisadoEm: null,
        criadoEm: null,
      );

      await widget.repository.registrarGasto(
        gasto: gasto,
        exigirAtendimentoFinalizado: !_osFixa,
      );

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      setState(() => _salvando = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao registrar gasto: $e'),
        ),
      );
    }
  }

  Widget _construirCampoOS() {
    if (_carregandoOS) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_erroOS != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.fundoEscuro,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _erroOS!,
              style: const TextStyle(
                color: Colors.orangeAccent,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _carregarOrdensAtendidas,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      );
    }

    if (_ordensAtendidas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.fundoEscuro,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppCores.bordaEscura,
          ),
        ),
        child: const Text(
          'Nenhuma OS com atendimento finalizado foi encontrada para você.',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 13,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _pesquisaOSController,
          enabled: !_salvando,
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 14,
          ),
          decoration: _decoracao(
            hint: 'Digite o número da OS ou segurado',
            prefixIcon: Icons.search,
          ).copyWith(
            suffixIcon: _pesquisaOSController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white54,
                    ),
                    onPressed: _salvando
                        ? null
                        : () {
                            _pesquisaOSController.clear();
                            setState(() {
                              _osSelecionada = null;
                              _resultadosOS = [];
                              _mostrarResultadosOS = false;
                            });
                          },
                  )
                : null,
          ),
          onChanged: _pesquisarOS,
          validator: (valor) {
            if (!_exibirReferencia) return null;

            if (_osSelecionada == null) {
              return 'Pesquise e selecione uma OS válida.';
            }

            return null;
          },
        ),
        if (_mostrarResultadosOS) ...[
          const SizedBox(height: 8),
          if (_resultadosOS.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppCores.fundoEscuro,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Nenhuma OS encontrada com essa pesquisa.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                ),
              ),
            )
          else
            Container(
              constraints: const BoxConstraints(
                maxHeight: 230,
              ),
              decoration: BoxDecoration(
                color: AppCores.fundoEscuro,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppCores.bordaEscura,
                ),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: _resultadosOS.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: AppCores.bordaEscura,
                ),
                itemBuilder: (context, index) {
                  final ordem = _resultadosOS[index];

                  final numero = ordem['numero_os']?.toString() ??
                      ordem['numero_assistencia']?.toString() ??
                      ordem['id'].toString();

                  final segurado =
                      ordem['nome_segurado']?.toString() ??
                          ordem['cliente']?.toString() ??
                          'Não informado';

                  return ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.assignment_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(
                      'OS $numero',
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      '$segurado • ${_formatarData(ordem['data_atendimento'])}',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: Colors.white54,
                    ),
                    onTap: _salvando
                        ? null
                        : () => _selecionarOS(ordem),
                  );
                },
              ),
            ),
        ],
        if (_osSelecionada != null) ...[
          const SizedBox(height: 12),
          _construirDetalhesOS(_osSelecionada!),
        ],
      ],
    );
  }

  Widget _construirDetalhesOS(Map<String, dynamic> ordem) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.verified_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 19,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Atendimento identificado',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Alterar OS',
                visualDensity: VisualDensity.compact,
                onPressed: _salvando
                    ? null
                    : () {
                        setState(() {
                          _osSelecionada = null;
                          _pesquisaOSController.clear();
                          _resultadosOS = [];
                          _mostrarResultadosOS = false;
                        });
                      },
                icon: const Icon(
                  Icons.edit_outlined,
                  color: Colors.white70,
                  size: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _linhaDetalheOS(
            'Número da OS',
            ordem['numero_os']?.toString() ??
                ordem['numero_assistencia']?.toString() ??
                ordem['id'].toString(),
          ),
          _linhaDetalheOS(
            'Segurado',
            ordem['nome_segurado']?.toString() ??
                ordem['cliente']?.toString() ??
                'Não informado',
          ),
          _linhaDetalheOS(
            'Data do atendimento',
            _formatarData(ordem['data_atendimento']),
          ),
          _linhaDetalheOS(
            'Produto/serviço verificado',
            ordem['produto_verificado']?.toString().isNotEmpty == true
                ? ordem['produto_verificado'].toString()
                : 'Não informado no atendimento',
          ),
        ],
      ),
    );
  }

  Widget _linhaDetalheOS(String titulo, String valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alturaTeclado = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        alturaTeclado + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Registrar despesa',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 22),
              _label('Categoria'),
              DropdownButtonFormField<String>(
                value: _categoria,
                dropdownColor: Colors.black,
                borderRadius: BorderRadius.circular(12),
                iconEnabledColor: AppCores.primaria,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(),
                items: CategoriasGastos.todas.map((categoria) {
                  return DropdownMenuItem<String>(
                    value: categoria,
                    child: Text(
                      categoria,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: _salvando ? null : _alterarCategoria,
              ),
              if (_exibirReferencia) ...[
                const SizedBox(height: 16),
                _label(_osFixa ? 'OS vinculada' : 'Vincular à OS atendida'),
                if (_osFixa)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppCores.primaria.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppCores.primaria),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.assignment_turned_in_rounded,
                            color: AppCores.primaria),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _pesquisaOSController.text,
                            style: const TextStyle(
                              color: AppCores.textoBranco,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _construirCampoOS(),
                  const SizedBox(height: 8),
                  const Text(
                    'Pesquise pelo número da OS ou pelo nome do segurado. Somente atendimentos finalizados por você aparecem nos resultados.',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              _label('Descrição'),
              TextFormField(
                controller: _descricaoController,
                enabled: !_salvando,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  hint: 'Ex.: Compra de compressor e tubulação',
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'Informe a descrição.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _label('Valor'),
              TextFormField(
                controller: _valorController,
                enabled: !_salvando,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  hint: '0,00',
                  prefix: 'R\$ ',
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'Informe o valor.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _label('Forma de pagamento'),
              DropdownButtonFormField<String>(
                value: _formaPagamento,
                dropdownColor: Colors.black,
                borderRadius: BorderRadius.circular(12),
                iconEnabledColor: AppCores.primaria,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  hint: 'Selecione uma opção',
                ),
                items: FormasPagamentoGasto.todas.map((forma) {
                  return DropdownMenuItem<String>(
                    value: forma,
                    child: Text(
                      forma,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: _salvando
                    ? null
                    : (valor) {
                        setState(() => _formaPagamento = valor);
                      },
              ),
              const SizedBox(height: 26),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppCores.primaria,
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: _salvando ? null : _salvar,
                  icon: _salvando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _salvando ? 'Salvando...' : 'Salvar despesa',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  InputDecoration _decoracao({
    String? hint,
    String? prefix,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      // Fica sempre visível (o prefixText só aparece com o campo tocado).
      prefixIcon: prefixIcon != null
          ? Icon(
              prefixIcon,
              color: Colors.white54,
            )
          : prefix != null
              ? Padding(
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  child: Text(
                    prefix.trim(),
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : null,
      prefixIconConstraints:
          prefix != null ? const BoxConstraints(minWidth: 0) : null,
      hintStyle: const TextStyle(
        color: Colors.white38,
      ),
      prefixStyle: const TextStyle(
        color: AppCores.textoBranco,
      ),
      filled: true,
      fillColor: Colors.black,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppCores.bordaEscura,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppCores.bordaEscura,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 1.5,
        ),
      ),
    );
  }
}
