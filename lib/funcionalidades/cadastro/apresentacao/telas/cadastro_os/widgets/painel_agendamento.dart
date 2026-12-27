// lib/funcionalidades/cadastro/apresentacao/telas/cadastro_os/widgets/painel_agendamento.dart
//
// Painel único de agendamento da OS: dia, horário (único ou período) e quem
// está livre. No computador abre em duas colunas; no celular, em tela cheia.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../../../compartilhado/calendario/cores_calendario.dart';
import '../../../../../../compartilhado/calendario/feriados.dart';
import '../../../../../../compartilhado/calendario/feriados_service.dart';
import '../../../../../../compartilhado/tema_cores.dart';
import '../../../../../rota/config_rotas.dart';

class EscolhaAgendamento {
  const EscolhaAgendamento({
    required this.data,
    required this.inicio,
    this.fim,
    this.tecnico,
  });

  final DateTime data;
  final TimeOfDay inicio;
  final TimeOfDay? fim;

  /// Nome do técnico escolhido no painel (null = não escolheu).
  final String? tecnico;
}

/// Compromisso de um técnico no dia, em minutos desde a meia-noite.
class CompromissoAgenda {
  const CompromissoAgenda({
    required this.tecnicoId,
    required this.inicio,
    required this.fim,
    required this.descricao,
  });

  final String tecnicoId;
  final int inicio;
  final int fim;
  final String descricao;

  bool choca(int deMin, int ateMin) => inicio < ateMin && deMin < fim;
}

/// Lê "9", "930", "14:05"... e devolve os minutos do dia, ou null se inválido.
int? lerHorario(String texto) {
  final t = texto.trim();
  if (t.isEmpty) return null;

  final int? h;
  final int? m;

  if (t.contains(':')) {
    final p = t.split(':');
    h = int.tryParse(p[0]);
    // "14:3" está incompleto: pode ser 14:30, então não adivinha.
    m = p.length < 2 || p[1].isEmpty
        ? 0
        : p[1].length == 2
            ? int.tryParse(p[1])
            : null;
  } else if (t.length <= 2) {
    h = int.tryParse(t);
    m = 0;
  } else {
    h = int.tryParse(t.substring(0, t.length - 2));
    m = int.tryParse(t.substring(t.length - 2));
  }

  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;

  return h * 60 + m;
}

String textoHorario(int min) =>
    '${(min ~/ 60).toString().padLeft(2, '0')}:'
    '${(min % 60).toString().padLeft(2, '0')}';

Future<EscolhaAgendamento?> mostrarPainelAgendamento(
  BuildContext context, {
  DateTime? data,
  TimeOfDay? inicio,
  TimeOfDay? fim,
  required int duracaoMin,
  required List<Map<String, dynamic>> tecnicos,
  String? tecnico,
  bool abrirPeriodo = false,
}) {
  final celular = MediaQuery.of(context).size.width < 640;

  final painel = _PainelAgendamento(
    data: data,
    inicio: inicio,
    fim: fim,
    duracaoMin: duracaoMin,
    tecnicos: tecnicos,
    tecnico: tecnico,
    abrirPeriodo: abrirPeriodo,
  );

  return showDialog<EscolhaAgendamento>(
    context: context,
    builder: (_) => celular
        ? Dialog.fullscreen(
            backgroundColor: AppCores.cardEscuro,
            child: SafeArea(child: painel),
          )
        : Dialog(
            backgroundColor: AppCores.cardEscuro,
            clipBehavior: Clip.antiAlias,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: AppCores.bordaEscura),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: painel,
            ),
          ),
  );
}

const _roxo = Color(0xFF7C3AED);

class _PainelAgendamento extends StatefulWidget {
  const _PainelAgendamento({
    required this.data,
    required this.inicio,
    required this.fim,
    required this.duracaoMin,
    required this.tecnicos,
    required this.tecnico,
    required this.abrirPeriodo,
  });

  final DateTime? data;
  final TimeOfDay? inicio;
  final TimeOfDay? fim;
  final int duracaoMin;
  final List<Map<String, dynamic>> tecnicos;
  final String? tecnico;
  final bool abrirPeriodo;

