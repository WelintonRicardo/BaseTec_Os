// lib/funcionalidades/orcamentos/apresentacao/telas/tela_orcamentos.dart
//
// Painel de orçamentos do administrativo.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

import '../../../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../../../compartilhado/tema/filtro_modo_claro.dart';
import '../../../configuracoes/assinatura/dados/empresa_repositorio.dart';
import '../../dados/orcamento_modelos.dart';
import '../../dados/orcamento_repositorio.dart';
import '../orcamento_acoes.dart';
import '../widgets/orcamento_graficos.dart';
import '../widgets/orcamento_menu.dart';
import '../widgets/orcamento_widgets.dart';
import 'tela_orcamento_detalhe.dart';
import 'tela_orcamento_form.dart';

enum _Periodo {
  esteMes('Este mês'),
  mesPassado('Mês passado'),
  noventaDias('Últimos 90 dias'),
  esteAno('Este ano'),
  tudo('Tudo');

  const _Periodo(this.rotulo);
  final String rotulo;

  /// Intervalo [inicio, fim) do período.
  (DateTime, DateTime) intervalo(DateTime agora) {
    final amanha = DateTime(agora.year, agora.month, agora.day + 1);
    return switch (this) {
      esteMes => (DateTime(agora.year, agora.month), amanha),
      mesPassado => (
          DateTime(agora.year, agora.month - 1),
          DateTime(agora.year, agora.month),
        ),
      noventaDias => (
          DateTime(agora.year, agora.month, agora.day - 89),
          amanha,
        ),
      esteAno => (DateTime(agora.year), amanha),
      tudo => (DateTime(2000), amanha),
    };
  }

  /// Período anterior equivalente (mesmo trecho), para a comparação.
  (DateTime, DateTime)? anterior(DateTime agora) {
    switch (this) {
      case esteMes:
        final fimMes = DateTime(agora.year, agora.month);
        final fim = DateTime(agora.year, agora.month - 1, agora.day + 1);
        return (
          DateTime(agora.year, agora.month - 1),
          fim.isAfter(fimMes) ? fimMes : fim,
        );
      case mesPassado:
        return (
          DateTime(agora.year, agora.month - 2),
          DateTime(agora.year, agora.month - 1),
        );
      case noventaDias:
        return (
          DateTime(agora.year, agora.month, agora.day - 179),
          DateTime(agora.year, agora.month, agora.day - 89),
        );
      case esteAno:
        return (
          DateTime(agora.year - 1),
          DateTime(agora.year - 1, agora.month, agora.day + 1),
        );
      case tudo:
        return null;
    }
  }
}

class TelaOrcamentos extends StatefulWidget {
  const TelaOrcamentos({super.key});

  @override
  State<TelaOrcamentos> createState() => _TelaOrcamentosState();
}

class _TelaOrcamentosState extends State<TelaOrcamentos> {
  final _repo = OrcamentoRepositorio();
  late final _acoes = OrcamentoAcoes(_repo);

  final _busca = TextEditingController();
  final _chaveLista = GlobalKey();
  final _chaveTela = GlobalKey<ScaffoldState>();

  List<Orcamento> _todos = [];
  bool _carregando = true;
  String? _erro;

  _Periodo _periodo = _Periodo.esteMes;
  String _tecnico = '';
  StatusOrcamento? _status;

  static const _inicial = 8;
  int _limite = _inicial;

  String _empresa = 'Minha empresa';
  String _plano = '';

