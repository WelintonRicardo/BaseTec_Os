import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../compartilhado/regras/regras_os.dart';
import '../../compartilhado/tema_cores.dart';
import 'almoco_service.dart';

/// Painel de almoço do técnico: iniciar/finalizar o almoço, agendar e ver o
/// histórico. Ao iniciar, a base é avisada na hora (tempo real).
class TelaAlmocoTecnico extends StatefulWidget {
  const TelaAlmocoTecnico({super.key});

  @override
  State<TelaAlmocoTecnico> createState() => _TelaAlmocoTecnicoState();
}

class _TelaAlmocoTecnicoState extends State<TelaAlmocoTecnico> {
  final AlmocoMonitor _monitor = AlmocoMonitor.instancia;

  bool _carregando = true;
  bool _agindo = false;

  List<AlmocoTecnico> _historico = [];
  String? _osExecucao; // número da OS em execução
  String? _osDeslocamento; // número da OS em deslocamento
  ({String? inicio, String? fim}) _empresa = (inicio: null, fim: null);

  int _duracao = 60;
  final List<int> _duracoes = [30, 45, 60, 90, 120];
  bool _libera90 = false;
  bool _libera120 = false;

  // Até 60 min sempre; 90 min e 2 h só se o gestor liberou.
  bool _liberada(int d) => d <= 60 || (d <= 90 ? _libera90 : _libera120);

  DateTime _dataAgenda = DateTime.now();
  TimeOfDay _iniAgenda = const TimeOfDay(hour: 12, minute: 0);
  TimeOfDay _fimAgenda = const TimeOfDay(hour: 13, minute: 0);

  Timer? _relogio;

