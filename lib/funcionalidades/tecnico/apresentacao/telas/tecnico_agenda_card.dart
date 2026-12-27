import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/calendario/cores_calendario.dart';
import '../../../../compartilhado/calendario/feriados_service.dart';
import '../../../../compartilhado/calendario/legenda_calendario.dart';
import '../../../../compartilhado/tema_cores.dart';

/// ======================================================
/// AGENDA DO TÉCNICO (feita para celular)
/// ======================================================
///
/// - Semana inteira (dom a sáb) numa única linha.
/// - Deslize para os lados para trocar de semana.
/// - Toque no mês para abrir o calendário completo.
/// - Cada dia mostra a cor do tipo (sábado, domingo, feriados)
///   e quantas OS o técnico tem nele.

class TecnicoAgendaCard extends StatefulWidget {
  final DateTime selectedDate;

  final Function(DateTime) onDateSelected;

  /// Mantido por compatibilidade com a tela atual.
  final DateTime dataCadastro;

  const TecnicoAgendaCard({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
    required this.dataCadastro,
  });

  @override
  State<TecnicoAgendaCard> createState() => _TecnicoAgendaCardState();
}

class _TecnicoAgendaCardState extends State<TecnicoAgendaCard> {
  final SupabaseClient _supabase = Supabase.instance.client;
  final FeriadosService _feriados = FeriadosService.instancia;

  static const List<String> _diasCurtos = [
    'DOM',
    'SEG',
    'TER',
    'QUA',
    'QUI',
    'SEX',
    'SÁB',
  ];

  static const List<String> _diasLongos = [
    'Domingo',
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
  ];

