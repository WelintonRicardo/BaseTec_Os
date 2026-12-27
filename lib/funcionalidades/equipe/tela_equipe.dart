import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../compartilhado/tema_cores.dart';
import '../painel_tecnicos/painel_modelos.dart';
import '../painel_tecnicos/painel_servico.dart';
import 'equipe_modelos.dart';
import 'equipe_pdf.dart';
import 'equipe_repositorio.dart';

/// Painel da equipe: jornada, uso do sistema, desempenho e desligamento.
/// Somente o gestor (o menu só mostra para ele; o banco também restringe).
class TelaEquipe extends StatefulWidget {
  const TelaEquipe({super.key});

  @override
  State<TelaEquipe> createState() => _TelaEquipeState();
}

class _TelaEquipeState extends State<TelaEquipe> {
  final _repo = EquipeRepositorio();

  int _dias = 30;
  bool _carregando = true;
  bool _gerandoPdf = false;
  String? _erro;
  String _empresaNome = 'Empresa';
  DateTime _inicio = DateTime.now();
  DateTime _fim = DateTime.now();
  List<LinhaEquipe> _linhas = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final agora = DateTime.now();
      final inicio = DateTime(agora.year, agora.month, agora.day)
          .subtract(Duration(days: _dias - 1));

      final funcionarios = await _repo.funcionarios();

      List<SessaoEquipe> sessoes;

      try {
        sessoes = await _repo.sessoes(inicio);
      } catch (e) {
        final t = e.toString();

        throw (t.contains('does not exist') ||
                t.contains('PGRST205') ||
                t.contains('42P01'))
            ? 'Rode o arquivo 23_painel_equipe.sql no SQL Editor do Supabase.'
            : t;
      }

      PainelDados? painel;

      try {
        painel = await PainelServico().carregar(
          inicio: inicio,
          fim: agora,
          incluirGastos: false,
        );
      } catch (_) {
        painel = null; // o desempenho nas OS é opcional aqui
      }

      final linhas = <LinhaEquipe>[];

      for (final f in funcionarios) {
        final minhas = sessoes.where((s) => s.userId == f.userId).toList();

        var desempenho = const DesempenhoFuncionario();

        if (painel != null && f.ehTecnico) {
          for (final t in painel.tecnicos) {
            if (t.userId != f.userId) continue;

            final m = painel.calcular(tecnicoId: t.id);

            desempenho = DesempenhoFuncionario(
              concluidas: m.concluidas,
              total: m.total,
              osPorDia:
                  m.diasComAtividade == 0 ? 0 : m.concluidas / m.diasComAtividade,
              tempoAtendimentoMin: m.tempoMedioMin,
              pontualidade: m.comJanela == 0 ? null : m.pontualidade,
            );
            break;
          }
        }

        linhas.add(LinhaEquipe(
          funcionario: f,
          jornada: ResumoJornada.deSessoes(minhas),
          desempenho: desempenho,
          online: minhas.any((s) => s.onlineAgora),
          sessoes: minhas,
        ));
      }

      if (!mounted) return;