  @override
  void initState() {
    super.initState();
    _monitor.atual.addListener(_aoMudarAlmoco);
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _monitor.atual.value != null) setState(() {});
    });
    _carregar();
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _monitor.atual.removeListener(_aoMudarAlmoco);
    super.dispose();
  }

  void _aoMudarAlmoco() {
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------
  // Dados
  // ---------------------------------------------------------------

  Future<void> _carregar() async {
    try {
      await _monitor.atualizar();

      final resultados = await Future.wait([
        AlmocoService.historico(),
        AlmocoService.horarioDaEmpresaHoje(),
        _osDeHoje(),
        AlmocoService.duracoesLiberadas(),
      ]);

      if (!mounted) return;

      final empresa = resultados[1] as ({String? inicio, String? fim});

      final lib = resultados[3] as ({bool m90, bool m120});

      setState(() {
        _libera90 = lib.m90;
        _libera120 = lib.m120;
        _historico = resultados[0] as List<AlmocoTecnico>;
        _empresa = empresa;
        _carregando = false;
      });

      _ajustarDuracaoPadrao();
    } catch (e) {
      if (!mounted) return;
      setState(() => _carregando = false);
      _aviso('Erro ao carregar: $e');
    }
  }

  Future<void> _osDeHoje() async {
    _osExecucao = null;
    _osDeslocamento = null;

    final t = await AlmocoService.tecnico();
    if (t == null) return;

    final agora = DateTime.now();
    final ini = DateTime(agora.year, agora.month, agora.day);
    final fim = ini.add(const Duration(days: 1));

    final r = await Supabase.instance.client
        .from('ordens_servico')
        .select('numero_os, status, deletado')
        .eq('tecnico_id', t['id']!)
        .gte('janela_inicio_agendada', ini.toUtc().toIso8601String())
        .lt('janela_inicio_agendada', fim.toUtc().toIso8601String());

    for (final o in r) {
      if (o['deletado'] == true) continue;

      final s = RegrasOS.normalizarStatus(o['status']?.toString());
      final n = (o['numero_os'] ?? '').toString();

      if (s == 'EM EXECUCAO') _osExecucao = n;
      if (s == 'EM DESLOCAMENTO') _osDeslocamento = n;
    }
  }

  int? _minutosEntre(String? a, String? b) {
    if (a == null || b == null) return null;

    int? m(String h) {
      final p = h.split(':');
      if (p.length < 2) return null;
      final hh = int.tryParse(p[0]);
      final mm = int.tryParse(p[1]);
      return hh == null || mm == null ? null : hh * 60 + mm;
    }

    final x = m(a);
    final y = m(b);

    return x == null || y == null || y <= x ? null : y - x;
  }

  // Duração sugerida = almoço cadastrado pela empresa (se houver).
  void _ajustarDuracaoPadrao() {
    final d = _minutosEntre(_empresa.inicio, _empresa.fim);

    if (d == null || d < 5 || d > 240) return;

    // Só adota a duração da empresa se ela estiver entre as permitidas.
    if (!_duracoes.contains(d) || !_liberada(d)) return;

    setState(() => _duracao = d);
  }

  // ---------------------------------------------------------------
  // Ações
  // ---------------------------------------------------------------

  void _aviso(String msg, {bool ok = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: ok ? AppCores.concluido : null,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  Future<void> _iniciar() async {
    if (_agindo) return;

    if (_osExecucao != null) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Atendimento em andamento'),
          content: Text(
            'Você está com a OS $_osExecucao em atendimento. '
            'Conclua ou pause o atendimento antes de iniciar o almoço.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
      return;
    }

    if (_osDeslocamento != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Você está em deslocamento'),
          content: Text(
            'A OS $_osDeslocamento volta para "pendente" e o GPS do trajeto '
            'é encerrado (o km já rodado fica salvo). Ao voltar do almoço, '
            'você retoma o deslocamento.\n\nIniciar o almoço agora?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Iniciar almoço'),
            ),
          ],
        ),
      );

      if (ok != true) return;
    }

    setState(() => _agindo = true);

    try {
      final r = await AlmocoService.iniciar(_duracao);

      if (r['sucesso'] != true) {
        _aviso((r['mensagem'] ?? 'Não foi possível iniciar o almoço.').toString());
        return;
      }

      _monitor.definirAtual(
        AlmocoTecnico.fromMap(Map<String, dynamic>.from(r['almoco'] as Map)),
      );

      _aviso('Almoço iniciado. A base foi avisada. Bom apetite!', ok: true);

      await _carregar();
    } catch (e) {
      _aviso('Não foi possível iniciar o almoço: $e');
    } finally {
      if (mounted) setState(() => _agindo = false);
    }
  }

  Future<void> _voltar() async {
    if (_agindo) return;

    setState(() => _agindo = true);

    try {
      await _monitor.voltarAoTrabalho();
      _aviso('Bom retorno! Seu almoço foi finalizado.', ok: true);
      await _carregar();
    } catch (e) {
      _aviso('Não foi possível finalizar o almoço: $e');
    } finally {
      if (mounted) setState(() => _agindo = false);
    }
  }

  Future<void> _agendar() async {
    if (_agindo) return;

    setState(() => _agindo = true);

    try {
      final r = await AlmocoService.agendar(_dataAgenda, _iniAgenda, _fimAgenda);

      if (r['sucesso'] != true) {
        _aviso((r['mensagem'] ?? 'Não foi possível agendar.').toString());
        return;
      }

      _aviso('Almoço agendado.', ok: true);
      await _carregar();
    } catch (e) {
      _aviso('Não foi possível agendar: $e');
    } finally {
      if (mounted) setState(() => _agindo = false);
    }
  }

  Future<void> _cancelarAgendado(AlmocoTecnico a) async {
    try {
      await AlmocoService.cancelarAgendado(a.id);
      await _carregar();
    } catch (e) {
      _aviso('Não foi possível cancelar: $e');
    }
  }

  // ---------------------------------------------------------------
  // Formatação
  // ---------------------------------------------------------------

  String _dois(int n) => n.toString().padLeft(2, '0');

  String _hhmm(DateTime d) => '${_dois(d.hour)}:${_dois(d.minute)}';

  String _hhmmT(TimeOfDay t) => '${_dois(t.hour)}:${_dois(t.minute)}';

  String _data(DateTime d) => '${_dois(d.day)}/${_dois(d.month)}/${d.year}';

  String _contagem(Duration d) {
    final s = d.inSeconds.abs();
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final seg = s % 60;

    return h > 0 ? '$h:${_dois(m)}:${_dois(seg)}' : '${_dois(m)}:${_dois(seg)}';
  }

  // ---------------------------------------------------------------
  // Tela
  // ---------------------------------------------------------------

  BoxDecoration get _moldura => BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppCores.textoBranco),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Almoço',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregar,
              child: LayoutBuilder(
                builder: (context, c) {
                  final larga = c.maxWidth >= 760;

                  return ListView(
                    padding: EdgeInsets.all(larga ? 20 : 12),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1000),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _faixaStatus(larga),
                              const SizedBox(height: 14),
                              _cartaoAlmoco(larga),
                              const SizedBox(height: 22),
                              const Text(
                                'Histórico de registros',
                                style: TextStyle(
                                  color: AppCores.textoBranco,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _historicoWidget(larga),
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

  // ---- faixa de status ------------------------------------------------

  Widget _faixaStatus(bool larga) {
    final almoco = _monitor.atual.value;

    // Status atual
    String statusTxt = 'Disponível';
    Color statusCor = AppCores.textoSecundario;
    IconData statusIcone = Icons.check_circle_outline_rounded;

    if (almoco != null) {
      statusTxt = 'Em almoço';
      statusCor = AppCores.pendente;
      statusIcone = Icons.restaurant_rounded;
    } else if (_osExecucao != null) {
      statusTxt = 'Em atendimento';
      statusCor = AppCores.concluido;
    } else if (_osDeslocamento != null) {
      statusTxt = 'Em deslocamento';
      statusCor = AppCores.primaria;
      statusIcone = Icons.directions_car_filled_outlined;
    }

    // Almoço de hoje
    final hoje = DateTime.now();

    final deHoje = _historico.where((a) =>
        a.data.year == hoje.year &&
        a.data.month == hoje.month &&
        a.data.day == hoje.day);

    String almocoTxt = 'Não iniciado';
    Color almocoCor = AppCores.primaria;

    if (almoco != null) {
      almocoTxt = 'Em andamento';
      almocoCor = AppCores.pendente;
    } else if (deHoje.any((a) => a.status == 'concluido')) {
      almocoTxt = 'Concluído';
      almocoCor = AppCores.concluido;
    }

    // Próximo intervalo
    String intervalo = '—';

    final agendado = _historico.where((a) =>
        a.status == 'agendado' &&
        a.inicioPrevisto != null &&
        a.fimPrevisto != null &&
        !a.fimPrevisto!.isBefore(hoje));

    if (almoco != null && almoco.fimPrevisto != null) {
      intervalo =
          '${_hhmm(almoco.iniciadoEm ?? hoje)} – ${_hhmm(almoco.fimPrevisto!)}';
    } else if (agendado.isNotEmpty) {
      final a = agendado.last;
      intervalo = '${_hhmm(a.inicioPrevisto!)} – ${_hhmm(a.fimPrevisto!)}';
    } else if (_empresa.inicio != null && _empresa.fim != null) {
      intervalo = '${_empresa.inicio} – ${_empresa.fim}';
    }

    final celulas = [
      _celula(statusIcone, statusCor, 'Status atual', _chip(statusTxt, statusCor)),
      _celula(
        Icons.restaurant_rounded,
        AppCores.primaria,
        'Almoço de hoje',
        _chip(almocoTxt, almocoCor),
      ),
      _celula(
        Icons.schedule_rounded,
        AppCores.pendente,
        'Próximo intervalo',
        Text(
          intervalo,
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _moldura,
      child: larga
          ? Row(
              children: [
                for (var i = 0; i < celulas.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 1,
                      height: 50,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      color: AppCores.bordaEscura,
                    ),
                  Expanded(child: celulas[i]),
                ],
              ],
            )
          : Column(
              children: [
                for (var i = 0; i < celulas.length; i++) ...[
                  if (i > 0) const Divider(color: AppCores.bordaEscura, height: 20),
                  celulas[i],
                ],
              ],
            ),
    );
  }

  Widget _celula(IconData icone, Color cor, String titulo, Widget valor) {
    return Row(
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
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Align(alignment: Alignment.centerLeft, child: valor),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip(String texto, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.5)),
      ),
      child: Text(
        texto,
        style: TextStyle(color: cor, fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
  }

  // ---- cartão do almoço -----------------------------------------------

  Widget _cartaoAlmoco(bool larga) {
    final almoco = _monitor.atual.value;

    return Container(
      padding: EdgeInsets.all(larga ? 20 : 14),
      decoration: _moldura,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppCores.primaria.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.restaurant_rounded,
                    color: AppCores.primaria, size: 26),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'Horário de almoço',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (almoco != null) _almocoEmAndamento(almoco, larga) else _almocoParado(larga),
          const Divider(color: AppCores.bordaEscura, height: 34),
          _agendar_(larga),
        ],
      ),
    );
  }

  Widget _caixaInfo(String texto, {IconData icone = Icons.info_outline_rounded}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        children: [
          Icon(icone, color: AppCores.textoSecundario, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(color: AppCores.textoBranco, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _almocoParado(bool larga) {
    final botao = SizedBox(
      height: 54,
      child: FilledButton.icon(
        onPressed: _agindo ? null : _iniciar,
        icon: _agindo
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.play_arrow_rounded, size: 28),
        label: const Text('Iniciar almoço agora'),
        style: FilledButton.styleFrom(
          backgroundColor: AppCores.primaria,
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
    );

    const dica = Text(
      'Registre o início do intervalo com um toque. A base é avisada na hora.',
      style: TextStyle(color: AppCores.textoSecundario, fontSize: 14),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caixaInfo(
          _osExecucao != null
              ? 'Você está com a OS $_osExecucao em atendimento. '
                  'Conclua ou pause antes de almoçar.'
              : 'Seu almoço ainda não foi iniciado.',
        ),
        const SizedBox(height: 14),
        const Text(
          'Duração do almoço',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in _duracoes)
              ChoiceChip(
                avatar: _liberada(d)
                    ? null
                    : const Icon(Icons.lock_outline_rounded, size: 16),
                label: Text(d >= 60 && d % 60 == 0 ? '${d ~/ 60} h' : '$d min'),
                tooltip: _liberada(d) ? null : 'Indisponível: o gestor precisa liberar',
                selected: _duracao == d && _liberada(d),
                onSelected:
                    _liberada(d) ? (_) => setState(() => _duracao = d) : null,
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (larga)
          Row(
            children: [
              Expanded(flex: 5, child: botao),
              const SizedBox(width: 16),
              const Expanded(flex: 4, child: dica),
            ],
          )
        else ...[
          botao,
          const SizedBox(height: 8),
          dica,
        ],
      ],
    );
  }

  Widget _almocoEmAndamento(AlmocoTecnico a, bool larga) {
    final agora = DateTime.now();
    final fim = a.fimPrevisto ?? agora;
    final ini = a.iniciadoEm ?? agora;
    final total = fim.difference(ini).inSeconds.clamp(1, 1 << 30);
    final passou = agora.difference(ini).inSeconds.clamp(0, 1 << 30);
    final atrasado = agora.isAfter(fim);
    final cor = atrasado ? Colors.redAccent : AppCores.pendente;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caixaInfo(
          'Almoço iniciado às ${_hhmm(ini)} · termina às ${_hhmm(fim)}',
          icone: Icons.restaurant_rounded,
        ),
        const SizedBox(height: 16),
        Center(
          child: Column(
            children: [
              Text(
                atrasado ? 'Passou do horário há' : 'Faltam',
                style: TextStyle(color: cor, fontSize: 15, fontWeight: FontWeight.w600),
              ),
              Text(
                _contagem(fim.difference(agora)),
                style: TextStyle(
                  color: cor,
                  fontSize: larga ? 54 : 46,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (passou / total).clamp(0.0, 1.0),
            minHeight: 10,
            color: cor,
            backgroundColor: AppCores.bordaEscura,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 54,
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _agindo ? null : _voltar,
            icon: _agindo
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.work_outline_rounded, size: 26),
            label: const Text('Voltei ao trabalho'),
            style: FilledButton.styleFrom(
              backgroundColor: AppCores.concluido,
              foregroundColor: Colors.black,
              textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Quando o tempo acabar, o aviso toca no volume máximo até você tocar nele.',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
        ),
      ],
    );
  }

  // ---- agendar --------------------------------------------------------

  Widget _agendar_(bool larga) {
    final agendados = _historico
        .where((a) => a.status == 'agendado' && a.fimPrevisto != null)
        .toList();

    Widget campo(String rotulo, IconData icone, String valor, VoidCallback aoTocar) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo,
              style: const TextStyle(color: AppCores.textoBranco, fontSize: 14)),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: aoTocar,
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppCores.bordaEscura),
                color: AppCores.fundoEscuro,
              ),
              child: Row(
                children: [
                  Icon(icone, size: 20, color: AppCores.textoSecundario),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      valor,
                      style: const TextStyle(
                          color: AppCores.textoBranco, fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final dataCampo = campo(
      'Data',
      Icons.calendar_month_outlined,
      _data(_dataAgenda),
      () async {
        final hoje = DateTime.now();

        final d = await showDatePicker(
          context: context,
          initialDate: _dataAgenda,
          firstDate: DateTime(hoje.year, hoje.month, hoje.day),
          lastDate: hoje.add(const Duration(days: 60)),
        );

        if (d != null) setState(() => _dataAgenda = d);
      },
    );

    final iniCampo = campo(
      'Início',
      Icons.schedule_rounded,
      _hhmmT(_iniAgenda),
      () async {
        final t = await showTimePicker(context: context, initialTime: _iniAgenda);
        if (t != null) setState(() => _iniAgenda = t);
      },
    );

    final fimCampo = campo(
      'Término',
      Icons.schedule_rounded,
      _hhmmT(_fimAgenda),
      () async {
        final t = await showTimePicker(context: context, initialTime: _fimAgenda);
        if (t != null) setState(() => _fimAgenda = t);
      },
    );

    final botao = SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: _agindo ? null : _agendar,
        child: const Text('Agendar almoço'),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Agendar almoço',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        if (larga)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(flex: 3, child: dataCampo),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: iniCampo),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: fimCampo),
              const SizedBox(width: 12),
              botao,
            ],
          )
        else ...[
          dataCampo,
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: iniCampo),
              const SizedBox(width: 10),
              Expanded(child: fimCampo),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: botao),
        ],
        for (final a in agendados) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              color: AppCores.pendente.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppCores.pendente.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_available_rounded,
                    color: AppCores.pendente, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Agendado: ${_data(a.data)} · ${_hhmm(a.inicioPrevisto!)} – ${_hhmm(a.fimPrevisto!)}',
                    style: const TextStyle(color: AppCores.textoBranco, fontSize: 14),
                  ),
                ),
                TextButton(
                  onPressed: () => _cancelarAgendado(a),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ---- histórico ------------------------------------------------------

  Widget _chipStatus(String status) {
    switch (status) {
      case 'concluido':
        return _chip('Concluído', AppCores.concluido);
      case 'em_andamento':
        return _chip('Em andamento', AppCores.primaria);
      default:
        return _chip('Agendado', AppCores.pendente);
    }
  }

  String _horario(AlmocoTecnico a) {
    final ini = a.iniciadoEm ?? a.inicioPrevisto;
    final fim = a.finalizadoEm ?? a.fimPrevisto;

    if (ini == null) return '—';
    if (fim == null) return _hhmm(ini);

    return '${_hhmm(ini)} – ${_hhmm(fim)}';
  }

  Widget _historicoWidget(bool larga) {
    if (_historico.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: _moldura,
        child: const Column(
          children: [
            Icon(Icons.restaurant_rounded, size: 44, color: Colors.white54),
            SizedBox(height: 12),
            Text(
              'Nenhum almoço registrado ainda',
              style: TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.bold,
                  fontSize: 16),
            ),
          ],
        ),
      );
    }

    if (!larga) {
      return Column(
        children: [
          for (final a in _historico)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: _moldura,
              child: Row(
                children: [
                  const Icon(Icons.restaurant_rounded, color: AppCores.primaria),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Almoço',
                            style: TextStyle(
                                color: AppCores.textoBranco,
                                fontSize: 16,
                                fontWeight: FontWeight.w700)),
                        Text('${_data(a.data)} · ${_horario(a)}',
                            style: const TextStyle(
                                color: AppCores.textoSecundario, fontSize: 13)),
                      ],
                    ),
                  ),
                  _chipStatus(a.status),
                ],
              ),
            ),
        ],
      );
    }

    Widget linha(Widget a, Widget b, Widget c, Widget d, {bool topo = true}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          border: topo
              ? const Border(top: BorderSide(color: AppCores.bordaEscura))
              : null,
        ),
        child: Row(
          children: [
            Expanded(flex: 3, child: a),
            Expanded(flex: 3, child: b),
            Expanded(flex: 3, child: c),
            Expanded(flex: 3, child: d),
          ],
        ),
      );
    }

    const cab = TextStyle(
        color: AppCores.textoBranco, fontSize: 15, fontWeight: FontWeight.w700);
    const cel = TextStyle(color: AppCores.textoBranco, fontSize: 15);

    return Container(
      decoration: _moldura,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          linha(const Text('Tipo', style: cab), const Text('Data', style: cab),
              const Text('Horário', style: cab), const Text('Status', style: cab),
              topo: false),
          for (final a in _historico)
            linha(
              const Row(children: [
                Icon(Icons.restaurant_rounded, color: AppCores.primaria, size: 22),
                SizedBox(width: 10),
                Text('Almoço',
                    style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
              ]),
              Text(_data(a.data), style: cel),
              Text(_horario(a), style: cel),
              Align(alignment: Alignment.centerLeft, child: _chipStatus(a.status)),
            ),
        ],
      ),
    );
  }
}
