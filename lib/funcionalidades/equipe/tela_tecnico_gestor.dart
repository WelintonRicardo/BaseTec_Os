import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../compartilhado/tema_cores.dart';
import '../../web/os_visualizador_page.dart';
import '../adm/apresentacao/widgets/busca_filtro_os.dart' show normalizarStatusOS, rotuloStatusOS;
import '../painel_tecnicos/painel_modelos.dart';
import '../painel_tecnicos/tela_painel_tecnicos.dart';
import '../margem/apresentacao/cartao_margem_tecnico.dart';
import 'mapa_tecnico_ao_vivo.dart';
import 'equipe_modelos.dart';
import 'equipe_repositorio.dart';

/// Mesmo nome de status usado no painel (respeita os status da empresa).
String _nomeStatusOs(Map<String, dynamic> o) {
  final status = normalizarStatusOS(o['status']);
  return rotuloStatusOS(status.isEmpty ? 'PENDENTE' : status);
}

/// Página do técnico para o gestor/administrador: situação agora, posição
/// ao vivo, OS de hoje e o que falta, jornada e histórico.
class TelaTecnicoGestor extends StatefulWidget {
  const TelaTecnicoGestor({super.key, required this.tecnico});

  final Map<String, dynamic> tecnico;

  @override
  State<TelaTecnicoGestor> createState() => _TelaTecnicoGestorState();
}

class _TelaTecnicoGestorState extends State<TelaTecnicoGestor> {
  SupabaseClient get _c => Supabase.instance.client;

  final _repo = EquipeRepositorio();

  Timer? _timer;
  Timer? _tiqueAlmoco;
  RealtimeChannel? _canalAlmoco;

  // Almoço em andamento deste técnico (linha de almocos_tecnicos) ou null.
  Map<String, dynamic>? _almoco;

  bool _carregando = true;
  String? _erro;

  List<Map<String, dynamic>> _hoje = [];
  List<Map<String, dynamic>> _atrasadas = [];
  List<SessaoEquipe> _sessoes = [];
  bool _desligado = false;

  Map<String, dynamic> get _t => widget.tecnico;
  String get _nome => (_t['nome'] ?? 'Técnico').toString();
  String? get _userId => _t['user_id']?.toString();
  bool get _gestor => PermissoesUsuario.instancia.ehGestor;