  @override
  State<_PainelAgendamento> createState() => _PainelAgendamentoState();
}

class _PainelAgendamentoState extends State<_PainelAgendamento> {
  static const _meses = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho',
    'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ];
  static const _semana = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
  static const _semanaLonga = [
    'Domingo', 'Segunda-feira', 'Terça-feira', 'Quarta-feira',
    'Quinta-feira', 'Sexta-feira', 'Sábado',
  ];

  static const _turnos = [
    (Icons.wb_sunny_outlined, 'Manhã', Color(0xFFFBBF24), [7, 8, 9, 10, 11]),
    (Icons.wb_twilight_rounded, 'Tarde', Color(0xFFFB923C), [12, 13, 14, 15, 16]),
    (Icons.nightlight_round, 'Noite', Color(0xFFA78BFA), [17, 18, 19, 20, 21]),
  ];

  final _feriados = FeriadosService.instancia;
  final _inicioCampo = TextEditingController();
  final _fimCampo = TextEditingController();

  late final DateTime _hoje;
  late DateTime _dia;
  late DateTime _mes;
  late int _inicio;
  int? _fim;
  late bool _periodo;

  /// Em "Início e fim": qual dos dois os botões de horário estão mudando.
  bool _mudandoFim = false;
  String? _tecnico;
  bool _verAgenda = false;
  String? _erro;

  /// Dias do mês com OS marcada (chave: dia).
  Map<int, int> _osNoMes = {};

  /// Null = carregando ou não foi possível ler.
  List<CompromissoAgenda>? _compromissos;
  bool _falhaAgenda = false;
  int _pedidoMes = 0;
  int _pedidoDia = 0;

  @override
  void initState() {
    super.initState();

    final agora = DateTime.now();
    _hoje = DateTime(agora.year, agora.month, agora.day);

    final d = widget.data;
    _dia = d == null || d.isBefore(_hoje)
        ? _hoje
        : DateTime(d.year, d.month, d.day);
    _mes = DateTime(_dia.year, _dia.month);

    final i = widget.inicio;
    _inicio = i == null ? 9 * 60 : i.hour * 60 + i.minute;

    final f = widget.fim;
    _fim = f == null ? null : f.hour * 60 + f.minute;
    _periodo =
        widget.abrirPeriodo || (_fim != null && _fim != _fimAutomatico());
    _fim ??= _fimAutomatico();

    // Abriu pelo campo "Término" com o início já escolhido.
    _mudandoFim = widget.abrirPeriodo && widget.inicio != null;

    _tecnico = widget.tecnico;
    _escreverHorarios();

    _feriados.addListener(_atualizar);
    _feriados.carregar();
    ConfigRotaEmpresa.carregar().then((_) => _atualizar());
    _carregarMes();
    _carregarDia();
  }

  @override
  void dispose() {
    _feriados.removeListener(_atualizar);
    _inicioCampo.dispose();
    _fimCampo.dispose();
    super.dispose();
  }

  void _atualizar() {
    if (mounted) setState(() {});
  }

  int? _fimAutomatico() {
    final t = _inicio + widget.duracaoMin;
    return t < 24 * 60 ? t : null;
  }

  int get _fimDaConta => _fim ?? (_inicio + widget.duracaoMin);

  void _escreverHorarios() {
    _inicioCampo.text = textoHorario(_inicio);
    _fimCampo.text = _fim == null ? '' : textoHorario(_fim!);
  }

  // -------------------------------------------------------------------
  // Dados reais: OS do mês (marcações) e agenda dos técnicos no dia
  // -------------------------------------------------------------------