      setState(() {
        _empresaNome = painel?.empresaNome ?? _empresaNome;
        _inicio = inicio;
        _fim = agora;
        _linhas = linhas;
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

  // ====================================================================
  // AÇÕES
  // ====================================================================

  void _aviso(String msg, {bool ok = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? AppCores.concluido : Colors.redAccent,
    ));
  }

  Future<void> _pdf(List<LinhaEquipe> linhas, {required bool imprimir}) async {
    setState(() => _gerandoPdf = true);

    try {
      final bytes = await EquipePdf.gerar(
        empresaNome: _empresaNome,
        inicio: _inicio,
        fim: _fim,
        linhas: linhas,
      );

      final nome = linhas.length == 1
          ? 'jornada_${linhas.first.funcionario.nome.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}'
          : 'jornada_equipe';

      if (imprimir) {
        await EquipePdf.imprimir(bytes, nome);
      } else {
        await EquipePdf.compartilhar(bytes, nome);
      }
    } catch (e) {
      _aviso('Não foi possível gerar o PDF: $e');
    }

    if (mounted) setState(() => _gerandoPdf = false);
  }

  Future<void> _desligar(FuncionarioEquipe f) async {
    final motivo = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: Text('Desligar ${f.nome}?',
            style: const TextStyle(color: AppCores.textoPrincipal)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
              'O funcionário não conseguirá mais entrar no sistema e não poderá '
              'receber novas OS. O histórico de OS e de jornada é mantido. '
              'Quem já está conectado pode continuar por até 1 hora. '
              'As OS já atribuídas a ele continuam com ele: reatribua se precisar.\n\n'
              'Você pode reativar o acesso depois.',
              style: TextStyle(color: AppCores.textoSecundario, height: 1.35),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: motivo,
              maxLength: 300,
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: const InputDecoration(
                labelText: 'Motivo (opcional)',
                counterText: '',
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppCores.despesa),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desligar'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final erro = await _repo.chamar({
      'acao': 'desligar_funcionario',
      'user_id': f.userId,
      'motivo': motivo.text.trim(),
    });

    if (erro != null) {
      _aviso(erro);
      return;
    }

    _aviso('${f.nome} foi desligado.', ok: true);
    await _carregar();
  }

  Future<void> _reativar(FuncionarioEquipe f) async {
    final erro = await _repo.chamar({
      'acao': 'reativar_funcionario',
      'user_id': f.userId,
    });

    if (erro != null) {
      _aviso(erro);
      return;
    }

    _aviso('${f.nome} foi reativado.', ok: true);
    await _carregar();
  }

  Future<void> _abrirDetalhe(LinhaEquipe l) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _DetalheFuncionario(
        linha: l,
        inicio: _inicio,
        fim: _fim,
        gerandoPdf: _gerandoPdf,
        aoPdf: (imprimir) => _pdf([l], imprimir: imprimir),
        aoDesligar: () => _desligar(l.funcionario),
        aoReativar: () => _reativar(l.funcionario),
      ),
    ));
  }

  // ====================================================================
  // TELA
  // ====================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: const Text('Equipe e jornada'),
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
              tooltip: 'Imprimir / PDF da equipe',
              color: AppCores.cardEscuro,
              enabled: !_carregando && _linhas.isNotEmpty,
              icon: const Icon(Icons.print_rounded),
              onSelected: (v) => _pdf(_linhas, imprimir: v == 'imprimir'),
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'imprimir',
                    child: Text('Imprimir',
                        style: TextStyle(color: AppCores.textoPrincipal))),
                PopupMenuItem(
                    value: 'pdf',
                    child: Text('Salvar / compartilhar PDF',
                        style: TextStyle(color: AppCores.textoPrincipal))),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppCores.navbar,
        border: Border(bottom: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final d in const [7, 15, 30, 60, 90])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('$d dias'),
                selected: _dias == d,
                onSelected: (_) {
                  _dias = d;
                  _carregar();
                },
              ),
            ),
        ]),
      ),
    );
  }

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
            ElevatedButton(
                onPressed: _carregar, child: const Text('Tentar novamente')),
          ]),
        ),
      );
    }

    if (_linhas.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Nenhum funcionário cadastrado ainda.',
              style: TextStyle(color: AppCores.textoSecundario)),
        ),
      );
    }

    final ativos = _linhas.where((l) => !l.funcionario.desligado).toList();
    final online = ativos.where((l) => l.online).length;
    final comUso = ativos.where((l) => l.jornada.diasTrabalhados > 0).toList();
    final usoMedio = comUso.isEmpty
        ? 0.0
        : comUso.fold<double>(0, (s, l) => s + l.jornada.usoMedioMin) /
            comUso.length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 12, runSpacing: 12, children: [
                _kpi('Funcionários ativos', '${ativos.length}',
                    Icons.groups_2_rounded),
                _kpi('Online agora', '$online', Icons.circle,
                    cor: AppCores.concluido),
                _kpi('Uso médio por dia', fmtDuracao(usoMedio),
                    Icons.timer_outlined),
              ]),
              const SizedBox(height: 16),
              for (final l in _linhas) _cartaoFuncionario(l),
              const SizedBox(height: 8),
              const Text(
                'Jornada e locais são guardados por 90 dias e depois apagados '
                'automaticamente. Imprima ou salve o PDF para manter o registro.',
                style: TextStyle(color: AppCores.textoCinza, fontSize: 11.5),
              ),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _kpi(String titulo, String valor, IconData icone,
      {Color cor = AppCores.primaria}) {
    return Container(
      width: 200,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, size: 18, color: cor),
        const SizedBox(height: 6),
        Text(valor,
            style: const TextStyle(
                color: AppCores.textoPrincipal,
                fontSize: 22,
                fontWeight: FontWeight.w800)),
        Text(titulo,
            style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12)),
      ]),
    );
  }

  Widget _cartaoFuncionario(LinhaEquipe l) {
    final f = l.funcionario;
    final j = l.jornada;

    final (rotulo, cor) = f.desligado
        ? ('Desligado', AppCores.despesa)
        : l.online
            ? ('Online', AppCores.concluido)
            : ('Offline', AppCores.textoCinza);

    return InkWell(
      onTap: () => _abrirDetalhe(l),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.nome,
                    style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
                Text(f.rotuloTipo,
                    style: const TextStyle(
                        color: AppCores.textoSecundario, fontSize: 12)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(rotulo,
                  style: TextStyle(
                      color: cor, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppCores.textoCinza),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 18, runSpacing: 6, children: [
            _mini('Dias com acesso', '${j.diasTrabalhados}'),
            _mini('Entrada média', fmtHoraDoDia(j.entradaMediaMin)),
            _mini('Saída média', fmtHoraDoDia(j.saidaMediaMin)),
            _mini('Uso médio/dia', fmtDuracao(j.usoMedioMin)),
            if (f.ehTecnico) ...[
              _mini('OS concluídas', '${l.desempenho.concluidas}'),
              _mini('OS/dia',
                  l.desempenho.osPorDia.toStringAsFixed(1).replaceAll('.', ',')),
              _mini('Tempo médio da OS',
                  fmtDuracao(l.desempenho.tempoAtendimentoMin)),
            ],
          ]),
        ]),
      ),
    );
  }

  Widget _mini(String titulo, String valor) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(valor,
          style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 13.5,
              fontWeight: FontWeight.w700)),
      Text(titulo,
          style: const TextStyle(color: AppCores.textoCinza, fontSize: 11)),
    ]);
  }
}