  @override
  void initState() {
    super.initState();
    _carregar();

    // Atualiza sozinho: posição e status em quase tempo real.
    // Com o app/aba em segundo plano não busca nada (economiza dados).
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      final estado = WidgetsBinding.instance.lifecycleState;

      if (estado == null || estado == AppLifecycleState.resumed) {
        _carregar(silencioso: true);
      }
    });

    // Almoço: reage na hora quando o técnico inicia ou finaliza.
    final tid = _t['id']?.toString();
    if (tid != null) {
      _canalAlmoco = _c
          .channel('almoco-tecnico-$tid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'almocos_tecnicos',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'tecnico_id',
              value: tid,
            ),
            callback: (_) => _carregarAlmoco(),
          )
          .subscribe();
    }

    // Atualiza o "faltam X min" sem precisar buscar de novo.
    _tiqueAlmoco = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _almoco != null) setState(() {});
    });
  }

  Future<void> _carregarAlmoco() async {
    try {
      final r = await _c
          .from('almocos_tecnicos')
          .select()
          .eq('tecnico_id', _t['id'])
          .eq('status', 'em_andamento')
          .maybeSingle();

      if (!mounted) return;
      setState(() => _almoco = r == null ? null : Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  DateTime? _dataAlmoco(String k) =>
      DateTime.tryParse('${_almoco?[k] ?? ''}')?.toLocal();

  String _hhmmAlmoco(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  String _faltaAlmoco(DateTime fim) {
    final d = fim.difference(DateTime.now());

    if (d.isNegative) {
      final m = -d.inMinutes;
      return m < 1 ? 'passou do horário' : 'passou há $m min';
    }

    final m = d.inMinutes;
    if (m >= 60) return 'faltam ${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';
    if (m >= 1) return 'faltam $m min';

    return 'falta menos de 1 min';
  }

  @override
  void dispose() {
    _tiqueAlmoco?.cancel();
    final canal = _canalAlmoco;
    if (canal != null) _c.removeChannel(canal);
    _timer?.cancel();
    super.dispose();
  }

  // ====================================================================
  // DADOS
  // ====================================================================

  String _iso(DateTime d) => d.toUtc().toIso8601String();

  Future<void> _carregar({bool silencioso = false}) async {
    if (!silencioso) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }

    try {
      final agora = DateTime.now();
      final hoje0 = DateTime(agora.year, agora.month, agora.day);
      final amanha0 = hoje0.add(const Duration(days: 1));

      final hoje = await _c
          .from('ordens_servico')
          .select()
          .eq('tecnico_id', _t['id'])
          .gte('janela_inicio_agendada', _iso(hoje0))
          .lt('janela_inicio_agendada', _iso(amanha0))
          .order('janela_inicio_agendada');

      final anteriores = await _c
          .from('ordens_servico')
          .select()
          .eq('tecnico_id', _t['id'])
          .gte('janela_inicio_agendada',
              _iso(hoje0.subtract(const Duration(days: 30))))
          .lt('janela_inicio_agendada', _iso(hoje0))
          .order('janela_inicio_agendada', ascending: false);

      var sessoes = <SessaoEquipe>[];
      var desligado = _desligado;

      final uid = _userId;

      if (uid != null) {
        try {
          final s = await _c
              .from('sessoes_trabalho')
              .select()
              .eq('user_id', uid)
              .gte('login_em',
                  _iso(hoje0.subtract(const Duration(days: 7))))
              .order('login_em', ascending: false);

          sessoes = s
              .map((e) => SessaoEquipe.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        } catch (_) {}

        try {
          final d = await _c
              .from('funcionarios_desligados')
              .select('user_id')
              .eq('user_id', uid)
              .maybeSingle();

          desligado = d != null;
        } catch (_) {}
      }

      Map<String, dynamic>? almoco;
      try {
        final a = await _c
            .from('almocos_tecnicos')
            .select()
            .eq('tecnico_id', _t['id'])
            .eq('status', 'em_andamento')
            .maybeSingle();
        almoco = a == null ? null : Map<String, dynamic>.from(a);
      } catch (_) {}

      if (!mounted) return;

      setState(() {
        _almoco = almoco;
        _hoje = [
          for (final e in hoje)
            if (e['deletado'] != true) Map<String, dynamic>.from(e),
        ];
        _atrasadas = [
          for (final e in anteriores)
            if (e['deletado'] != true &&
                const [CatStatus.pendente, CatStatus.andamento]
                    .contains(categoriaStatus(e['status']?.toString())))
              Map<String, dynamic>.from(e),
        ];
        _sessoes = sessoes;
        _desligado = desligado;
        _carregando = false;
        _erro = null;
      });
    } catch (e) {
      if (!mounted || silencioso) return;

      setState(() {
        _erro = e.toString();
        _carregando = false;
      });
    }
  }

  // ====================================================================
  // CÁLCULOS
  // ====================================================================

  String _norm(dynamic s) =>
      (s ?? '').toString().trim().toLowerCase().replaceAll(' ', '_');

  bool _emDeslocamento(Map<String, dynamic> o) => _norm(o['status']).contains('desloc');

  bool _emAtendimento(Map<String, dynamic> o) {
    final s = _norm(o['status']);

    return !s.contains('desloc') &&
        (s.contains('execu') || s.contains('atend') || s.contains('andamento'));
  }

  bool _aberta(Map<String, dynamic> o) {
    final c = categoriaStatus(o['status']?.toString());

    return c == CatStatus.pendente || c == CatStatus.andamento;
  }

  /// OS em deslocamento (prioridade) ou em execução hoje.
  Map<String, dynamic>? get _osAtiva {
    for (final o in _hoje) {
      if (_emDeslocamento(o)) return o;
    }

    for (final o in _hoje) {
      if (_emAtendimento(o)) return o;
    }

    return null;
  }

  String _rotuloOs(Map<String, dynamic> o) {
    final n = (o['numero_assistencia'] ?? o['numero_os'] ?? '').toString().trim();
    final c = (o['nome_segurado'] ?? o['cliente'] ?? '').toString().trim();

    return [if (n.isNotEmpty) 'OS $n', if (c.isNotEmpty) c].join(' - ');
  }

  SessaoEquipe? get _sessaoAtual => _sessoes.isEmpty ? null : _sessoes.first;

  double? _num(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().replaceAll(',', '.'));
  }

  (String, Color, IconData) _situacao() {
    if (_desligado) {
      return ('Desligado', AppCores.despesa, Icons.person_off_rounded);
    }

    if (_almoco != null) {
      final fim = _dataAlmoco('fim_previsto');
      final atrasado = fim != null && DateTime.now().isAfter(fim);

      return (
        atrasado ? 'Almoço passou do horário' : 'Em almoço',
        atrasado ? AppCores.despesa : AppCores.pendente,
        Icons.restaurant_rounded,
      );
    }

    for (final o in _hoje) {
      if (_emDeslocamento(o)) {
        return ('Em deslocamento', AppCores.emAndamento, Icons.navigation_rounded);
      }
    }

    for (final o in _hoje) {
      if (_emAtendimento(o)) {
        return ('Em execução', AppCores.alerta, Icons.engineering_rounded);
      }
    }

    final s = _sessaoAtual;

    if (s != null && s.onlineAgora) {
      return ('Disponível (online)', AppCores.concluido, Icons.check_circle_rounded);
    }

    return ('Offline', AppCores.textoCinza, Icons.cloud_off_rounded);
  }

  String _endereco(Map<String, dynamic> o) {
    String t(String k) => (o[k] ?? '').toString().trim();

    final direto = t('endereco');

    if (direto.isNotEmpty) return direto;

    final rua = [t('rua'), t('numero')].where((e) => e.isNotEmpty).join(', ');
    final resto = [t('bairro'), t('cidade')].where((e) => e.isNotEmpty).join(' - ');

    return [rua, resto].where((e) => e.isNotEmpty).join(' | ');
  }

  String _tempoAtras(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;

    if (m < 1) return 'agora';
    if (m < 60) return 'há $m min';
    if (m < 1440) return 'há ${m ~/ 60}h';

    return 'há ${m ~/ 1440} d';
  }

  // ====================================================================
  // AÇÕES
  // ====================================================================

  Future<void> _abrir(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  String? get _telefone {
    for (final k in const ['whatsapp', 'telefone', 'celular']) {
      final v = (_t[k] ?? '').toString().replaceAll(RegExp(r'\D'), '');

      if (v.length >= 10) return v;
    }

    return null;
  }

  void _aviso(String msg, {bool ok = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? AppCores.concluido : Colors.redAccent,
    ));
  }

  Future<void> _desligar() async {
    final uid = _userId;

    if (uid == null) return;

    final motivo = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: Text('Desligar $_nome?',
            style: const TextStyle(color: AppCores.textoPrincipal)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              'O técnico perde o acesso e deixa de aparecer nas listas e na '
              'escolha de técnico das novas OS. O histórico é mantido. '
              '${_hoje.where(_aberta).length + _atrasadas.length} OS abertas '
              'continuam atribuídas a ele: reatribua se precisar.',
              style: const TextStyle(color: AppCores.textoSecundario, height: 1.35),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: motivo,
              maxLength: 300,
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: const InputDecoration(
                  labelText: 'Motivo (opcional)', counterText: ''),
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
      'user_id': uid,
      'motivo': motivo.text.trim(),
    });

    if (erro != null) {
      _aviso(erro);
      return;
    }

    _aviso('$_nome foi desligado.', ok: true);

    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _reativar() async {
    final uid = _userId;

    if (uid == null) return;

    final erro = await _repo.chamar({
      'acao': 'reativar_funcionario',
      'user_id': uid,
    });

    if (erro != null) {
      _aviso(erro);
      return;
    }

    _aviso('$_nome foi reativado.', ok: true);
    await _carregar();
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
        title: Text(_nome),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : () => _carregar(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erro != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_erro!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppCores.textoSecundario)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                          onPressed: _carregar,
                          child: const Text('Tentar novamente')),
                    ]),
                  ),
                )
              : _corpo(),
    );
  }

  Widget _corpo() {
    final abertas = _hoje.where(_aberta).toList();
    final concluidas =
        _hoje.where((o) => categoriaStatus(o['status']?.toString()) == CatStatus.concluida).length;
    final total = _hoje.length;

    final mapa = _cartaoMapa();

    final cartaoMargem = PermissoesUsuario.instancia.podeFinanceiro &&
            _t['id'] != null
        ? CartaoMargemTecnico(tecnicoId: _t['id'].toString(), nome: _nome)
        : null;

    Widget abaixo() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_atrasadas.isNotEmpty) ...[
            const SizedBox(height: 12),
            _cartaoAtrasadas(),
          ],
          if (_gestor && _userId != null) ...[
            const SizedBox(height: 12),
            _cartaoJornada(),
          ],
          const SizedBox(height: 12),
          _acoes(),
          const SizedBox(height: 24),
        ]);

    return RefreshIndicator(
      onRefresh: _carregar,
      child: LayoutBuilder(builder: (context, caixa) {
        final largo = caixa.maxWidth >= 980 && mapa != null;

        final esquerda = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _cartaoSituacao(),
          // No celular o mapa vem logo abaixo da situação.
          if (!largo && mapa != null) ...[
            const SizedBox(height: 12),
            mapa,
          ],
          const SizedBox(height: 12),
          _cartaoPosicao(),
          const SizedBox(height: 12),
          _cartaoHoje(total, concluidas, abertas),
          if (cartaoMargem != null) ...[
            const SizedBox(height: 12),
            cartaoMargem,
          ],
        ]);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: largo ? 1280 : 900),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (largo)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 5, child: esquerda),
                      const SizedBox(width: 16),
                      Expanded(flex: 7, child: mapa!),
                    ])
                  else
                    esquerda,
                  abaixo(),
                ]),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _cartao({required String titulo, required IconData icone, required Widget filho}) {
    return Container(
      width: double.infinity,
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
        const SizedBox(height: 12),
        filho,
      ]),
    );
  }

  Widget _cartaoSituacao() {
    final (rotulo, cor, icone) = _situacao();
    final s = _sessaoAtual;

    final almIni = _dataAlmoco('iniciado_em');
    final almFim = _dataAlmoco('fim_previsto');
    final emAlmoco = _almoco != null && almFim != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(children: [
        Icon(icone, color: cor, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(rotulo,
                style: TextStyle(color: cor, fontSize: 18, fontWeight: FontWeight.w800)),
            if (emAlmoco) ...[
              Text(
                'Almoço das ${almIni == null ? '--:--' : _hhmmAlmoco(almIni)} às ${_hhmmAlmoco(almFim)}',
                style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 14,
                    fontWeight: FontWeight.w600),
              ),
              Text(
                '${_faltaAlmoco(almFim)} · volta às ${_hhmmAlmoco(almFim)}',
                style: TextStyle(
                    color: cor, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ] else if (_osAtiva != null && _rotuloOs(_osAtiva!).isNotEmpty) ...[
              Text(
                _rotuloOs(_osAtiva!),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 14,
                    fontWeight: FontWeight.w600),
              ),
            ] else
            Text(
              s == null
                  ? 'Sem acesso registrado nos últimos 7 dias'
                  : s.onlineAgora
                      ? 'Conectado desde ${fmtHora(s.login)}'
                      : 'Visto por último ${_tempoAtras(s.ultimoSinal)}',
              style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget? _cartaoMapa() {
    final s = _sessaoAtual;
    final lat = s?.ultimoLat;
    final lng = s?.ultimoLng;

    if (s == null || lat == null || lng == null || _desligado) return null;

    final os = _osAtiva;

    SituacaoMapaTecnico situacao = SituacaoMapaTecnico.parado;

    if (os != null) {
      situacao = _emDeslocamento(os)
          ? SituacaoMapaTecnico.deslocamento
          : SituacaoMapaTecnico.execucao;
    }

    return MapaTecnicoAoVivo(
      lat: lat,
      lng: lng,
      sinalEm: s.ultimoSinal,
      situacao: situacao,
      destinoLat: os == null ? null : _num(os['latitude_local']),
      destinoLng: os == null ? null : _num(os['longitude_local']),
      destinoRotulo: os == null ? null : _rotuloOs(os),
    );
  }

  Widget _cartaoPosicao() {
    final s = _sessaoAtual;
    final lat = s?.ultimoLat;
    final lng = s?.ultimoLng;

    Widget conteudo;

    if (s == null || lat == null || lng == null) {
      conteudo = const Text(
        'Sem localização registrada. O técnico precisa estar com o app aberto, '
        'ter aceitado o aviso de jornada e permitido a localização no aparelho.',
        style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
      );
    } else {
      final idadeMin = DateTime.now().difference(s.ultimoSinal).inMinutes;

      // Distância até o cliente atual (deslocamento) ou o próximo da fila.
      Map<String, dynamic>? alvo;

      for (final o in _hoje) {
        if (_emDeslocamento(o)) {
          alvo = o;
          break;
        }
      }

      alvo ??= _hoje.cast<Map<String, dynamic>?>().firstWhere(
            (o) => o != null && _aberta(o) && _num(o['latitude_local']) != null,
            orElse: () => null,
          );

      String? distancia;

      if (alvo != null) {
        final la = _num(alvo['latitude_local']);
        final lo = _num(alvo['longitude_local']);

        if (la != null && lo != null) {
          final km = Geolocator.distanceBetween(lat, lng, la, lo) / 1000;

          distancia = 'A ${km.toStringAsFixed(1).replaceAll('.', ',')} km em linha reta de '
              '${alvo['cliente'] ?? 'próximo cliente'}';
        }
      }

      conteudo = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'Atualizada ${_tempoAtras(s.ultimoSinal)}'
          '${idadeMin > 10 ? ' (posição antiga)' : ''}',
          style: TextStyle(
              color: idadeMin > 10 ? AppCores.alerta : AppCores.textoSecundario,
              fontSize: 12.5),
        ),
        Text(fmtLocal(lat, lng),
            style: const TextStyle(color: AppCores.textoPrincipal, fontSize: 13)),
        if (distancia != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(distancia,
                style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12.5)),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _abrir(urlMapa(lat, lng)),
          icon: const Icon(Icons.map_outlined, size: 18),
          label: const Text('Ver no mapa'),
        ),
      ]);
    }

    return _cartao(
      titulo: 'Onde está agora',
      icone: Icons.my_location_rounded,
      filho: conteudo,
    );
  }

  Widget _cartaoHoje(int total, int concluidas, List<Map<String, dynamic>> abertas) {
    final progresso = total == 0 ? 0.0 : concluidas / total;

    return _cartao(
      titulo: 'Hoje',
      icone: Icons.today_rounded,
      filho: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _num3('Total', '$total'),
          _num3('Concluídas', '$concluidas'),
          _num3('Faltam', '${abertas.length}'),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progresso,
            minHeight: 8,
            backgroundColor: AppCores.bordaEscura,
            color: AppCores.concluido,
          ),
        ),
        const SizedBox(height: 14),
        if (_hoje.isEmpty)
          const Text('Nenhuma OS agendada para hoje.',
              style: TextStyle(color: AppCores.textoSecundario)),
        for (final o in _hoje) _linhaOs(o),
      ]),
    );
  }

  Widget _num3(String t, String v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v,
              style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 22,
                  fontWeight: FontWeight.w800)),
          Text(t, style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12)),
        ]),
      );

  Color _corStatus(Map<String, dynamic> o) {
    if (_emDeslocamento(o)) return AppCores.emAndamento;

    switch (categoriaStatus(o['status']?.toString())) {
      case CatStatus.concluida:
        return AppCores.concluido;
      case CatStatus.andamento:
        return AppCores.alerta;
      case CatStatus.cancelada:
        return AppCores.cancelado;
      case CatStatus.ausente:
        return AppCores.ausente;
      case CatStatus.pendente:
        return AppCores.pendente;
    }
  }

  String _rotuloStatus(Map<String, dynamic> o) {
    if (_emDeslocamento(o)) return 'Em deslocamento';

    return _nomeStatusOs(o);
  }

  /// Abre a OS completa (a mesma página do painel).
  void _abrirOs(Map<String, dynamic> o) {
    final id = int.tryParse('${o['id']}');
    if (id == null) return;

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => OsVisualizadorPage(osId: id)),
    );
  }

  /// [comData]: mostra o dia junto da hora (OS de dias anteriores).
  Widget _linhaOs(Map<String, dynamic> o, {bool comData = false}) {
    final cor = _corStatus(o);
    final hora = DateTime.tryParse('${o['janela_inicio_agendada']}')?.toLocal();
    final numero = (o['numero_os'] ?? o['numero_assistencia'] ?? o['id']).toString();
    final end = _endereco(o);

    final linha = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: (_emDeslocamento(o) || _emAtendimento(o))
                ? cor.withValues(alpha: 0.6)
                : AppCores.bordaEscura),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 48,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (comData && hora != null)
              Text(
                '${hora.day.toString().padLeft(2, '0')}/'
                '${hora.month.toString().padLeft(2, '0')}',
                style: const TextStyle(
                    color: AppCores.primaria,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700),
              ),
            Text(fmtHora(hora),
                style: const TextStyle(
                    color: AppCores.textoPrincipal, fontWeight: FontWeight.w800)),
          ]),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('OS $numero - ${(o['cliente'] ?? o['nome_segurado'] ?? '-')}',
                style: const TextStyle(
                    color: AppCores.textoPrincipal, fontWeight: FontWeight.w600)),
            if (end.isNotEmpty)
              Text(end,
                  style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(_rotuloStatus(o),
              style: TextStyle(color: cor, fontSize: 11, fontWeight: FontWeight.w700)),
        ),
        const Icon(Icons.chevron_right_rounded, color: AppCores.textoCinza),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _abrirOs(o),
          child: linha,
        ),
      ),
    );
  }

  Widget _cartaoAtrasadas() {
    return _cartao(
      titulo: 'Pendências de dias anteriores (${_atrasadas.length})',
      icone: Icons.warning_amber_rounded,
      filho: Column(children: [
        for (final o in _atrasadas.take(8)) _linhaOs(o, comData: true),
        if (_atrasadas.length > 8)
          Text('e mais ${_atrasadas.length - 8}. Veja no histórico.',
              style: const TextStyle(color: AppCores.textoCinza, fontSize: 12)),
      ]),
    );
  }

  Widget _cartaoJornada() {
    final jornada = ResumoJornada.deSessoes(_sessoes);

    return _cartao(
      titulo: 'Jornada nos últimos 7 dias',
      icone: Icons.schedule_rounded,
      filho: jornada.dias.isEmpty
          ? const Text('Sem registros de acesso.',
              style: TextStyle(color: AppCores.textoSecundario))
          : Column(children: [
              for (final d in jornada.dias)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    SizedBox(
                      width: 78,
                      child: Text(fmtDia(d.dia),
                          style: const TextStyle(
                              color: AppCores.textoSecundario, fontSize: 12.5)),
                    ),
                    Expanded(
                      child: Text(
                        'Entrou ${fmtHora(d.entrada)}  -  '
                        '${d.ultima.aberta ? 'em uso' : 'saiu ${fmtHora(d.saida)}'}',
                        style: const TextStyle(
                            color: AppCores.textoPrincipal, fontSize: 12.5),
                      ),
                    ),
                    Text(fmtDuracao(d.minutosUso),
                        style: const TextStyle(
                            color: AppCores.textoCinza, fontSize: 12)),
                  ]),
                ),
            ]),
    );
  }

  Widget _acoes() {
    final fone = _telefone;

    return _cartao(
      titulo: 'Ações',
      icone: Icons.bolt_rounded,
      filho: Wrap(spacing: 10, runSpacing: 10, children: [
        if (fone != null)
          OutlinedButton.icon(
            onPressed: () => _abrir('tel:+55$fone'),
            icon: const Icon(Icons.call_rounded, size: 18),
            label: const Text('Ligar'),
          ),
        if (fone != null)
          OutlinedButton.icon(
            onPressed: () => _abrir('https://wa.me/55$fone'),
            icon: const Icon(Icons.chat_rounded, size: 18),
            label: const Text('WhatsApp'),
          ),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => _HistoricoTecnico(tecnico: _t, nome: _nome),
          )),
          icon: const Icon(Icons.history_rounded, size: 18),
          label: const Text('Histórico de OS'),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => TelaPainelTecnicos(tecnicoInicial: _t['id']?.toString()),
          )),
          icon: const Icon(Icons.query_stats_rounded, size: 18),
          label: const Text('Desempenho'),
        ),
        if (_gestor && _userId != null)
          _desligado
              ? OutlinedButton.icon(
                  onPressed: _reativar,
                  icon: const Icon(Icons.restore_rounded, size: 18),
                  label: const Text('Reativar acesso'),
                )
              : ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: AppCores.despesa),
                  onPressed: _desligar,
                  icon: const Icon(Icons.person_off_rounded, size: 18),
                  label: const Text('Desligar'),
                ),
      ]),
    );
  }
}