  Future<void> _carregarMes() async {
    final pedido = ++_pedidoMes;
    final proximo = DateTime(_mes.year, _mes.month + 1);

    setState(() => _osNoMes = {});

    try {
      final r = await Supabase.instance.client
          .from('ordens_servico')
          .select('janela_inicio_agendada, status')
          .eq('deletado', false)
          .gte('janela_inicio_agendada', _mes.toUtc().toIso8601String())
          .lt('janela_inicio_agendada', proximo.toUtc().toIso8601String());

      if (!mounted || pedido != _pedidoMes) return;

      final conta = <int, int>{};
      for (final o in r) {
        if (_norm(o['status']).startsWith('CANCELAD')) continue;
        final d =
            DateTime.tryParse('${o['janela_inicio_agendada']}')?.toLocal();
        if (d != null) conta[d.day] = (conta[d.day] ?? 0) + 1;
      }

      setState(() => _osNoMes = conta);
    } catch (e) {
      debugPrint('AGENDAMENTO: OS do mês não carregadas: $e');
    }
  }

  static String _norm(dynamic v) =>
      (v ?? '').toString().trim().toUpperCase().replaceAll('_', ' ');

  /// OS que ainda ocupam o técnico naquele horário.
  static bool _ocupa(dynamic status) {
    final s = _norm(status);
    return !(s.startsWith('CANCELAD') ||
        s.startsWith('CONCLUID') ||
        s.startsWith('FINALIZAD') ||
        s == 'AGUARDANDO PECA' ||
        s == 'CLIENTE AUSENTE' ||
        s.contains('IMPROCEDENTE'));
  }

  Future<void> _carregarDia() async {
    final pedido = ++_pedidoDia;
    final dia = _dia;
    final seguinte = DateTime(dia.year, dia.month, dia.day + 1);

    setState(() {
      _compromissos = null;
      _falhaAgenda = false;
    });

    try {
      final r = await Supabase.instance.client
          .from('ordens_servico')
          .select('tecnico_id, status, numero_os, nome_segurado, '
              'janela_inicio_agendada, janela_fim_agendada')
          .eq('deletado', false)
          .gte('janela_inicio_agendada', dia.toUtc().toIso8601String())
          .lt('janela_inicio_agendada', seguinte.toUtc().toIso8601String())
          .order('janela_inicio_agendada');

      if (!mounted || pedido != _pedidoDia) return;

      final lista = <CompromissoAgenda>[];

      for (final o in r) {
        if (o['tecnico_id'] == null || !_ocupa(o['status'])) continue;

        final i =
            DateTime.tryParse('${o['janela_inicio_agendada']}')?.toLocal();
        if (i == null) continue;

        final f = DateTime.tryParse('${o['janela_fim_agendada']}')?.toLocal();
        final de = i.hour * 60 + i.minute;
        // Sem término (ou término inválido): considera a duração padrão.
        final ate = f != null && f.isAfter(i)
            ? de + f.difference(i).inMinutes
            : de + 70;

        lista.add(CompromissoAgenda(
          tecnicoId: o['tecnico_id'].toString(),
          inicio: de,
          fim: ate,
          descricao: [
            if ('${o['numero_os'] ?? ''}'.isNotEmpty) 'OS ${o['numero_os']}',
            if ('${o['nome_segurado'] ?? ''}'.isNotEmpty) o['nome_segurado'],
          ].join(' · '),
        ));
      }

      setState(() => _compromissos = lista);
    } catch (e) {
      debugPrint('AGENDAMENTO: agenda do dia não carregada: $e');
      if (mounted && pedido == _pedidoDia) {
        setState(() => _falhaAgenda = true);
      }
    }
  }

  bool _livre(Map<String, dynamic> t) => !_compromissos!.any(
        (c) =>
            c.tecnicoId == t['id'].toString() && c.choca(_inicio, _fimDaConta),
      );

  // -------------------------------------------------------------------
  // Ações
  // -------------------------------------------------------------------

  void _escolherDia(DateTime d) {
    if (d.isBefore(_hoje)) return;

    final trocouMes = d.year != _mes.year || d.month != _mes.month;

    setState(() {
      _dia = DateTime(d.year, d.month, d.day);
      _mes = DateTime(d.year, d.month);
    });

    if (trocouMes) _carregarMes();
    _carregarDia();
  }

