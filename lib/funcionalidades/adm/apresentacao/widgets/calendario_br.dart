import 'package:flutter/material.dart';

import '../../../../compartilhado/calendario/cores_calendario.dart';
import '../../../../compartilhado/calendario/feriados.dart';
import '../../../../compartilhado/calendario/feriados_service.dart';
import '../../../../compartilhado/calendario/legenda_calendario.dart';
import '../../../../compartilhado/tema_cores.dart';
import 'gerenciar_feriados_dialog.dart';

/// Mantém a chamada que a tela do administrativo já usa.
Widget buildCalendarioBR({
  DateTime? selectedDay,
  required Function(DateTime selectedDay) onDaySelected,
  Map<String, int> osPorDia = const {},
}) {
  return CalendarioBR(
    selectedDay: selectedDay,
    onDaySelected: onDaySelected,
    osPorDia: osPorDia,
  );
}

/// Chave de um dia no mapa de contagem de OS ("2026-12-25").
String chaveDiaCalendario(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// ======================================================
/// CALENDÁRIO DO ADMINISTRATIVO
/// ======================================================
///
/// Cores por tipo de dia (vêm do tema_cores):
/// dia de semana, domingo, feriado nacional, estadual e municipal.
/// Os feriados seguem a localidade (cidade/UF) da base.

class CalendarioBR extends StatefulWidget {
  final DateTime? selectedDay;
  final Function(DateTime selectedDay) onDaySelected;

  /// Quantidade de OS de cada dia (chave: [chaveDiaCalendario]).
  final Map<String, int> osPorDia;

  const CalendarioBR({
    super.key,
    this.selectedDay,
    required this.onDaySelected,
    this.osPorDia = const {},
  });

  @override
  State<CalendarioBR> createState() => _CalendarioBRState();
}

class _CalendarioBRState extends State<CalendarioBR> {
  final FeriadosService _feriados = FeriadosService.instancia;

  late DateTime _mes;
  late DateTime _selecionado;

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

  static const List<String> _diasSemana = [
    'D',
    'S',
    'T',
    'Q',
    'Q',
    'S',
    'S',
  ];

  @override
  void initState() {
    super.initState();

    final base = widget.selectedDay ?? DateTime.now();

    _selecionado = DateTime(base.year, base.month, base.day);
    _mes = DateTime(base.year, base.month);

    _feriados.addListener(_atualizar);
    _feriados.carregar();
  }

  @override
  void dispose() {
    _feriados.removeListener(_atualizar);
    super.dispose();
  }

  void _atualizar() {
    if (mounted) setState(() {});
  }

  bool _mesmoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _mudarMes(int delta) {
    setState(() {
      _mes = DateTime(_mes.year, _mes.month + delta);
    });
  }

  void _selecionar(DateTime dia) {
    setState(() => _selecionado = dia);
    widget.onDaySelected(dia);
  }

  Future<void> _abrirFeriados() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const GerenciarFeriadosDialog(),
    );

    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final feriadosDoSelecionado = _feriados.doDia(_selecionado);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppCores.cardEscuro, AppCores.cardEscuro.withOpacity(0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.primaria.withOpacity(0.15)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.30),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---------------- Cabeçalho ----------------
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                color: AppCores.primaria,
                size: 24,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Agenda',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Feriados da base',
                onPressed: _abrirFeriados,
                icon: const Icon(
                  Icons.event_note_rounded,
                  color: AppCores.textoSecundario,
                ),
              ),
            ],
          ),

          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 14,
                color: AppCores.textoSecundario,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Feriados de ${_feriados.descricaoBase}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // ---------------- Navegação de mês ----------------
          Row(
            children: [
              IconButton(
                onPressed: () => _mudarMes(-1),
                icon: const Icon(
                  Icons.chevron_left_rounded,
                  color: AppCores.textoBranco,
                ),
              ),
              Expanded(
                child: Text(
                  '${_meses[_mes.month - 1]} de ${_mes.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _mudarMes(1),
                icon: const Icon(
                  Icons.chevron_right_rounded,
                  color: AppCores.textoBranco,
                ),
              ),
            ],
          ),

          // ---------------- Dias da semana ----------------
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        _diasSemana[i],
                        style: TextStyle(
                          color: i == 0
                              ? AppCores.calendarioDomingo
                              : (i == 6
                                    ? AppCores.calendarioSabado
                                    : AppCores.textoSecundario),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),

          _grade(),

          const SizedBox(height: 12),

          // ---------------- Feriado do dia selecionado ----------------
          if (feriadosDoSelecionado.isNotEmpty)
            for (final f in feriadosDoSelecionado)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: corDoFeriado(f.tipo).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: corDoFeriado(f.tipo).withOpacity(0.35),
                    ),
                  ),
                  child: Text(
                    '${f.rotuloTipo}: ${f.nome}',
                    style: TextStyle(
                      color: corDoFeriado(f.tipo),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

          const SizedBox(height: 6),
          const LegendaCalendario(),
        ],
      ),
    );
  }

  // ====================================================
  // GRADE DO MÊS (semana começa no domingo)
  // ====================================================

  Widget _grade() {
    final primeiro = DateTime(_mes.year, _mes.month, 1);
    final diasNoMes = DateTime(_mes.year, _mes.month + 1, 0).day;

    // DateTime.weekday: segunda = 1 ... domingo = 7.
    final deslocamento = primeiro.weekday % 7;

    final celulas = <DateTime?>[
      for (var i = 0; i < deslocamento; i++) null,
      for (var d = 1; d <= diasNoMes; d++) DateTime(_mes.year, _mes.month, d),
    ];

    while (celulas.length % 7 != 0) {
      celulas.add(null);
    }

    return Column(
      children: [
        for (var linha = 0; linha < celulas.length ~/ 7; linha++)
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Expanded(child: _celula(celulas[linha * 7 + col])),
            ],
          ),
      ],
    );
  }

  Widget _celula(DateTime? dia) {
    if (dia == null) {
      return const AspectRatio(aspectRatio: 1.15, child: SizedBox());
    }

    final feriados = _feriados.doDia(dia);
    final cor = corDoDia(dia, feriados);

    final selecionado = _mesmoDia(dia, _selecionado);
    final hoje = _mesmoDia(dia, DateTime.now());
    final qtdOs = widget.osPorDia[chaveDiaCalendario(dia)] ?? 0;
    final destaque =
        feriados.isNotEmpty ||
        dia.weekday == DateTime.sunday ||
        dia.weekday == DateTime.saturday;

    Widget celula = AspectRatio(
      aspectRatio: 1.15,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: GestureDetector(
          onTap: () => _selecionar(dia),
          child: Container(
            decoration: BoxDecoration(
              color: selecionado
                  ? AppCores.primaria
                  : (destaque ? cor.withOpacity(0.14) : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: hoje && !selecionado
                    ? AppCores.primaria
                    : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${dia.day}',
                      style: TextStyle(
                        color: selecionado ? Colors.white : cor,
                        fontWeight: destaque || selecionado
                            ? FontWeight.bold
                            : FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                    if (qtdOs > 0)
                      Text(
                        qtdOs == 1 ? '1 OS' : '$qtdOs OS',
                        style: TextStyle(
                          color: selecionado
                              ? Colors.white70
                              : AppCores.textoSecundario,
                          fontSize: 9.5,
                          height: 1.1,
                        ),
                      ),
                  ],
                ),
                if (feriados.isNotEmpty)
                  Positioned(
                    top: 4,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final f in feriados)
                          Container(
                            width: 5,
                            height: 5,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                              color: selecionado
                                  ? Colors.white
                                  : corDoFeriado(f.tipo),
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (feriados.isNotEmpty) {
      celula = Tooltip(message: descricaoFeriados(feriados), child: celula);
    }

    return celula;
  }
}
