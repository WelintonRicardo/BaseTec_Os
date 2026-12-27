import 'package:flutter/material.dart';

import '../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../compartilhado/tema_cores.dart';
import '../rota/config_rotas.dart';
import 'economia_rota.dart';
import 'painel_modelos.dart';
import 'painel_pdf.dart';
import 'painel_servico.dart';

/// Painel do técnico (individual) e painel da base (todos os técnicos),
/// com impressão/compartilhamento em PDF.
class TelaPainelTecnicos extends StatefulWidget {
  /// Abre já no técnico informado (opcional).
  final String? tecnicoInicial;

  const TelaPainelTecnicos({super.key, this.tecnicoInicial});

  @override
  State<TelaPainelTecnicos> createState() => _TelaPainelTecnicosState();
}

class _TelaPainelTecnicosState extends State<TelaPainelTecnicos> {
  final _servico = PainelServico();

  bool _carregando = true, _gerandoPdf = false, _verTodasOs = false;
  String? _erro;
  PainelDados? _dados;

  String? _tecnicoId; // null = base completa
  String _periodo = 'mes';
  DateTimeRange? _custom;

  bool get _financeiro => PermissoesUsuario.instancia.podeFinanceiro;
  bool get _gastos => PermissoesUsuario.instancia.pode('ver_gastos_tecnicos');

  @override
  void initState() {
    super.initState();
    _tecnicoId = widget.tecnicoInicial;
    _carregar();
  }