// ======================================================================
// DETALHE DO FUNCIONÁRIO
// ======================================================================

class _DetalheFuncionario extends StatelessWidget {
  const _DetalheFuncionario({
    required this.linha,
    required this.inicio,
    required this.fim,
    required this.gerandoPdf,
    required this.aoPdf,
    required this.aoDesligar,
    required this.aoReativar,
  });

  final LinhaEquipe linha;
  final DateTime inicio;
  final DateTime fim;
  final bool gerandoPdf;
  final Future<void> Function(bool imprimir) aoPdf;
  final Future<void> Function() aoDesligar;
  final Future<void> Function() aoReativar;

  Future<void> _abrirMapa(double lat, double lng) async {
    try {
      await launchUrl(Uri.parse(urlMapa(lat, lng)),
          mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final f = linha.funcionario;
    final j = linha.jornada;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: Text(f.nome),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Imprimir / PDF',
            color: AppCores.cardEscuro,
            icon: const Icon(Icons.print_rounded),
            onSelected: (v) => aoPdf(v == 'imprimir'),
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'imprimir',
                  child: Text('Imprimir',
                      style: TextStyle(color: AppCores.textoPrincipal))),
              PopupMenuItem(
                  value: 'pdf',
                  child: Text('Salvar / compartilhar PDF',
                      style: TextStyle(color: AppCores.textoPrincipal))),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  '${f.rotuloTipo}${f.email == null ? '' : ' - ${f.email}'}',
                  style: const TextStyle(color: AppCores.textoSecundario),
                ),
                if (f.desligado)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Desligado em ${fmtDia(f.desligadoEm!)}'
                      '${(f.motivoDesligamento ?? '').isEmpty ? '' : ' - ${f.motivoDesligamento}'}',
                      style: const TextStyle(color: AppCores.despesa),
                    ),
                  ),
                const SizedBox(height: 14),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  _caixa('Dias com acesso', '${j.diasTrabalhados}'),
                  _caixa('Entrada média', fmtHoraDoDia(j.entradaMediaMin)),
                  _caixa('Saída média', fmtHoraDoDia(j.saidaMediaMin)),
                  _caixa('Jornada média', fmtDuracao(j.jornadaMediaMin)),
                  _caixa('Uso médio por dia', fmtDuracao(j.usoMedioMin)),
                  if (f.ehTecnico) ...[
                    _caixa('OS concluídas', '${linha.desempenho.concluidas}'),
                    _caixa(
                        'Média de OS por dia',
                        linha.desempenho.osPorDia
                            .toStringAsFixed(1)
                            .replaceAll('.', ',')),
                    _caixa('Tempo médio da OS',
                        fmtDuracao(linha.desempenho.tempoAtendimentoMin)),
                    if (linha.desempenho.pontualidade != null)
                      _caixa('Pontualidade',
                          '${(linha.desempenho.pontualidade! * 100).round()}%'),
                  ],
                ]),
                const SizedBox(height: 18),
                const Text('Entradas e saídas',
                    style: TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (j.dias.isEmpty)
                  const Text(
                    'Sem registros de acesso neste período. Os registros começam '
                    'quando o funcionário entra no app depois desta atualização.',
                    style: TextStyle(color: AppCores.textoSecundario),
                  ),
                for (final d in j.dias) _linhaDia(d),
                const SizedBox(height: 18),
                if (f.desligado)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await aoReativar();
                      if (context.mounted) Navigator.pop(context);
                    },
                    icon: const Icon(Icons.restore_rounded),
                    label: const Text('Reativar acesso'),
                  )
                else
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppCores.despesa),
                    onPressed: () async {
                      await aoDesligar();
                      if (context.mounted) Navigator.pop(context);
                    },
                    icon: const Icon(Icons.person_off_rounded),
                    label: const Text('Desligar funcionário'),
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _caixa(String t, String v) {
    return Container(
      width: 170,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v,
            style: const TextStyle(
                color: AppCores.textoPrincipal,
                fontSize: 17,
                fontWeight: FontWeight.w800)),
        Text(t, style: const TextStyle(color: AppCores.textoSecundario, fontSize: 11.5)),
      ]),
    );
  }

  Widget _local(String rotulo, DateTime? hora, double? lat, double? lng,
      {String? nota}) {
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$rotulo ${fmtHora(hora)}${nota ?? ''}',
            style: const TextStyle(
                color: AppCores.textoPrincipal, fontWeight: FontWeight.w700)),
        if (lat != null && lng != null)
          InkWell(
            onTap: () => _abrirMapa(lat, lng),
            child: Text('${fmtLocal(lat, lng)}  (ver no mapa)',
                style: const TextStyle(color: AppCores.primaria, fontSize: 11.5)),
          )
        else
          const Text('local não informado',
              style: TextStyle(color: AppCores.textoCinza, fontSize: 11.5)),
      ]),
    );
  }

  Widget _linhaDia(DiaJornada d) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(fmtDia(d.dia),
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontWeight: FontWeight.w600)),
          ),
          Text('Uso ${fmtDuracao(d.minutosUso)} - ${d.sessoes} '
              '${d.sessoes == 1 ? 'sessão' : 'sessões'}',
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 11.5)),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _local('Entrou', d.entrada, d.primeira.loginLat, d.primeira.loginLng),
          const SizedBox(width: 10),
          _local('Saiu', d.saida, d.ultima.fimLat, d.ultima.fimLng,
              nota: d.ultima.aberta
                  ? ' (em uso)'
                  : d.ultima.saiuSemSair
                      ? ' (estimado)'
                      : null),
        ]),
      ]),
    );
  }
}