  void _emDias(int n) =>
      _escolherDia(DateTime(_hoje.year, _hoje.month, _hoje.day + n));

  void _mudarMes(int n) {
    final novo = DateTime(_mes.year, _mes.month + n);
    if (novo.isBefore(DateTime(_hoje.year, _hoje.month))) return;

    setState(() => _mes = novo);
    _carregarMes();
  }

  void _definirInicio(int min, {bool escrever = true}) {
    final duracao = _fim == null ? widget.duracaoMin : _fim! - _inicio;

    setState(() {
      _erro = null;
      _inicio = min.clamp(0, 24 * 60 - 1);

      if (_periodo) {
        // Mantém a duração que a pessoa tinha escolhido.
        final novo = _inicio + (duracao > 0 ? duracao : widget.duracaoMin);
        _fim = novo < 24 * 60 ? novo : 24 * 60 - 1;
      } else {
        _fim = _fimAutomatico();
      }

      if (escrever) _inicioCampo.text = textoHorario(_inicio);
      _fimCampo.text = _fim == null ? '' : textoHorario(_fim!);
    });
  }

  void _definirFim(int min, {bool escrever = true}) {
    setState(() {
      _erro = null;
      _fim = min.clamp(0, 24 * 60 - 1);
      if (escrever) _fimCampo.text = textoHorario(_fim!);
    });
  }

  static const _duracoes = [30, 60, 90, 120, 180, 240];

  static String _textoDuracao(int min) {
    final h = min ~/ 60;
    final m = min % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
  }

  /// Toque em um dos horários prontos.
  void _tocarHora(int min) {
    if (_periodo && _mudandoFim) {
      _definirFim(min);
      return;
    }

    _definirInicio(min);

    // Escolheu o início: o próximo toque já é o término.
    if (_periodo) setState(() => _mudandoFim = true);
  }

  void _confirmar() {
    final i = lerHorario(_inicioCampo.text);

    if (i == null) {
      setState(() => _erro = 'Informe um horário válido, como 14:30.');
      return;
    }

    final fimUnico = i + widget.duracaoMin;
    final f = _periodo
        ? lerHorario(_fimCampo.text)
        : (fimUnico < 24 * 60 ? fimUnico : null);

    if (_periodo && f == null) {
      setState(() => _erro = 'Informe o horário de término, como 15:30.');
      return;
    }

    if (_periodo && f! <= i) {
      setState(() {
        _mudandoFim = true;
        _erro = 'O término precisa ser depois do início.';
      });
      return;
    }

    TimeOfDay hora(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);

    Navigator.pop(
      context,
      EscolhaAgendamento(
        data: _dia,
        inicio: hora(i),
        fim: f == null ? null : hora(f),
        tecnico: _tecnico,
      ),
    );
  }

  /// Avisos que ajudam, mas não impedem o agendamento.
  List<String> get _avisos {
    final agora = DateTime.now();
    final inicio =
        DateTime(_dia.year, _dia.month, _dia.day, _inicio ~/ 60, _inicio % 60);
    final config = ConfigRotaEmpresa.atual;
    final horario = config.horarios[_dia.weekday % 7];
    final feriados = _feriados.doDia(_dia);

    return [
      if (inicio.isBefore(agora)) 'Este horário já passou.',
      if (feriados.isNotEmpty) descricaoFeriados(feriados),
      if (horario != null && !horario.aberto)
        'A empresa não abre neste dia.'
      else if (inicio.isBefore(config.inicioDoDia(_dia)) ||
          inicio.isAfter(config.fimDoDia(_dia)))
        'Fora do horário de funcionamento da empresa.',
    ];
  }