  DateTimeRange _intervalo() {
    final h = DateTime.now();
    final hoje = DateTime(h.year, h.month, h.day);
    switch (_periodo) {
      case 'mes_ant':
        final ini = DateTime(h.year, h.month - 1, 1);
        return DateTimeRange(start: ini, end: DateTime(h.year, h.month, 0));
      case '7d':
        return DateTimeRange(start: hoje.subtract(const Duration(days: 6)), end: hoje);
      case '30d':
        return DateTimeRange(start: hoje.subtract(const Duration(days: 29)), end: hoje);
      case '90d':
        return DateTimeRange(start: hoje.subtract(const Duration(days: 89)), end: hoje);
      case 'ano':
        return DateTimeRange(start: DateTime(h.year, 1, 1), end: hoje);
      case 'custom':
        return _custom ?? DateTimeRange(start: DateTime(h.year, h.month, 1), end: hoje);
      default:
        return DateTimeRange(start: DateTime(h.year, h.month, 1), end: hoje);
    }
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
      _verTodasOs = false;
    });
    try {
      final r = _intervalo();
      final d = await _servico.carregar(
        inicio: r.start,
        fim: r.end,
        incluirGastos: _gastos,
      );
      if (!mounted) return;
      setState(() {
        _dados = d;
        if (_tecnicoId != null && d.tecnico(_tecnicoId!) == null) {
          _tecnicoId = null;
        }
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.toString();
        _carregando = false;
      });
    }
  }

  Future<void> _escolherPeriodo() async {
    final r = _intervalo();
    final novo = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: r,
      locale: const Locale('pt', 'BR'),
    );
    if (novo == null) return;
    _custom = novo;
    _periodo = 'custom';
    _carregar();
  }

  Future<void> _pdf({required bool imprimir}) async {
    final d = _dados;
    if (d == null) return;
    setState(() => _gerandoPdf = true);
    try {
      final bytes = await PainelPdf.gerar(
        dados: d,
        tecnicoId: _tecnicoId,
        financeiro: _financeiro,
        gastos: _gastos,
      );
      final nome = _tecnicoId == null
          ? 'painel-base'
          : 'painel-${(d.tecnico(_tecnicoId!)?.nome ?? 'tecnico').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}';
      if (imprimir) {
        await PainelPdf.imprimir(bytes, nome);
      } else {
        await PainelPdf.compartilhar(bytes, nome);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Não foi possível gerar o PDF: $e'),
          backgroundColor: Colors.redAccent,
        ));
      }
    }
    if (mounted) setState(() => _gerandoPdf = false);
  }

  // ====================================================================
  // BUILD
  // ====================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: Text(_tecnicoId == null ? 'Painel da base' : 'Painel do técnico'),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (_gerandoPdf)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            )
          else
            PopupMenuButton<String>(
              tooltip: 'Imprimir / PDF',
              color: AppCores.cardEscuro,
              enabled: _dados != null && !_carregando,
              icon: const Icon(Icons.print_rounded),
              onSelected: (v) => _pdf(imprimir: v == 'imprimir'),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'imprimir',
                  child: Row(children: [
                    Icon(Icons.print_rounded, size: 18, color: AppCores.textoSecundario),
                    SizedBox(width: 10),
                    Text('Imprimir', style: TextStyle(color: AppCores.textoPrincipal)),
                  ]),
                ),
                PopupMenuItem(
                  value: 'pdf',
                  child: Row(children: [
                    Icon(Icons.picture_as_pdf_rounded, size: 18, color: AppCores.textoSecundario),
                    SizedBox(width: 10),
                    Text('Salvar / compartilhar PDF',
                        style: TextStyle(color: AppCores.textoPrincipal)),
                  ]),
                ),
              ],
            ),
        ],
      ),
      body: Column(children: [
        _filtros(),
        Expanded(child: _conteudo()),
      ]),
    );
  }

  Widget _filtros() {
    final d = _dados;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: const BoxDecoration(
        color: AppCores.navbar,
        border: Border(bottom: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<String?>(
              key: ValueKey('${_tecnicoId ?? 'base'}-${d?.tecnicos.length ?? 0}'),
              initialValue: (d != null && _tecnicoId != null && d.tecnico(_tecnicoId!) != null)
                  ? _tecnicoId
                  : null,
              isExpanded: true,
              dropdownColor: AppCores.cardEscuro,
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: _deco('Visão', Icons.person_search_rounded),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Base completa (todos os técnicos)'),
                ),
                if (d != null)
                  for (final t in d.tecnicos)
                    DropdownMenuItem<String?>(value: t.id, child: Text(t.nome)),
              ],
              onChanged: (v) => setState(() {
                _tecnicoId = v;
                _verTodasOs = false;
              }),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final p in const {
                  'mes': 'Este mês',
                  'mes_ant': 'Mês passado',
                  '7d': '7 dias',
                  '30d': '30 dias',
                  '90d': '90 dias',
                  'ano': 'Este ano',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(p.value),
                      selected: _periodo == p.key,
                      onSelected: (_) {
                        _periodo = p.key;
                        _carregar();
                      },
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.date_range_rounded, size: 16),
                  label: Text(_periodo == 'custom'
                      ? '${fmtData(_intervalo().start)} - ${fmtData(_intervalo().end)}'
                      : 'Personalizado'),
                  onPressed: _escolherPeriodo,
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  InputDecoration _deco(String r, IconData i) => InputDecoration(
        labelText: r,
        prefixIcon: Icon(i, color: AppCores.textoSecundario, size: 20),
        labelStyle: const TextStyle(color: AppCores.textoSecundario),
        filled: true,
        fillColor: AppCores.fundoEscuro,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.bordaEscura),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.bordaEscura),
        ),
      );

  Widget _conteudo() {
    if (_carregando) return const Center(child: CircularProgressIndicator());
    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_erro!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppCores.textoSecundario)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _carregar, child: const Text('Tentar novamente')),
          ]),
        ),
      );
    }
    final d = _dados!;
    final m = d.calcular(tecnicoId: _tecnicoId);
    final media = d.mediaPorTecnico();
    final tecnico = _tecnicoId == null ? null : d.tecnico(_tecnicoId!);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _cabecalho(d, m, tecnico),
            const SizedBox(height: 14),
            _kpis(m, media, tecnico != null),
            const SizedBox(height: 14),
            _cartao('Situação das ordens de serviço', Icons.donut_large_rounded,
                _situacao(m)),
            if (m.serie.isNotEmpty)
              _cartao('Evolução no período', Icons.bar_chart_rounded, _serie(m)),
            _cartao('Economia de rota', Icons.savings_outlined,
                _economiaBloco(d.economiaDeRota(
                  tecnicoId: _tecnicoId,
                  config: ConfigRotaEmpresa.atual,
                  tempoAtendimentoMedioMin: m.tempoMedioMin,
                ))),
            if (_tecnicoId == null && d.tecnicos.isNotEmpty)
              _cartao('Ranking dos técnicos', Icons.emoji_events_outlined,
                  _ranking(d, media)),
            if (_financeiro)
              _cartao('Financeiro (OS concluídas)', Icons.payments_outlined,
                  _financeiroBloco(m, media, tecnico != null)),
            if (_gastos)
              _cartao('Gastos dos técnicos', Icons.receipt_long_outlined,
                  _gastosBloco(d, m)),
            LayoutBuilder(builder: (context, c) {
              final duas = c.maxWidth > 760;
              final blocos = [
                _cartaoBarras('Serviços mais realizados', Icons.build_outlined, m.servicos),
                _cartaoBarras('Cidades atendidas', Icons.location_city_outlined, m.cidades),
                _cartaoBarras('Seguradoras / origem', Icons.business_outlined, m.seguradoras),
                _cartaoBarras('Dia da semana', Icons.calendar_view_week_rounded, m.diasSemana),
              ];
              if (!duas) return Column(children: blocos);
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(children: [blocos[0], blocos[2]])),
                const SizedBox(width: 14),
                Expanded(child: Column(children: [blocos[1], blocos[3]])),
              ]);
            }),
            if (tecnico != null) _cartao('Ordens de serviço do período',
                Icons.assignment_outlined, _listaOs(d, tecnico)),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }

  // ====================================================================
  // BLOCOS
  // ====================================================================

  Widget _cartao(String titulo, IconData icone, Widget filho) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icone, size: 19, color: AppCores.primaria),
          const SizedBox(width: 8),
          Expanded(
            child: Text(titulo,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 14),
        filho,
      ]),
    );
  }

  Widget _cabecalho(PainelDados d, Metricas m, TecnicoPainel? t) {
    final linhas = <String>[
      'Período: ${fmtData(d.inicio)} a ${fmtData(d.fim)}',
      if (t == null) '${d.tecnicos.length} técnico(s) cadastrado(s)',
      if (t != null && (t.telefone ?? '').isNotEmpty) 'Tel.: ${t.telefone}',
      if (t != null && (t.email ?? '').isNotEmpty) t.email!,
      if (t != null && (t.cidade ?? '').isNotEmpty) t.cidade!,
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: AppCores.primaria.withValues(alpha: 0.18),
          child: Icon(
            t == null ? Icons.groups_2_rounded : Icons.engineering_rounded,
            color: AppCores.primaria,
            size: 28,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.nome,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 20,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(linhas.join('  •  '),
                style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12.5)),
          ]),
        ),
      ]),
    );
  }

  Widget _kpis(Metricas m, MediaBase media, bool individual) {
    String? vsMedia(String v) => individual && media.quantidade > 0 ? 'Média da base: $v' : null;
    String dec(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

    final itens = <_KpiDados>[
      _KpiDados('Total de OS', '${m.total}', Icons.assignment_outlined,
          AppCores.primaria, vsMedia(dec(media.total))),
      _KpiDados('Concluídas', '${m.concluidas}', Icons.verified_rounded,
          AppCores.concluido, vsMedia(dec(media.concluidas))),
      _KpiDados('Taxa de conclusão', fmtPct(m.taxaConclusao), Icons.percent_rounded,
          AppCores.graficoAzul, vsMedia(fmtPct(media.taxaConclusao))),
      _KpiDados('Cliente ausente', fmtPct(m.taxaAusente), Icons.person_off_outlined,
          AppCores.ausente, vsMedia(fmtPct(media.taxaAusente))),
      _KpiDados('Km rodados', fmtKm(m.km), Icons.route_rounded,
          AppCores.graficoLaranja, vsMedia(fmtKm(media.km))),
      _KpiDados('Tempo médio', fmtMinutos(m.tempoMedioMin), Icons.timer_outlined,
          AppCores.graficoRoxo, vsMedia(fmtMinutos(media.tempoMedioMin))),
      _KpiDados('Pontualidade', m.comJanela == 0 ? '-' : fmtPct(m.pontualidade),
          Icons.schedule_rounded, AppCores.alerta,
          vsMedia(media.pontualidade == 0 ? '-' : fmtPct(media.pontualidade))),
      if (_financeiro)
        _KpiDados('Faturado', fmtMoeda(m.faturado), Icons.attach_money_rounded,
            AppCores.receita, vsMedia(fmtMoeda(media.faturado)))
      else
        _KpiDados('OS por dia ativo', dec(m.osPorDia), Icons.speed_rounded,
            AppCores.receita, null),
    ];

    return LayoutBuilder(builder: (context, c) {
      final n = c.maxWidth > 900 ? 4 : (c.maxWidth > 560 ? 3 : 2);
      final w = (c.maxWidth - 12 * (n - 1)) / n;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final i in itens) SizedBox(width: w, child: _KpiCard(i))],
      );
    });
  }

  Widget _situacao(Metricas m) {
    final cats = [
      CatStatus.concluida,
      CatStatus.andamento,
      CatStatus.pendente,
      CatStatus.cancelada,
      CatStatus.ausente,
    ];
    final qtds = [m.concluidas, m.andamento, m.pendentes, m.canceladas, m.ausentes];
    final cores = [
      AppCores.concluido,
      AppCores.emAndamento,
      AppCores.pendente,
      AppCores.cancelado,
      AppCores.ausente,
    ];
    if (m.total == 0) return _vazio();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 16,
          child: Row(children: [
            for (var i = 0; i < cats.length; i++)
              if (qtds[i] > 0)
                Expanded(flex: qtds[i], child: Container(color: cores[i])),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 18, runSpacing: 8, children: [
        for (var i = 0; i < cats.length; i++)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: cores[i], shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text('${nomeCategoria(cats[i])}: ${qtds[i]} (${fmtPct(qtds[i] / m.total)})',
                style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12.5)),
          ]),
      ]),
    ]);
  }

  Widget _serie(Metricas m) {
    final maximo = m.serie.map((e) => e.total).fold<int>(1, (a, b) => b > a ? b : a);
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: m.serie.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final s = m.serie[i];
          const alturaMax = 130.0;
          return SizedBox(
            width: 34,
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text('${s.total}',
                  style: const TextStyle(color: AppCores.textoSecundario, fontSize: 10.5)),
              const SizedBox(height: 3),
              Stack(alignment: Alignment.bottomCenter, children: [
                Container(
                  width: 22,
                  height: alturaMax * s.total / maximo,
                  decoration: BoxDecoration(
                    color: AppCores.primaria.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                Container(
                  width: 22,
                  height: alturaMax * s.concluidas / maximo,
                  decoration: BoxDecoration(
                    color: AppCores.concluido,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ]),
              const SizedBox(height: 5),
              Text(s.rotulo,
                  maxLines: 1,
                  style: const TextStyle(color: AppCores.textoCinza, fontSize: 9.5)),
            ]),
          );
        },
      ),
    );
  }

  Widget _ranking(PainelDados d, MediaBase media) {
    final pares = [
      for (final t in d.tecnicos) MapEntry(t.id, d.calcular(tecnicoId: t.id)),
    ]..sort((a, b) {
        final c = b.value.concluidas.compareTo(a.value.concluidas);
        return c != 0 ? c : b.value.total.compareTo(a.value.total);
      });
    final total = d.calcular();

    DataCell c(String t, {bool forte = false}) => DataCell(Text(t,
        style: TextStyle(
            color: forte ? AppCores.textoPrincipal : AppCores.textoSecundario,
            fontWeight: forte ? FontWeight.w700 : FontWeight.w400,
            fontSize: 12.5)));

    final cols = <String>[
      'Técnico', 'OS', 'Concl.', 'Taxa', 'Ausente', 'Km', 'Tempo médio',
      if (_financeiro) 'Faturado',
      if (_gastos && d.gastosDisponiveis) 'Gastos',
    ];

    List<DataCell> linha(String nome, Metricas x, {bool forte = false}) => [
          c(nome, forte: true),
          c('${x.total}', forte: forte),
          c('${x.concluidas}', forte: forte),
          c(fmtPct(x.taxaConclusao), forte: forte),
          c(fmtPct(x.taxaAusente), forte: forte),
          c(fmtKm(x.km), forte: forte),
          c(fmtMinutos(x.tempoMedioMin), forte: forte),
          if (_financeiro) c(fmtMoeda(x.faturado), forte: forte),
          if (_gastos && d.gastosDisponiveis) c(fmtMoeda(x.gastosAprovados), forte: forte),
        ];

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Toque em um técnico para abrir o painel individual.',
          style: TextStyle(color: AppCores.textoCinza, fontSize: 12)),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 38,
          dataRowMinHeight: 38,
          dataRowMaxHeight: 42,
          columnSpacing: 22,
          showCheckboxColumn: false,
          columns: [
            for (final h in cols)
              DataColumn(
                  label: Text(h,
                      style: const TextStyle(
                          color: AppCores.textoPrincipal,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5))),
          ],
          rows: [
            for (final par in pares)
              DataRow(
                onSelectChanged: (_) => setState(() => _tecnicoId = par.key),
                cells: linha(par.value.nome, par.value),
              ),
            DataRow(
              color: WidgetStatePropertyAll(AppCores.primaria.withValues(alpha: 0.10)),
              cells: [
                c('Média por técnico', forte: true),
                c(media.total.toStringAsFixed(1).replaceAll('.', ','), forte: true),
                c(media.concluidas.toStringAsFixed(1).replaceAll('.', ','), forte: true),
                c(fmtPct(media.taxaConclusao), forte: true),
                c(fmtPct(media.taxaAusente), forte: true),
                c(fmtKm(media.km), forte: true),
                c(fmtMinutos(media.tempoMedioMin), forte: true),
                if (_financeiro) c(fmtMoeda(media.faturado), forte: true),
                if (_gastos && d.gastosDisponiveis) c(fmtMoeda(media.gastos), forte: true),
              ],
            ),
            DataRow(
              color: WidgetStatePropertyAll(AppCores.concluido.withValues(alpha: 0.10)),
              cells: linha('Total da base', total, forte: true),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _economiaBloco(EconomiaRota e) {
    if (!e.temDados) {
      return const Text(
        'Ainda não há dados suficientes. A economia aparece quando um técnico '
        'conclui 2 ou mais atendimentos no mesmo dia, com endereço localizado '
        'e horário de chegada registrado, e o técnico (ou a base) tem '
        'endereço com coordenadas.',
        style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
      );
    }

    final valores = <(String, String, IconData)>[
      (fmtKm(e.kmEconomizados < 0 ? 0 : e.kmEconomizados), 'km a menos',
          Icons.route_rounded),
      (fmtMinutos(e.minutosEconomizados), 'de tempo na estrada',
          Icons.timer_outlined),
      if (e.custoEconomizado > 0)
        (fmtMoeda(e.custoEconomizado), 'em combustível',
            Icons.local_gas_station_outlined),
      if (e.atendimentosExtras >= 0.5)
        ('~${e.atendimentosExtras.round()}', 'atendimentos a mais possíveis',
            Icons.add_task_rounded),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        for (final v in valores)
          Container(
            width: 190,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.primaria.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(v.$3, size: 18, color: AppCores.primaria),
              const SizedBox(height: 6),
              Text(v.$1,
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 20,
                      fontWeight: FontWeight.w800)),
              Text(v.$2,
                  style: const TextStyle(
                      color: AppCores.textoSecundario, fontSize: 12)),
            ]),
          ),
      ]),
      const SizedBox(height: 12),
      Text(
        e.kmEconomizados > 0
            ? 'Redução de ${fmtPct(e.percentual)} no km: ${fmtKm(e.kmSeguida)} '
                'na rota seguida contra ${fmtKm(e.kmCadastro)} na ordem de cadastro.'
            : 'Neste período a rota seguida não ficou menor que a ordem de cadastro.',
        style: const TextStyle(
            color: AppCores.textoPrincipal,
            fontSize: 13,
            fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 6),
      Text(
        'Estimativa com ${e.osAnalisadas} atendimentos em ${e.dias} '
        '${e.dias == 1 ? 'dia' : 'dias'} de ${e.tecnicos} '
        '${e.tecnicos == 1 ? 'técnico' : 'técnicos'}. Compara a ordem em que '
        'as visitas foram feitas com a ordem em que as OS foram cadastradas, '
        'usando distância em linha reta x 1,25 e as velocidades configuradas.',
        style: const TextStyle(color: AppCores.textoCinza, fontSize: 11.5),
      ),
    ]);
  }

  Widget _linhaValor(String r, String v, {bool forte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(
            child: Text(r,
                style: TextStyle(
                    color: forte ? AppCores.textoPrincipal : AppCores.textoSecundario,
                    fontWeight: forte ? FontWeight.w700 : FontWeight.w400,
                    fontSize: 13.5)),
          ),
          Text(v,
              style: TextStyle(
                  color: AppCores.textoPrincipal,
                  fontWeight: forte ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13.5)),
        ]),
      );

  Widget _financeiroBloco(Metricas m, MediaBase media, bool individual) {
    return Column(children: [
      _linhaValor('Total faturado', fmtMoeda(m.faturado), forte: true),
      _linhaValor('   Mão de obra', fmtMoeda(m.maoObra)),
      _linhaValor('   Peças', fmtMoeda(m.pecas)),
      _linhaValor('   Deslocamento', fmtMoeda(m.deslocamento)),
      const Divider(color: AppCores.bordaEscura),
      _linhaValor('Já recebido', fmtMoeda(m.recebido)),
      _linhaValor('A receber', fmtMoeda(m.aReceber)),
      _linhaValor('Ticket médio por OS', fmtMoeda(m.ticketMedio)),
      if (individual && media.quantidade > 0)
        _linhaValor('Ticket médio da base', fmtMoeda(media.ticketMedio)),
      if (_gastos && _dados!.gastosDisponiveis) ...[
        const Divider(color: AppCores.bordaEscura),
        _linhaValor('Gastos aprovados', fmtMoeda(m.gastosAprovados)),
        _linhaValor('Resultado (faturado - gastos aprovados)', fmtMoeda(m.resultado),
            forte: true),
      ],
    ]);
  }

  Widget _gastosBloco(PainelDados d, Metricas m) {
    if (!d.gastosDisponiveis) {
      return const Text('Não foi possível carregar os gastos dos técnicos.',
          style: TextStyle(color: AppCores.textoSecundario));
    }
    final cats = m.gastosPorCategoria.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maximo = cats.isEmpty ? 1.0 : cats.first.value;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _linhaValor('Aprovados', fmtMoeda(m.gastosAprovados), forte: true),
      _linhaValor('Pendentes de revisão', fmtMoeda(m.gastosPendentes)),
      _linhaValor('Rejeitados', fmtMoeda(m.gastosRejeitados)),
      _linhaValor('Total lançado', fmtMoeda(m.gastosTotal)),
      if (cats.isNotEmpty) ...[
        const Divider(color: AppCores.bordaEscura),
        for (final e in cats)
          _barraH(e.key, fmtMoeda(e.value), e.value / maximo, AppCores.despesa),
      ],
    ]);
  }

  Widget _barraH(String rotulo, String valor, double fracao, Color cor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(rotulo,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12.5)),
            ),
            Text(valor,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fracao.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: AppCores.glass,
              valueColor: AlwaysStoppedAnimation(cor),
            ),
          ),
        ]),
      );

  Widget _cartaoBarras(String titulo, IconData icone, List<ItemRanking> itens) {
    final maximo = itens.isEmpty ? 1 : itens.map((e) => e.valor).reduce((a, b) => a > b ? a : b);
    return _cartao(
      titulo,
      icone,
      itens.isEmpty || maximo == 0
          ? _vazio()
          : Column(children: [
              for (final i in itens)
                _barraH(i.rotulo, '${i.valor}', i.valor / maximo, AppCores.primaria),
            ]),
    );
  }

  Widget _listaOs(PainelDados d, TecnicoPainel t) {
    final lista = d.osDoTecnico(t.id);
    if (lista.isEmpty) return _vazio();
    final visiveis = _verTodasOs ? lista : lista.take(25).toList();

    return Column(children: [
      for (final o in visiveis)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppCores.fundoEscuro,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: Row(children: [
            Container(
              width: 4,
              height: 38,
              decoration: BoxDecoration(
                color: _corStatus(o.status),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('OS ${o.numero} - ${o.cliente}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontWeight: FontWeight.w600,
                        fontSize: 13)),
                const SizedBox(height: 2),
                Text('${o.servico}  •  ${o.cidade}  •  ${fmtData(o.data)}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppCores.textoCinza, fontSize: 11.5)),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(nomeCategoria(o.status),
                  style: TextStyle(
                      color: _corStatus(o.status),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700)),
              if (_financeiro && o.status == CatStatus.concluida)
                Text(fmtMoeda(o.faturado),
                    style: const TextStyle(color: AppCores.textoSecundario, fontSize: 11.5)),
            ]),
          ]),
        ),
      if (lista.length > 25)
        TextButton(
          onPressed: () => setState(() => _verTodasOs = !_verTodasOs),
          child: Text(_verTodasOs ? 'Mostrar menos' : 'Ver todas (${lista.length})'),
        ),
    ]);
  }

  Color _corStatus(CatStatus s) {
    switch (s) {
      case CatStatus.concluida:
        return AppCores.concluido;
      case CatStatus.andamento:
        return AppCores.emAndamento;
      case CatStatus.pendente:
        return AppCores.pendente;
      case CatStatus.cancelada:
        return AppCores.cancelado;
      case CatStatus.ausente:
        return AppCores.ausente;
    }
  }

  Widget _vazio() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('Sem dados no período.',
            style: TextStyle(color: AppCores.textoCinza)),
      );
}

class _KpiDados {
  final String rotulo, valor;
  final IconData icone;
  final Color cor;
  final String? sub;
  const _KpiDados(this.rotulo, this.valor, this.icone, this.cor, this.sub);
}

class _KpiCard extends StatelessWidget {
  final _KpiDados d;
  const _KpiCard(this.d);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: d.cor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(d.icone, size: 16, color: d.cor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(d.rotulo,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12)),
          ),
        ]),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(d.valor,
              style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 22,
                  fontWeight: FontWeight.w800)),
        ),
        if (d.sub != null) ...[
          const SizedBox(height: 3),
          Text(d.sub!,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 11)),
        ],
      ]),
    );
  }
}