  static const List<String> _meses = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];

  /// Domingo da semana exibida.
  late DateTime _semana;

  /// Quantidade de OS por dia (chave yyyy-m-d).
  final Map<String, int> _quantidadeOS = {};

  String? _tecnicoId;
  int _consulta = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();

    _semana = _domingoDe(widget.selectedDate);

    _feriados.addListener(_atualizarFeriados);
    _feriados.carregar();

    _carregarQuantidadeOS();
  }

  @override
  void didUpdateWidget(covariant TecnicoAgendaCard antigo) {
    super.didUpdateWidget(antigo);

    // Se a data mudou por fora, mostra a semana dela.
    if (!_mesmoDia(antigo.selectedDate, widget.selectedDate)) {
      final nova = _domingoDe(widget.selectedDate);

      if (!_mesmoDia(nova, _semana)) {
        setState(() => _semana = nova);
        _carregarQuantidadeOS();
      }
    }
  }

  @override
  void dispose() {
    _feriados.removeListener(_atualizarFeriados);
    super.dispose();
  }

  void _atualizarFeriados() {
    if (mounted) setState(() {});
  }

  // ====================================================
  // DATAS
  // ====================================================

  DateTime _soData(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime _domingoDe(DateTime d) {
    final dia = _soData(d);

    // weekday: segunda = 1 ... domingo = 7.
    return dia.subtract(Duration(days: dia.weekday % 7));
  }

  bool _mesmoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _chave(DateTime d) => '${d.year}-${d.month}-${d.day}';

  // ====================================================
  // QUANTIDADE DE OS DA SEMANA (uma única consulta)
  // ====================================================

  Future<void> _carregarQuantidadeOS() async {
    final consulta = ++_consulta;

    if (mounted) setState(() => _loading = true);

    try {
      if (_tecnicoId == null) {
        final user = _supabase.auth.currentUser;

        if (user == null) return;

        final tecnico = await _supabase
            .from('tecnicos')
            .select('id')
            .eq('user_id', user.id)
            .maybeSingle();

        if (tecnico == null) return;

        _tecnicoId = tecnico['id'].toString();
      }

      final inicio = _semana;
      final fim = _semana.add(const Duration(days: 7));

      final resposta = await _supabase
          .from('ordens_servico')
          .select('janela_inicio_agendada')
          .eq('tecnico_id', _tecnicoId!)
          .eq('deletado', false)
          .gte('janela_inicio_agendada', inicio.toUtc().toIso8601String())
          .lt('janela_inicio_agendada', fim.toUtc().toIso8601String());

      final contagem = <String, int>{};

      for (final item in resposta) {
        final data = DateTime.tryParse(
          item['janela_inicio_agendada']?.toString() ?? '',
        );

        if (data == null) continue;

        final chave = _chave(data.toLocal());

        contagem[chave] = (contagem[chave] ?? 0) + 1;
      }

      // Ignora respostas de consultas antigas.
      if (!mounted || consulta != _consulta) return;

      setState(() {
        _quantidadeOS
          ..clear()
          ..addAll(contagem);
      });
    } catch (e) {
      debugPrint('ERRO AO CARREGAR AGENDA: $e');
    } finally {
      if (mounted && consulta == _consulta) {
        setState(() => _loading = false);
      }
    }
  }

  // ====================================================
  // NAVEGAÇÃO
  // ====================================================

  void _mudarSemana(int delta) {
    setState(() {
      _semana = _semana.add(Duration(days: 7 * delta));
    });

    _carregarQuantidadeOS();
  }

  void _irParaHoje() {
    final hoje = _soData(DateTime.now());

    setState(() => _semana = _domingoDe(hoje));

    widget.onDateSelected(hoje);

    _carregarQuantidadeOS();
  }

  Future<void> _abrirCalendario() async {
    final escolhida = await showDatePicker(
      context: context,
      initialDate: widget.selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('pt', 'BR'),
    );

    if (escolhida == null) return;

    setState(() => _semana = _domingoDe(escolhida));

    widget.onDateSelected(escolhida);

    _carregarQuantidadeOS();
  }

  void _aoDeslizar(DragEndDetails detalhes) {
    final velocidade = detalhes.primaryVelocity ?? 0;

    if (velocidade < -250) _mudarSemana(1);
    if (velocidade > 250) _mudarSemana(-1);
  }

  // ====================================================
  // BUILD
  // ====================================================

  @override
  Widget build(BuildContext context) {
    final dias = List.generate(7, (i) => _semana.add(Duration(days: i)));

    // Quinta-feira representa o mês da semana exibida.
    final referencia = dias[4];

    final hoje = _soData(DateTime.now());
    final naSemanaAtual = _mesmoDia(_semana, _domingoDe(hoje));
    final mostrarHoje =
        !naSemanaAtual || !_mesmoDia(widget.selectedDate, hoje);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---------------- Cabeçalho ----------------
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _abrirCalendario,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          color: AppCores.primaria,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${_primeiraMaiuscula(_meses[referencia.month - 1])}'
                            ' ${referencia.year}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppCores.textoBranco,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppCores.textoSecundario,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              if (mostrarHoje)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: TextButton(
                    onPressed: _irParaHoje,
                    style: TextButton.styleFrom(
                      backgroundColor: AppCores.primaria.withOpacity(0.14),
                      foregroundColor: AppCores.primaria,
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    child: const Text(
                      'Hoje',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),

              _botaoSeta(Icons.chevron_left_rounded, () => _mudarSemana(-1)),
              _botaoSeta(Icons.chevron_right_rounded, () => _mudarSemana(1)),
            ],
          ),

          const SizedBox(height: 8),

          // ---------------- Semana (deslizar para trocar) ----------------
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragEnd: _aoDeslizar,
            child: Row(
              children: [
                for (final dia in dias) Expanded(child: _celula(dia, hoje)),
              ],
            ),
          ),

          const SizedBox(height: 12),

          _resumoDoDia(),

          const SizedBox(height: 10),

          const LegendaCalendario(compacta: true),
        ],
      ),
    );
  }

  String _primeiraMaiuscula(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  Widget _botaoSeta(IconData icone, VoidCallback aoTocar) {
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        padding: EdgeInsets.zero,
        onPressed: aoTocar,
        icon: Icon(icone, color: AppCores.textoBranco, size: 24),
      ),
    );
  }

  // ====================================================
  // CÉLULA DO DIA
  // ====================================================

  Widget _celula(DateTime dia, DateTime hoje) {
    final feriados = _feriados.doDia(dia);
    final cor = corDoDia(dia, feriados);

    final selecionado = _mesmoDia(dia, widget.selectedDate);
    final ehHoje = _mesmoDia(dia, hoje);
    final quantidade = _quantidadeOS[_chave(dia)] ?? 0;

    final destaque =
        feriados.isNotEmpty ||
        dia.weekday == DateTime.sunday ||
        dia.weekday == DateTime.saturday;

    final celula = GestureDetector(
      onTap: () => widget.onDateSelected(dia),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selecionado
              ? AppCores.primaria
              : (destaque ? cor.withOpacity(0.11) : Colors.white10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selecionado
                ? AppCores.primaria
                : (ehHoje
                      ? AppCores.primaria
                      : (destaque ? cor.withOpacity(0.35) : Colors.transparent)),
            width: ehHoje && !selecionado ? 1.5 : 1,
          ),
          boxShadow: selecionado
              ? [
                  BoxShadow(
                    color: AppCores.primaria.withOpacity(0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _diasCurtos[dia.weekday % 7],
              style: TextStyle(
                color: selecionado ? Colors.white70 : cor.withOpacity(0.85),
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${dia.day}',
              style: TextStyle(
                color: selecionado ? Colors.white : cor,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 6),
            _indicadorOS(quantidade, selecionado, feriados.isNotEmpty, cor),
          ],
        ),
      ),
    );

    if (feriados.isEmpty) return celula;

    return Tooltip(message: descricaoFeriados(feriados), child: celula);
  }

  /// Bolinha com a quantidade de OS, ou um ponto de feriado.
  Widget _indicadorOS(int quantidade, bool selecionado, bool feriado, Color cor) {
    if (quantidade > 0) {
      return Container(
        constraints: const BoxConstraints(minWidth: 18),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: selecionado
              ? Colors.white
              : AppCores.concluido.withOpacity(0.18),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '$quantidade',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selecionado ? AppCores.primaria : AppCores.concluido,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
    }

    return Container(
      width: 5,
      height: 5,
      margin: const EdgeInsets.symmetric(vertical: 6.5),
      decoration: BoxDecoration(
        color: feriado
            ? (selecionado ? Colors.white : cor)
            : Colors.white.withOpacity(0.14),
        shape: BoxShape.circle,
      ),
    );
  }

  // ====================================================
  // RESUMO DO DIA SELECIONADO
  // ====================================================

  Widget _resumoDoDia() {
    final dia = widget.selectedDate;
    final feriados = _feriados.doDia(dia);
    final quantidade = _quantidadeOS[_chave(_soData(dia))];

    final titulo =
        '${_diasLongos[dia.weekday % 7]}, ${dia.day} de '
        '${_meses[dia.month - 1]}';

    String textoOS;

    if (_loading && quantidade == null) {
      textoOS = 'Carregando...';
    } else if (quantidade == null) {
      textoOS = 'Dia fora da semana exibida';
    } else if (quantidade == 0) {
      textoOS = 'Nenhuma OS agendada';
    } else if (quantidade == 1) {
      textoOS = '1 OS agendada';
    } else {
      textoOS = '$quantidade OS agendadas';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.18),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            textoOS,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
            ),
          ),
          for (final f in feriados)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Icon(Icons.celebration_rounded,
                      size: 14, color: corDoFeriado(f.tipo)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${f.rotuloTipo}: ${f.nome}',
                      style: TextStyle(
                        color: corDoFeriado(f.tipo),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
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
}