  // -------------------------------------------------------------------
  // Tela
  // -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _cabecalho(),
        const Divider(height: 1, color: AppCores.bordaEscura),
        Flexible(
          child: LayoutBuilder(
            builder: (context, c) {
              final largo = c.maxWidth >= 720;
              final margem = largo ? 20.0 : 14.0;

              return SingleChildScrollView(
                padding: EdgeInsets.all(margem),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (largo)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 11, child: _calendario()),
                          const SizedBox(width: 14),
                          Expanded(flex: 9, child: _colunaHorario()),
                        ],
                      )
                    else ...[
                      _atalhos(),
                      const SizedBox(height: 12),
                      _calendario(),
                      const SizedBox(height: 12),
                      _colunaHorario(),
                    ],
                    if (largo) ...[
                      const SizedBox(height: 14),
                      _atalhos(),
                    ],
                    const SizedBox(height: 14),
                    _disponibilidade(),
                  ],
                ),
              );
            },
          ),
        ),
        const Divider(height: 1, color: AppCores.bordaEscura),
        _rodape(),
      ],
    );
  }

  BoxDecoration _caixa() => BoxDecoration(
        color: AppCores.superficie,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      );

  Widget _cabecalho() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4C1D95), _roxo],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.calendar_month_rounded,
                color: Colors.white, size: 26),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selecionar data e horário',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'Agende a execução do serviço',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Fechar',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }

  // ---------- calendário ----------

  Widget _calendario() {
    final primeiro = DateTime(_mes.year, _mes.month, 1);
    final recuo = primeiro.weekday % 7; // domingo = 0
    final diasNoMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    final semanas = ((recuo + diasNoMes) / 7).ceil();
    final podeVoltar =
        _mes.isAfter(DateTime(_hoje.year, _hoje.month));

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      decoration: _caixa(),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Mês anterior',
                onPressed: podeVoltar ? () => _mudarMes(-1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
                color: Colors.white,
                disabledColor: Colors.white24,
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${_meses[_mes.month - 1]} de ${_mes.year}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Próximo mês',
                onPressed: () => _mudarMes(1),
                icon: const Icon(Icons.chevron_right_rounded),
                color: Colors.white,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(
                    _semana[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: i == 0
                          ? AppCores.calendarioDomingo
                          : i == 6
                              ? AppCores.calendarioSabado
                              : AppCores.textoSecundario,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var s = 0; s < semanas; s++)
            Row(
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: _celula(
                      DateTime(_mes.year, _mes.month, s * 7 + d - recuo + 1),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          const Wrap(
            spacing: 14,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              _Legenda(cor: AppCores.concluido, texto: 'Tem OS marcada'),
              _Legenda(
                  cor: AppCores.calendarioFeriadoNacional, texto: 'Feriado'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _celula(DateTime d) {
    final doMes = d.month == _mes.month;
    final passado = d.isBefore(_hoje);
    final escolhido = d == _dia;
    final hoje = d == _hoje;
    final feriados = doMes ? _feriados.doDia(d) : const <Feriado>[];
    final temOs = doMes && (_osNoMes[d.day] ?? 0) > 0;

    final cor = escolhido
        ? Colors.white
        : !doMes || passado
            ? Colors.white24
            : corDoDia(d, feriados);

    Widget celula = SizedBox(
      height: 46,
      child: Center(
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: passado ? null : () => _escolherDia(d),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: escolhido
                  ? const LinearGradient(
                      colors: [Color(0xFF6D28D9), Color(0xFF8B5CF6)],
                    )
                  : null,
              color: !escolhido && feriados.isNotEmpty && !passado
                  ? cor.withValues(alpha: .14)
                  : null,
              border: hoje && !escolhido ? Border.all(color: _roxo) : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${d.day}',
                  style: TextStyle(
                    color: cor,
                    fontSize: 14.5,
                    height: 1.1,
                    fontWeight:
                        escolhido || hoje ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: !temOs
                        ? Colors.transparent
                        : escolhido
                            ? Colors.white
                            : AppCores.concluido,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final dica = [
      if (feriados.isNotEmpty) descricaoFeriados(feriados),
      if (temOs) '${_osNoMes[d.day]} OS neste dia',
    ].join('\n');

    if (dica.isNotEmpty) celula = Tooltip(message: dica, child: celula);

    return celula;
  }

  // ---------- horário ----------

  Widget _colunaHorario() {
    final avisos = _avisos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                _roxo.withValues(alpha: .35),
                _roxo.withValues(alpha: .12),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _roxo.withValues(alpha: .5)),
          ),
          child: Row(
            children: [
              const Icon(Icons.event_available_rounded,
                  color: Color(0xFFC4B5FD), size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_semanaLonga[_dia.weekday % 7]}, ${_dia.day} de '
                      '${_meses[_dia.month - 1].toLowerCase()}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _fim == null
                          ? 'Às ${textoHorario(_inicio)}'
                          : 'Das ${textoHorario(_inicio)} às '
                              '${textoHorario(_fim!)}'
                              '${_fim! > _inicio ? ' · ${_textoDuracao(_fim! - _inicio)}' : ''}',
                      style: const TextStyle(
                        color: Color(0xFFDDD6FE),
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: _caixa(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _aba('Horário único', !_periodo, () {
                      setState(() {
                        _periodo = false;
                        _mudandoFim = false;
                        _erro = null;
                        _fim = _fimAutomatico();
                        _escreverHorarios();
                      });
                    }),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _aba('Início e fim', _periodo, () {
                      setState(() {
                        _periodo = true;
                        _mudandoFim = false;
                        _erro = null;
                        _fim ??= 24 * 60 - 1;
                        _escreverHorarios();
                      });
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_periodo) ...[
                Row(
                  children: [
                    Expanded(child: _passo('1. Início', false)),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(Icons.arrow_forward_rounded,
                          color: Colors.white54, size: 18),
                    ),
                    Expanded(child: _passo('2. Término', true)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _mudandoFim
                      ? 'Agora toque no horário em que termina:'
                      : 'Toque no horário em que começa:',
                  style: const TextStyle(
                    color: Color(0xFFDDD6FE),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              for (final t in _turnos) _turno(t.$1, t.$2, t.$3, t.$4),
              if (_periodo) ...[
                const SizedBox(height: 4),
                const Text(
                  'Ou escolha quanto tempo vai durar:',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in _duracoes)
                      _Botao(
                        ativo: _fim != null && _fim! - _inicio == d,
                        altura: 36,
                        folga: 12,
                        aoTocar: _inicio + d < 24 * 60
                            ? () => _definirFim(_inicio + d)
                            : null,
                        child: Text(_textoDuracao(d)),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ] else
                const SizedBox(height: 4),
              if (_periodo && _mudandoFim)
                _campoHora(
                  'Outro horário de término',
                  _fimCampo,
                  _fim ?? _inicio,
                  _definirFim,
                )
              else
                _campoHora(
                  _periodo ? 'Outro horário de início' : 'Outro horário',
                  _inicioCampo,
                  _inicio,
                  _definirInicio,
                ),
              if (_erro != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _erro!,
                    style: const TextStyle(
                      color: AppCores.despesa,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              for (final a in avisos)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          color: AppCores.alerta, size: 17),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          a,
                          style: const TextStyle(
                            color: AppCores.alerta,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _aba(String texto, bool ativa, VoidCallback aoTocar) {
    return _Botao(
      ativo: ativa,
      altura: 40,
      aoTocar: aoTocar,
      child: Text(texto),
    );
  }

  /// Cartão grande de Início ou Término; o roxo é o que está sendo escolhido.
  Widget _passo(String rotulo, bool fim) {
    final ativo = _mudandoFim == fim;
    final hora = fim
        ? (_fim == null ? '--:--' : textoHorario(_fim!))
        : textoHorario(_inicio);

    return Material(
      color: ativo ? _roxo.withValues(alpha: .28) : AppCores.fundoEscuro,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: ativo ? const Color(0xFFA78BFA) : Colors.white24,
          width: ativo ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() {
          _mudandoFim = fim;
          _erro = null;
          _escreverHorarios();
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: Column(
            children: [
              Text(
                rotulo,
                style: TextStyle(
                  color: ativo
                      ? const Color(0xFFDDD6FE)
                      : AppCores.textoSecundario,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  hora,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _turno(IconData icone, String nome, Color cor, List<int> horas) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icone, color: cor, size: 18),
          const SizedBox(width: 6),
          SizedBox(
            width: 46,
            child: Text(
              nome,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ),
          for (final h in horas) ...[
            const SizedBox(width: 5),
            Expanded(
              child: _Botao(
                ativo: _inicio == h * 60 || (_periodo && _fim == h * 60),
                noMeio: _periodo &&
                    _fim != null &&
                    h * 60 > _inicio &&
                    h * 60 < _fim!,
                altura: 38,
                // O término nunca pode ser antes do início.
                aoTocar: _periodo && _mudandoFim && h * 60 <= _inicio
                    ? null
                    : () => _tocarHora(h * 60),
                child: Text(textoHorario(h * 60)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _campoHora(
    String rotulo,
    TextEditingController campo,
    int atual,
    void Function(int min, {bool escrever}) definir,
  ) {
    Widget seta(IconData i, int passo, String dica) => IconButton(
          tooltip: dica,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 40),
          onPressed: () => definir(atual + passo),
          icon: Icon(i, color: Colors.white, size: 20),
        );

    return TextField(
      key: ValueKey(rotulo),
      controller: campo,
      keyboardType: TextInputType.datetime,
      textAlign: TextAlign.center,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
        LengthLimitingTextInputFormatter(5),
      ],
      style: const TextStyle(
        color: Colors.white,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
      onTap: () => campo.selection =
          TextSelection(baseOffset: 0, extentOffset: campo.text.length),
      onChanged: (t) {
        // Só acompanha quando o horário já está completo.
        final digitos = t.replaceAll(':', '').length;
        final min = digitos >= 3 ? lerHorario(t) : null;
        if (min != null) definir(min, escrever: false);
      },
      onSubmitted: (t) {
        final min = lerHorario(t);
        if (min != null) definir(min);
      },
      decoration: InputDecoration(
        labelText: rotulo,
        labelStyle: const TextStyle(color: AppCores.textoSecundario),
        isDense: true,
        filled: true,
        fillColor: AppCores.fundoEscuro,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIcon: seta(Icons.remove_rounded, -15, 'Menos 15 min'),
        prefixIconConstraints: const BoxConstraints(minWidth: 34),
        suffixIcon: seta(Icons.add_rounded, 15, 'Mais 15 min'),
        suffixIconConstraints: const BoxConstraints(minWidth: 34),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white24),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _roxo, width: 1.5),
        ),
      ),
    );
  }

  // ---------- atalhos ----------

  Widget _atalhos() {
    final falta = DateTime.utc(_dia.year, _dia.month, _dia.day)
        .difference(DateTime.utc(_hoje.year, _hoje.month, _hoje.day))
        .inDays;

    const opcoes = [
      (0, 'Hoje'),
      (1, 'Amanhã'),
      (2, 'Em 2 dias'),
      (3, 'Em 3 dias'),
      (7, 'Em 7 dias'),
      (15, 'Em 15 dias'),
      (30, 'Em 30 dias'),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Icon(Icons.bolt_rounded, color: Color(0xFFA78BFA), size: 20),
        for (final o in opcoes)
          _Botao(
            ativo: falta == o.$1,
            altura: 38,
            folga: 14,
            aoTocar: () => _emDias(o.$1),
            child: Text(o.$2),
          ),
      ],
    );
  }

  // ---------- técnicos livres ----------

  Widget _disponibilidade() {
    final lista = _compromissos;
    final quando = textoHorario(_inicio);

    final String titulo;
    Color cor = AppCores.textoSecundario;

    if (widget.tecnicos.isEmpty) {
      titulo = 'Nenhum técnico cadastrado ainda';
    } else if (_falhaAgenda) {
      titulo = 'Não foi possível ver a agenda dos técnicos agora';
      cor = AppCores.alerta;
    } else if (lista == null) {
      titulo = 'Vendo quem está livre...';
    } else {
      final n = widget.tecnicos.where(_livre).length;
      cor = n == 0 ? AppCores.despesa : AppCores.concluido;
      titulo = n == 0
          ? 'Nenhum técnico livre às $quando'
          : n == 1
              ? '1 técnico livre às $quando'
              : '$n técnicos livres às $quando';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _caixa(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, color: cor, size: 11),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      titulo,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (_falhaAgenda)
                TextButton(
                  onPressed: _carregarDia,
                  child: const Text('Tentar de novo'),
                )
              else if (lista != null && lista.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _verAgenda = !_verAgenda),
                  icon: Icon(
                    _verAgenda
                        ? Icons.expand_less_rounded
                        : Icons.event_note_rounded,
                    size: 18,
                  ),
                  label: Text(_verAgenda
                      ? 'Esconder agenda'
                      : 'Ver agenda dos técnicos'),
                ),
            ],
          ),
          if (lista != null && widget.tecnicos.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in widget.tecnicos) _fichaTecnico(t),
              ],
            ),
            if (_verAgenda) ...[
              const SizedBox(height: 12),
              for (final t in widget.tecnicos) _agendaDe(t, lista),
            ],
          ],
        ],
      ),
    );
  }

  Widget _fichaTecnico(Map<String, dynamic> t) {
    final nome = (t['nome'] ?? '').toString();
    final livre = _livre(t);

    return _Botao(
      ativo: _tecnico == nome,
      altura: 40,
      folga: 12,
      aoTocar: () => setState(
        () => _tecnico = _tecnico == nome ? widget.tecnico : nome,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            livre ? Icons.check_circle_rounded : Icons.schedule_rounded,
            size: 16,
            color: livre ? AppCores.concluido : AppCores.alerta,
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 170),
            child: Text(
              livre ? nome : '$nome · ocupado',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _agendaDe(Map<String, dynamic> t, List<CompromissoAgenda> lista) {
    final dele =
        lista.where((c) => c.tecnicoId == t['id'].toString()).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (t['nome'] ?? '').toString(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          if (dele.isEmpty)
            const Text(
              'Dia livre',
              style: TextStyle(color: AppCores.concluido, fontSize: 13),
            )
          else
            for (final c in dele)
              Text(
                '${textoHorario(c.inicio)}–'
                '${textoHorario(c.fim.clamp(0, 24 * 60 - 1))}'
                '${c.descricao.isEmpty ? '' : '  ${c.descricao}'}',
                style: TextStyle(
                  color: c.choca(_inicio, _fimDaConta)
                      ? AppCores.alerta
                      : AppCores.textoSecundario,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
        ],
      ),
    );
  }

  // ---------- rodapé ----------

  Widget _rodape() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              side: const BorderSide(color: Colors.white24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _roxo,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _confirmar,
              icon: const Icon(Icons.check_rounded, size: 20),
              label: const Text(
                'Confirmar agendamento',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.cor, required this.texto});

  final Color cor;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 8, color: cor),
        const SizedBox(width: 5),
        Text(
          texto,
          style:
              const TextStyle(color: AppCores.textoSecundario, fontSize: 11.5),
        ),
      ],
    );
  }
}

/// Botão do painel: roxo quando escolhido, contorno quando não.
class _Botao extends StatelessWidget {
  const _Botao({
    required this.ativo,
    required this.altura,
    required this.aoTocar,
    required this.child,
    this.folga = 4,
    this.noMeio = false,
  });

  final bool ativo;
  final double altura;
  final double folga;
  final VoidCallback? aoTocar;
  final Widget child;

  /// Horário entre o início e o término.
  final bool noMeio;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ativo
          ? _roxo
          : noMeio
              ? _roxo.withValues(alpha: .28)
              : AppCores.fundoEscuro,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: ativo
              ? const Color(0xFFA78BFA)
              : aoTocar == null
                  ? Colors.white10
                  : Colors.white24,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Container(
          height: altura,
          padding: EdgeInsets.symmetric(horizontal: folga),
          child: Center(
            widthFactor: 1,
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: aoTocar == null && !ativo
                    ? Colors.white30
                    : Colors.white,
                fontSize: 13,
                fontWeight: ativo ? FontWeight.w800 : FontWeight.w500,
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