  RealtimeChannel? _canal;
  Timer? _espera;
  int _cargaId = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
    _escutar();
    _carregarMenu();
  }

  @override
  void dispose() {
    _espera?.cancel();
    final c = _canal;
    if (c != null) _repo.pararDeEscutar(c);
    _busca.dispose();
    super.dispose();
  }

  Future<void> _escutar() async {
    try {
      final canal = await _repo.escutar((_) {
        _espera?.cancel();
        _espera = Timer(const Duration(milliseconds: 500), _carregar);
      }, nome: 'orcamentos-painel');

      if (mounted) {
        _canal = canal;
      } else {
        _repo.pararDeEscutar(canal);
      }
    } catch (e) {
      debugPrint('ORÇAMENTOS: sem atualização ao vivo: $e');
    }
  }

  Future<void> _carregarMenu() async {
    try {
      final e = await _repo.empresa();
      if (mounted && e.nome.isNotEmpty) setState(() => _empresa = e.nome);
    } catch (_) {}

    if (!PermissoesUsuario.instancia.ehGestor) return;

    try {
      final a = await EmpresaRepositorio().obterAssinatura();
      if (!mounted || a == null) return;
      setState(() {
        _plano = a.acessoIlimitado
            ? 'Acesso ilimitado'
            : a.emTeste
                ? 'Teste grátis'
                : a.planoNome == null
                    ? ''
                    : 'Plano ${a.planoNome}';
      });
    } catch (_) {}
  }

  Future<void> _carregar() async {
    if (!mounted) return;
    final id = ++_cargaId;

    try {
      final lista = await _repo.listar();
      if (!mounted || id != _cargaId) return;
      setState(() {
        _todos = lista;
        _carregando = false;
        _erro = null;
      });
    } catch (e) {
      debugPrint('ORÇAMENTOS: $e');
      if (!mounted || id != _cargaId) return;
      setState(() {
        _carregando = false;
        _erro = OrcamentoRepositorio.erro(e);
      });
    }
  }

  // ----------------------------------------------------------
  // CÁLCULOS
  // ----------------------------------------------------------

  Iterable<Orcamento> get _doTecnico => _tecnico.isEmpty
      ? _todos
      : _todos.where((o) => o.tecnico == _tecnico);

  List<Orcamento> _entre((DateTime, DateTime) i) => _doTecnico
      .where((o) => !o.criadoEm.isBefore(i.$1) && o.criadoEm.isBefore(i.$2))
      .toList();

  static bool _emEspera(Orcamento o) =>
      o.status == StatusOrcamento.aguardando ||
      o.status == StatusOrcamento.vencido;

  List<Orcamento> _lista(List<Orcamento> periodo) {
    final termo = _busca.text.trim().toLowerCase();

    // A busca procura em todos os períodos.
    Iterable<Orcamento> r = termo.isEmpty ? periodo : _doTecnico;

    if (termo.isNotEmpty) {
      final digitos = termo.replaceAll(RegExp(r'\D'), '');
      r = r.where((o) =>
          '${o.codigo} ${o.cliente} ${o.servico} ${o.equipamentoCompleto}'
              .toLowerCase()
              .contains(termo) ||
          (digitos.length >= 4 &&
              o.telefone.replaceAll(RegExp(r'\D'), '').contains(digitos)));
    }

    final s = _status;
    if (s != null) {
      r = r.where(
        (o) => s == StatusOrcamento.aguardando ? _emEspera(o) : o.status == s,
      );
    }
    return r.toList();
  }

  void _filtrarStatus(StatusOrcamento? s) {
    setState(() {
      _status = _status == s ? null : s;
      _limite = 50;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _chaveLista.currentContext;
      if (c != null) {
        Scrollable.ensureVisible(
          c,
          duration: const Duration(milliseconds: 350),
          alignment: 0.05,
        );
      }
    });
  }

  // ----------------------------------------------------------
  // AÇÕES
  // ----------------------------------------------------------

  Future<void> _novo() async {
    final r = await Navigator.of(context).push<ResultadoOrcamento>(
      MaterialPageRoute(builder: (_) => const TelaOrcamentoForm()),
    );
    if (r == null || !mounted) return;

    if (r.enviar) {
      await _acoes.whatsapp(context, r.orcamento);
    } else {
      orcAviso(context, '${r.orcamento.codigo} salvo como rascunho.');
    }
    await _carregar();
  }

  Future<void> _ver(Orcamento o) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => TelaOrcamentoDetalhe(orcamento: o)),
    );
    await _carregar();
  }

  Future<void> _enviar(Orcamento o) async {
    await _acoes.whatsapp(context, o);
    await _carregar();
  }

  Future<void> _virarOs(Orcamento o) async {
    if (await _acoes.converterEmOs(context, o)) await _carregar();
  }

  // ----------------------------------------------------------
  // TELA
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final menuFixo = largura >= 1150;

    Widget menu(bool gaveta) => SemInversao(
          child: OrcamentoMenu(
            empresa: _empresa,
            plano: _plano,
            gaveta: gaveta,
          ),
        );

    return Scaffold(
      key: _chaveTela,
      backgroundColor: OrcCores.fundo,
      drawer: menuFixo
          ? null
          : Drawer(
              width: 280,
              backgroundColor: OrcCores.menu,
              shape: const RoundedRectangleBorder(),
              child: menu(true),
            ),
      floatingActionButton: largura < 700
          ? FloatingActionButton.extended(
              onPressed: _novo,
              backgroundColor: OrcCores.destaque,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Novo orçamento',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            )
          : null,
      body: Row(
        children: [
          if (menuFixo) SizedBox(width: 250, child: menu(false)),
          Expanded(
            child: SafeArea(
              left: !menuFixo,
              child: RefreshIndicator(
                onRefresh: _carregar,
                color: OrcCores.destaque,
                child: LayoutBuilder(
                  builder: (context, c) => _conteudo(c.maxWidth, menuFixo),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _conteudo(double largura, bool menuFixo) {
    final margem = largura < 700 ? 14.0 : 24.0;
    final util = (largura > 1700 ? 1700.0 : largura) - margem * 2;

    final agora = DateTime.now();
    final periodo = _entre(_periodo.intervalo(agora));
    final faixaAnterior = _periodo.anterior(agora);
    final anterior = faixaAnterior == null ? null : _entre(faixaAnterior);

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(margem, 16, margem, largura < 700 ? 96 : 28),
      child: Center(
        child: SizedBox(
          width: util,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _topo(util, menuFixo),
              const SizedBox(height: 18),
              _banner(util),
              const SizedBox(height: 16),
              _filtros(util),
              const SizedBox(height: 16),
              if (_carregando)
                const Padding(
                  padding: EdgeInsets.all(60),
                  child: Center(
                    child: CircularProgressIndicator(color: OrcCores.destaque),
                  ),
                )
              else if (_erro != null && _todos.isEmpty)
                _mensagemErro()
              else ...[
                _cartoes(util, periodo, anterior),
                const SizedBox(height: 16),
                _graficos(util, periodo),
                const SizedBox(height: 16),
                KeyedSubtree(
                  key: _chaveLista,
                  child: _tabela(util, _lista(periodo)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _topo(double util, bool menuFixo) {
    final titulo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          const TextSpan(
            text: 'Comercial  ›  ',
            style: TextStyle(color: OrcCores.suave, fontWeight: FontWeight.w600),
            children: [
              TextSpan(
                text: 'Orçamentos',
                style: TextStyle(
                  color: OrcCores.texto,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          style: TextStyle(fontSize: util < 600 ? 18 : 23),
        ),
        if (util >= 600)
          const Text(
            'Crie, acompanhe e converta orçamentos em OS, aumentando suas '
            'OS particulares.',
            style: TextStyle(color: OrcCores.suave, fontSize: 13.5),
          ),
      ],
    );

    final busca = TextField(
      controller: _busca,
      onChanged: (_) => setState(() => _limite = 50),
      style: const TextStyle(color: OrcCores.texto, fontSize: 14.5),
      decoration: orcDecoracao(
        dica: 'Pesquisar por cliente, nº do orçamento ou serviço...',
        icone: Icons.search_rounded,
        sufixo: _busca.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpar busca',
                icon: const Icon(Icons.close_rounded, color: OrcCores.suave),
                onPressed: () => setState(_busca.clear),
              ),
      ),
    );

    final aBotoes = <Widget>[
      IconButton.outlined(
        tooltip: menuFixo ? 'Voltar' : 'Menu',
        onPressed: () => menuFixo
            ? Navigator.of(context).pop()
            : _chaveTela.currentState?.openDrawer(),
        style: IconButton.styleFrom(
          foregroundColor: OrcCores.texto,
          side: const BorderSide(color: OrcCores.borda),
        ),
        icon: Icon(menuFixo ? Icons.arrow_back_rounded : Icons.menu_rounded),
      ),
      const SizedBox(width: 14),
      Expanded(child: titulo),
    ];

    final atualizar = IconButton(
      tooltip: 'Atualizar',
      onPressed: _carregar,
      color: OrcCores.texto,
      icon: const Icon(Icons.sync_rounded),
    );

    if (util >= 1000) {
      return Row(
        children: [
          ...aBotoes,
          const SizedBox(width: 16),
          SizedBox(width: 400, child: busca),
          const SizedBox(width: 8),
          atualizar,
          const SizedBox(width: 8),
          OrcAvatar(_empresa),
        ],
      );
    }

    return Column(
      children: [
        Row(children: [...aBotoes, atualizar]),
        const SizedBox(height: 14),
        busca,
      ],
    );
  }

  Widget _banner(double util) {
    final estreito = util < 600;

    return Container(
      padding: EdgeInsets.all(estreito ? 18 : 26),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E1B4B), Color(0xFF4C1D95), Color(0xFF1E3A8A)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrcCores.destaque.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Orçamentos',
                  style: TextStyle(
                    color: OrcCores.texto,
                    fontSize: estreito ? 24 : 34,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Gerencie seus orçamentos, acompanhe as respostas dos '
                  'clientes e transforme mais orçamentos em OS.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: estreito ? 13.5 : 16,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: estreito ? 12 : 30),
          _Prancheta(tamanho: estreito ? 62 : 104),
        ],
      ),
    );
  }

  Widget _filtros(double util) {
    final tecnicos = {
      for (final o in _todos)
        if (o.tecnico.isNotEmpty) o.tecnico,
    }.toList()
      ..sort();

    Widget seletor<T>(
      IconData icone,
      String rotulo,
      T valor,
      Map<T, String> opcoes,
      ValueChanged<T> aoMudar,
    ) {
      return InputDecorator(
        decoration: orcDecoracao(rotulo: rotulo, icone: icone).copyWith(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: valor,
            isExpanded: true,
            dropdownColor: OrcCores.campo,
            iconEnabledColor: OrcCores.suave,
            style: const TextStyle(
              color: OrcCores.texto,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
            items: [
              for (final e in opcoes.entries)
                DropdownMenuItem(
                  value: e.key,
                  child: Text(e.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => aoMudar(v as T),
          ),
        ),
      );
    }

    final campos = <Widget>[
      seletor<_Periodo>(
        Icons.calendar_today_rounded,
        'Período',
        _periodo,
        {for (final p in _Periodo.values) p: p.rotulo},
        (p) => setState(() {
          _periodo = p;
          _limite = _inicial;
        }),
      ),
      seletor<String>(
        Icons.engineering_rounded,
        'Técnico',
        tecnicos.contains(_tecnico) ? _tecnico : '',
        {'': 'Todos', for (final t in tecnicos) t: t},
        (t) => setState(() => _tecnico = t),
      ),
      seletor<StatusOrcamento?>(
        Icons.filter_alt_rounded,
        'Status',
        _status,
        {null: 'Todos', for (final s in StatusOrcamento.values) s: s.rotulo},
        (s) => setState(() {
          _status = s;
          _limite = 50;
        }),
      ),
    ];

    if (util >= 900) {
      return OrcCartao(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            for (final c in campos) ...[
              Expanded(child: c),
              const SizedBox(width: 12),
            ],
            OrcBotao(
              texto: 'Novo Orçamento',
              icone: Icons.add_rounded,
              aoTocar: _novo,
            ),
          ],
        ),
      );
    }

    return OrcCartao(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OrcLinha(larguraMinima: 190, children: campos),
          // No celular o botão fica flutuando no canto.
          if (MediaQuery.sizeOf(context).width >= 700) ...[
            const SizedBox(height: 12),
            OrcBotao(
              texto: 'Novo Orçamento',
              icone: Icons.add_rounded,
              aoTocar: _novo,
            ),
          ],
        ],
      ),
    );
  }

  // ---------------- CARDS ----------------

  Widget _cartoes(
    double util,
    List<Orcamento> periodo,
    List<Orcamento>? anterior,
  ) {
    bool enviado(Orcamento o) => o.status != StatusOrcamento.rascunho;
    bool com(Orcamento o, StatusOrcamento s) => o.status == s;

    final total = periodo.where(enviado).toList();
    final aprovados =
        total.where((o) => com(o, StatusOrcamento.aprovado)).toList();
    final espera = total.where(_emEspera).toList();
    final recusados =
        total.where((o) => com(o, StatusOrcamento.recusado)).toList();
    final vencidos =
        espera.where((o) => com(o, StatusOrcamento.vencido)).length;
    final rascunhos = periodo.length - total.length;

    double soma(List<Orcamento> l) => l.fold(0, (s, o) => s + o.total);

    String pct(int n) => total.isEmpty
        ? '0% do total'
        : '${(n * 100 / total.length).round()}% do total';

    int? variacao(int atual, bool Function(Orcamento) filtro) {
      if (anterior == null) return null;
      final antes = anterior.where(filtro).length;
      return antes == 0 ? null : ((atual - antes) * 100 / antes).round();
    }

    final cards = [
      _Indicador(
        icone: Icons.receipt_long_rounded,
        cor: OrcCores.azul,
        titulo: 'Total de Orçamentos',
        numero: total.length,
        valor: soma(total),
        detalhe: rascunhos == 0
            ? null
            : '+ $rascunhos ${rascunhos == 1 ? 'rascunho' : 'rascunhos'}',
        variacao: variacao(total.length, enviado),
        ativo: false,
        aoTocar: () => _filtrarStatus(null),
      ),
      _Indicador(
        icone: Icons.check_circle_rounded,
        cor: StatusOrcamento.aprovado.cor,
        titulo: 'Aprovados',
        numero: aprovados.length,
        valor: soma(aprovados),
        detalhe: pct(aprovados.length),
        variacao: variacao(
          aprovados.length,
          (o) => com(o, StatusOrcamento.aprovado),
        ),
        ativo: _status == StatusOrcamento.aprovado,
        aoTocar: () => _filtrarStatus(StatusOrcamento.aprovado),
      ),
      _Indicador(
        icone: Icons.schedule_rounded,
        cor: StatusOrcamento.aguardando.cor,
        titulo: 'Aguardando resposta',
        numero: espera.length,
        valor: soma(espera),
        detalhe: vencidos == 0
            ? pct(espera.length)
            : '$vencidos ${vencidos == 1 ? 'vencido' : 'vencidos'}',
        ativo: _status == StatusOrcamento.aguardando,
        aoTocar: () => _filtrarStatus(StatusOrcamento.aguardando),
      ),
      _Indicador(
        icone: Icons.cancel_rounded,
        cor: StatusOrcamento.recusado.cor,
        titulo: 'Recusados',
        numero: recusados.length,
        valor: soma(recusados),
        detalhe: pct(recusados.length),
        ativo: _status == StatusOrcamento.recusado,
        aoTocar: () => _filtrarStatus(StatusOrcamento.recusado),
      ),
    ];

    final colunas = util >= 1000 ? 4 : (util >= 310 ? 2 : 1);

    return Column(
      children: [
        for (var i = 0; i < cards.length; i += colunas) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = i; j < i + colunas; j++) ...[
                  if (j > i) const SizedBox(width: 12),
                  Expanded(child: cards[j]),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ---------------- GRÁFICOS ----------------

  Widget _graficos(double util, List<Orcamento> periodo) {
    int conta(bool Function(Orcamento) f) => periodo.where(f).length;

    final rosca = OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OrcTitulo(
            icone: Icons.donut_large_rounded,
            titulo: 'Taxa de Conversão',
            subtitulo: _periodo.rotulo,
          ),
          const SizedBox(height: 18),
          OrcRosca(
            aprovados: conta((o) => o.status == StatusOrcamento.aprovado),
            aguardando: conta(_emEspera),
            recusados: conta((o) => o.status == StatusOrcamento.recusado),
          ),
        ],
      ),
    );

    final agora = DateTime.now();
    final meses = <MesOrcamento>[
      for (var i = 5; i >= 0; i--)
        () {
          final inicio = DateTime(agora.year, agora.month - i);
          final fim = DateTime(agora.year, agora.month - i + 1);
          final doMes = _entre((inicio, fim))
              .where((o) => o.status != StatusOrcamento.rascunho);
          return (
            nome: OrcFmt.meses[inicio.month - 1],
            enviados: doMes.length,
            aprovados: doMes
                .where((o) => o.status == StatusOrcamento.aprovado)
                .length,
          );
        }(),
    ];

    final barras = OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OrcTitulo(
            icone: Icons.bar_chart_rounded,
            titulo: 'Evolução dos Orçamentos',
            subtitulo: 'Últimos 6 meses',
          ),
          const SizedBox(height: 18),
          OrcBarras(meses),
        ],
      ),
    );

    if (util < 860) {
      return Column(children: [rosca, const SizedBox(height: 14), barras]);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: rosca),
        const SizedBox(width: 14),
        Expanded(child: barras),
      ],
    );
  }

  // ---------------- TABELA ----------------

  Widget _tabela(double util, List<Orcamento> lista) {
    final visiveis = lista.take(_limite).toList();
    final buscando = _busca.text.trim().isNotEmpty;
    final expandido = _limite > _inicial;

    return OrcCartao(
      padding: EdgeInsets.all(util < 600 ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OrcTitulo(
            icone: Icons.list_alt_rounded,
            titulo: buscando ? 'Resultados da busca' : 'Orçamentos Recentes',
            subtitulo: '${lista.length} '
                '${lista.length == 1 ? 'orçamento' : 'orçamentos'}',
            acao: lista.length <= _inicial
                ? null
                : TextButton(
                    onPressed: () =>
                        setState(() => _limite = expandido ? _inicial : 50),
                    child: Text(
                      expandido ? 'Ver menos' : 'Ver todos →',
                      style: const TextStyle(
                        color: OrcCores.lima,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          if (lista.isEmpty)
            _vazio()
          else if (util >= 960) ...[
            const _LinhaTabela.cabecalho(),
            for (final o in visiveis)
              _LinhaTabela(
                orcamento: o,
                aoVer: () => _ver(o),
                acoes: _botoesAcao(o),
              ),
          ] else
            for (final o in visiveis)
              _CartaoOrcamento(
                orcamento: o,
                aoVer: () => _ver(o),
                acoes: _botoesAcao(o),
              ),
          if (expandido && lista.length > _limite)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OrcBotao(
                texto: 'Mostrar mais ${lista.length - _limite}',
                primario: false,
                aoTocar: () => setState(() => _limite += 50),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _botoesAcao(Orcamento o) {
    Widget botao(IconData i, String dica, Color cor, VoidCallback f) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: IconButton.outlined(
            tooltip: dica,
            onPressed: f,
            iconSize: 19,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              foregroundColor: cor,
              side: BorderSide(color: cor.withValues(alpha: 0.45)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: Icon(i),
          ),
        );

    final virar = o.status == StatusOrcamento.aprovado && !o.virouOs;

    // WhatsApp só faz sentido enquanto o cliente ainda pode responder.
    final podeEnviar = o.status == StatusOrcamento.rascunho ||
        o.status == StatusOrcamento.aguardando;

    return [
      botao(
        Icons.visibility_outlined,
        'Ver orçamento',
        OrcCores.texto,
        () => _ver(o),
      ),
      botao(
        Icons.picture_as_pdf_outlined,
        'Baixar PDF',
        OrcCores.texto,
        () => _acoes.pdf(context, o),
      ),
      if (virar)
        botao(
          Icons.add_task_rounded,
          'Transformar em OS',
          OrcCores.lima,
          () => _virarOs(o),
        )
      else if (podeEnviar)
        botao(
          Icons.chat_rounded,
          'Enviar por WhatsApp',
          OrcCores.whatsapp,
          () => _enviar(o),
        ),
    ];
  }

  Widget _vazio() {
    final nenhum = _todos.isEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          const Icon(
            Icons.request_quote_outlined,
            size: 46,
            color: OrcCores.suave,
          ),
          const SizedBox(height: 10),
          Text(
            nenhum
                ? 'Você ainda não criou nenhum orçamento.'
                : 'Nenhum orçamento com esses filtros.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: OrcCores.suave, fontSize: 15),
          ),
          const SizedBox(height: 16),
          if (nenhum)
            OrcBotao(
              texto: 'Criar o primeiro',
              icone: Icons.add_rounded,
              aoTocar: _novo,
            )
          else
            OrcBotao(
              texto: 'Limpar filtros',
              primario: false,
              aoTocar: () => setState(() {
                _busca.clear();
                _status = null;
                _tecnico = '';
                _periodo = _Periodo.tudo;
              }),
            ),
        ],
      ),
    );
  }

  Widget _mensagemErro() {
    return OrcCartao(
      child: Column(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange,
            size: 42,
          ),
          const SizedBox(height: 10),
          Text(
            _erro!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: OrcCores.texto, fontSize: 15),
          ),
          const SizedBox(height: 14),
          OrcBotao(
            texto: 'Tentar de novo',
            primario: false,
            aoTocar: () {
              setState(() => _carregando = true);
              _carregar();
            },
          ),
        ],
      ),
    );
  }
}

// ============================================================
// PEÇAS DO PAINEL
// ============================================================

class _Prancheta extends StatelessWidget {
  const _Prancheta({required this.tamanho});

  final double tamanho;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: tamanho * 1.15,
      height: tamanho,
      child: Stack(
        children: [
          Transform.rotate(
            angle: -0.08,
            child: Icon(
              Icons.assignment_rounded,
              size: tamanho,
              color: Colors.white,
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF1E1B4B),
              ),
              child: Icon(
                Icons.check_circle_rounded,
                size: tamanho * 0.45,
                color: OrcCores.lima,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Indicador extends StatelessWidget {
  const _Indicador({
    required this.icone,
    required this.cor,
    required this.titulo,
    required this.numero,
    required this.valor,
    required this.ativo,
    required this.aoTocar,
    this.detalhe,
    this.variacao,
  });

  final IconData icone;
  final Color cor;
  final String titulo;
  final int numero;
  final double valor;
  final String? detalhe;
  final int? variacao;
  final bool ativo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final v = variacao;

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [cor.withValues(alpha: 0.26), OrcCores.card],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: cor.withValues(alpha: ativo ? 1 : 0.5),
            width: ativo ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icone, color: cor, size: 28),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        titulo,
                        style: const TextStyle(
                          color: OrcCores.texto,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$numero',
                  style: const TextStyle(
                    color: OrcCores.texto,
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                Text(
                  OrcFmt.moedaCurta(valor),
                  style: TextStyle(
                    color: cor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  children: [
                    if (detalhe != null)
                      Text(
                        detalhe!,
                        style: const TextStyle(
                          color: OrcCores.suave,
                          fontSize: 12.5,
                        ),
                      ),
                    if (v != null)
                      Tooltip(
                        message: 'Comparado com o período anterior',
                        child: Text(
                          '${v >= 0 ? '▲ +' : '▼ '}$v%',
                          style: TextStyle(
                            color: v >= 0
                                ? OrcCores.verde
                                : StatusOrcamento.recusado.cor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinhaTabela extends StatelessWidget {
  const _LinhaTabela({
    required Orcamento this.orcamento,
    required VoidCallback this.aoVer,
    required this.acoes,
  });

  const _LinhaTabela.cabecalho()
      : orcamento = null,
        aoVer = null,
        acoes = const [];

  final Orcamento? orcamento;
  final VoidCallback? aoVer;
  final List<Widget> acoes;

  @override
  Widget build(BuildContext context) {
    final o = orcamento;

    Widget texto(String t, {Color? cor, bool forte = false}) => Text(
          t,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: cor ?? (o == null ? OrcCores.suave : OrcCores.texto),
            fontSize: o == null ? 12.5 : 14,
            fontWeight: forte || o == null ? FontWeight.w700 : null,
          ),
        );

    Widget celula(int peso, Widget filho) => Expanded(
          flex: peso,
          child: Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Align(alignment: Alignment.centerLeft, child: filho),
          ),
        );

    final linha = Padding(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: o == null ? 6 : 10),
      child: Row(
        children: [
          celula(
            10,
            texto(o?.codigo ?? 'Nº', cor: o == null ? null : OrcCores.lima, forte: true),
          ),
          celula(18, texto(o?.cliente ?? 'Cliente', forte: true)),
          celula(20, texto(o?.servico ?? 'Serviço')),
          celula(13, texto(o == null ? 'Valor' : OrcFmt.moeda(o.total), forte: true)),
          celula(
            13,
            texto(o == null ? 'Técnico' : (o.tecnico.isEmpty ? '—' : o.tecnico)),
          ),
          celula(
            15,
            o == null
                ? texto('Status')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OrcSelo(o.status),
                      if (_observacao(o).isNotEmpty) ...[
                        const SizedBox(height: 3),
                        texto(_observacao(o), cor: OrcCores.suave),
                      ],
                    ],
                  ),
          ),
          celula(11, texto(o == null ? 'Data' : OrcFmt.data(o.criadoEm))),
          SizedBox(
            width: 140,
            child: o == null ? texto('Ações') : Row(children: acoes),
          ),
        ],
      ),
    );

    if (o == null) return linha;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: aoVer,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: OrcCores.borda)),
          ),
          child: linha,
        ),
      ),
    );
  }
}

/// Situação extra embaixo do status.
String _observacao(Orcamento o) {
  if (o.virouOs) return 'Virou OS';
  if (o.status == StatusOrcamento.aguardando) {
    final dias = o.diasParaVencer;
    if (dias != null && dias <= 3) {
      return dias == 0
          ? 'Vence hoje'
          : dias == 1
              ? 'Vence amanhã'
              : 'Vence em $dias dias';
    }
    if (o.visualizadoEm != null) return 'Cliente já viu';
  }
  return '';
}

class _CartaoOrcamento extends StatelessWidget {
  const _CartaoOrcamento({
    required this.orcamento,
    required this.aoVer,
    required this.acoes,
  });

  final Orcamento orcamento;
  final VoidCallback aoVer;
  final List<Widget> acoes;

  @override
  Widget build(BuildContext context) {
    final o = orcamento;
    final obs = _observacao(o);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: OrcCores.campo,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: aoVer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${o.codigo}  ·  ${OrcFmt.data(o.criadoEm)}',
                        style: const TextStyle(
                          color: OrcCores.suave,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    Flexible(child: OrcSelo(o.status)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  o.cliente,
                  style: const TextStyle(
                    color: OrcCores.texto,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(o.servico, style: const TextStyle(color: OrcCores.suave)),
                if (obs.isNotEmpty)
                  Text(
                    obs,
                    style: const TextStyle(color: OrcCores.lima, fontSize: 12.5),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      OrcFmt.moeda(o.total),
                      style: const TextStyle(
                        color: OrcCores.texto,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Row(mainAxisSize: MainAxisSize.min, children: acoes),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