// ======================================================================
// HISTÓRICO DE OS DO TÉCNICO
// ======================================================================

class _HistoricoTecnico extends StatefulWidget {
  const _HistoricoTecnico({required this.tecnico, required this.nome});

  final Map<String, dynamic> tecnico;
  final String nome;

  @override
  State<_HistoricoTecnico> createState() => _HistoricoTecnicoState();
}

class _HistoricoTecnicoState extends State<_HistoricoTecnico> {
  bool _carregando = true;
  String? _erro;
  List<Map<String, dynamic>> _os = [];
  String _filtro = 'todas';
  String _busca = '';
  int _dias = 90;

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
      final desde = DateTime.now().subtract(Duration(days: _dias)).toUtc().toIso8601String();

      final r = await Supabase.instance.client
          .from('ordens_servico')
          .select()
          .eq('tecnico_id', widget.tecnico['id'])
          .gte('criado_em', desde)
          .order('criado_em', ascending: false)
          .limit(500);

      if (!mounted) return;

      setState(() {
        _os = [
          for (final e in r)
            if (e['deletado'] != true) Map<String, dynamic>.from(e),
        ];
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

  String _dataHora(DateTime? d) {
    if (d == null) return '-';

    String p(int n) => n.toString().padLeft(2, '0');

    return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
  }

  double _v(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final lista = _os.where((o) {
      final c = categoriaStatus(o['status']?.toString());

      final okFiltro = switch (_filtro) {
        'concluidas' => c == CatStatus.concluida,
        'abertas' => c == CatStatus.pendente || c == CatStatus.andamento,
        'canceladas' => c == CatStatus.cancelada,
        'ausentes' => c == CatStatus.ausente,
        _ => true,
      };

      if (!okFiltro) return false;

      if (_busca.isEmpty) return true;

      final texto =
          '${o['numero_os'] ?? ''} ${o['numero_assistencia'] ?? ''} ${o['cliente'] ?? ''}'
              .toLowerCase();

      return texto.contains(_busca.toLowerCase());
    }).toList();

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: Text('Histórico - ${widget.nome}'),
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(
            color: AppCores.navbar,
            border: Border(bottom: BorderSide(color: AppCores.bordaEscura)),
          ),
          child: Column(children: [
            TextField(
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: const InputDecoration(
                hintText: 'Buscar por cliente ou número da OS',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _busca = v.trim()),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in const {
                  'todas': 'Todas',
                  'concluidas': 'Concluídas',
                  'abertas': 'Abertas',
                  'canceladas': 'Canceladas',
                  'ausentes': 'Cliente ausente',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f.value),
                      selected: _filtro == f.key,
                      onSelected: (_) => setState(() => _filtro = f.key),
                    ),
                  ),
                const SizedBox(width: 8),
                for (final d in const [30, 90, 180])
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
          ]),
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_erro!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppCores.textoSecundario)),
                      ),
                    )
                  : lista.isEmpty
                      ? const Center(
                          child: Text('Nenhuma OS encontrada.',
                              style: TextStyle(color: AppCores.textoSecundario)))
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: lista.length,
                          itemBuilder: (_, i) {
                            final o = lista[i];
                            final data = DateTime.tryParse(
                                    '${o['janela_inicio_agendada'] ?? o['criado_em']}')
                                ?.toLocal();
                            final valor = _v(o['valor_mao_obra']) +
                                _v(o['valor_pecas']) +
                                _v(o['valor_deslocamento']);

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppCores.cardEscuro,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppCores.bordaEscura),
                              ),
                              child: Row(children: [
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'OS ${o['numero_os'] ?? o['numero_assistencia'] ?? o['id']} - ${o['cliente'] ?? '-'}',
                                          style: const TextStyle(
                                              color: AppCores.textoPrincipal,
                                              fontWeight: FontWeight.w600),
                                        ),
                                        Text(
                                          '${_dataHora(data)} - ${_nomeStatusOs(o)}',
                                          style: const TextStyle(
                                              color: AppCores.textoSecundario,
                                              fontSize: 12),
                                        ),
                                      ]),
                                ),
                                if (valor > 0)
                                  Text(fmtMoeda(valor),
                                      style: const TextStyle(
                                          color: AppCores.textoPrincipal,
                                          fontWeight: FontWeight.w700)),
                              ]),
                            );
                          },
                        ),
        ),
      ]),
    );
  }
}
