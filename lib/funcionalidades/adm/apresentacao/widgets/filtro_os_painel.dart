import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import 'busca_filtro_os.dart';

/// Abre o painel de filtros: janela no desktop e folha na parte de baixo
/// no celular. Devolve o filtro escolhido, ou null se a pessoa fechar.
Future<FiltroOS?> mostrarFiltroOS(
  BuildContext context, {
  required FiltroOS atual,
  required OpcoesFiltroOS opcoes,
}) {
  final altura = MediaQuery.of(context).size.height;
  final largo = MediaQuery.of(context).size.width >= 700;

  if (largo) {
    return showDialog<FiltroOS>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: AppCores.cardEscuro,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: altura * 0.86),
          child: _PainelFiltro(atual: atual, opcoes: opcoes),
        ),
      ),
    );
  }

  return showModalBottomSheet<FiltroOS>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppCores.cardEscuro,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: altura * 0.88),
        child: _PainelFiltro(atual: atual, opcoes: opcoes),
      ),
    ),
  );
}

String _data(DateTime data) {
  final dia = data.day.toString().padLeft(2, '0');
  final mes = data.month.toString().padLeft(2, '0');

  return '$dia/$mes';
}

/// Texto curto do período para exibir em botões e etiquetas.
String rotuloPeriodoOS(DateTimeRange periodo) {
  if (PeriodosOS.iguais(periodo, PeriodosOS.hoje())) return 'Hoje';
  if (PeriodosOS.iguais(periodo, PeriodosOS.amanha())) return 'Amanhã';
  if (PeriodosOS.iguais(periodo, PeriodosOS.estaSemana())) {
    return 'Esta semana';
  }
  if (PeriodosOS.iguais(periodo, PeriodosOS.esteMes())) return 'Este mês';

  final inicio = _data(periodo.start);
  final fim = _data(periodo.end);

  return inicio == fim ? inicio : '$inicio a $fim';
}

class _PainelFiltro extends StatefulWidget {
  final FiltroOS atual;
  final OpcoesFiltroOS opcoes;

  const _PainelFiltro({required this.atual, required this.opcoes});

  @override
  State<_PainelFiltro> createState() => _PainelFiltroState();
}

class _PainelFiltroState extends State<_PainelFiltro> {
  late FiltroOS _rascunho;

  @override
  void initState() {
    super.initState();

    _rascunho = widget.atual;
  }

  // ===================================================
  // AÇÕES
  // ===================================================

  void _alternarStatus(String status, bool marcado) {
    final novo = {..._rascunho.status};

    if (marcado) {
      novo.add(status);
    } else {
      novo.remove(status);
    }

    setState(() => _rascunho = _rascunho.copiar(status: novo));
  }

  Future<void> _escolherPeriodoPersonalizado() async {
    final agora = DateTime.now();

    final escolhido = await showDateRangePicker(
      context: context,
      firstDate: DateTime(agora.year - 3),
      lastDate: DateTime(agora.year + 3, 12, 31),
      initialDateRange: _rascunho.periodo,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppCores.primaria,
                ),
          ),
          child: child!,
        );
      },
    );

    if (escolhido == null || !mounted) return;

    setState(() => _rascunho = _rascunho.copiar(periodo: escolhido));
  }

  // ===================================================
  // TELA
  // ===================================================

  @override
  Widget build(BuildContext context) {
    final opcoes = widget.opcoes;

    final aplicados = _rascunho.quantidade;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 10, 6),
          child: Row(
            children: [
              const Icon(Icons.tune_rounded, color: AppCores.primaria),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Filtrar ordens de serviço',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Fechar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppCores.textoSecundario,
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _titulo('Status'),
                if (opcoes.status.isEmpty)
                  const Text(
                    'Nenhum status disponível.',
                    style: TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 12,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final status in opcoes.status)
                        FilterChip(
                          label: Text(rotuloStatusOS(status)),
                          selected: _rascunho.status.contains(status),
                          onSelected: (marcado) =>
                              _alternarStatus(status, marcado),
                          showCheckmark: false,
                          selectedColor:
                              AppCores.primaria.withValues(alpha: 0.28),
                          backgroundColor: AppCores.superficie,
                          side: BorderSide(
                            color: _rascunho.status.contains(status)
                                ? AppCores.primaria
                                : AppCores.bordaEscura,
                          ),
                          labelStyle: TextStyle(
                            color: _rascunho.status.contains(status)
                                ? AppCores.textoBranco
                                : AppCores.textoSecundario,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 22),
                _titulo('Data do agendamento'),
                _buildPeriodos(),
                if (opcoes.tecnicos.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _titulo('Técnico'),
                  _dropdown(
                    itens: opcoes.tecnicos,
                    valor: _rascunho.tecnico,
                    onChanged: (v) => setState(
                      () => _rascunho = _rascunho.copiar(tecnico: v),
                    ),
                  ),
                ],
                if (opcoes.seguradoras.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _titulo('Seguradora'),
                  _dropdown(
                    itens: opcoes.seguradoras,
                    valor: _rascunho.seguradora,
                    onChanged: (v) => setState(
                      () => _rascunho = _rascunho.copiar(seguradora: v),
                    ),
                  ),
                ],
                if (opcoes.tiposServico.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _titulo('Tipo de serviço'),
                  _dropdown(
                    itens: opcoes.tiposServico,
                    valor: _rascunho.tipoServico,
                    onChanged: (v) => setState(
                      () => _rascunho = _rascunho.copiar(tipoServico: v),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: AppCores.bordaEscura),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              TextButton(
                onPressed: aplicados == 0
                    ? null
                    : () => setState(() => _rascunho = FiltroOS.vazio),
                child: const Text('Limpar tudo'),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, _rascunho),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  aplicados == 0
                      ? 'Aplicar'
                      : 'Aplicar ($aplicados)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ===================================================
  // BLOCOS
  // ===================================================

  Widget _titulo(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoSecundario,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildPeriodos() {
    final periodo = _rascunho.periodo;

    final predefinidos = <({String rotulo, DateTimeRange intervalo})>[
      (rotulo: 'Hoje', intervalo: PeriodosOS.hoje()),
      (rotulo: 'Amanhã', intervalo: PeriodosOS.amanha()),
      (rotulo: 'Esta semana', intervalo: PeriodosOS.estaSemana()),
      (rotulo: 'Este mês', intervalo: PeriodosOS.esteMes()),
    ];

    final ehPredefinido =
        predefinidos.any((p) => PeriodosOS.iguais(periodo, p.intervalo));

    final personalizado = periodo != null && !ehPredefinido;

    Widget opcao({
      required String rotulo,
      required bool selecionado,
      required VoidCallback aoTocar,
    }) {
      return ChoiceChip(
        label: Text(rotulo),
        selected: selecionado,
        onSelected: (_) => aoTocar(),
        showCheckmark: false,
        selectedColor: AppCores.primaria.withValues(alpha: 0.28),
        backgroundColor: AppCores.superficie,
        side: BorderSide(
          color: selecionado ? AppCores.primaria : AppCores.bordaEscura,
        ),
        labelStyle: TextStyle(
          color: selecionado
              ? AppCores.textoBranco
              : AppCores.textoSecundario,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        opcao(
          rotulo: 'Qualquer data',
          selecionado: periodo == null,
          aoTocar: () => setState(
            () => _rascunho = _rascunho.copiar(periodo: null),
          ),
        ),
        for (final p in predefinidos)
          opcao(
            rotulo: p.rotulo,
            selecionado: PeriodosOS.iguais(periodo, p.intervalo),
            aoTocar: () => setState(
              () => _rascunho = _rascunho.copiar(periodo: p.intervalo),
            ),
          ),
        opcao(
          rotulo: personalizado
              ? rotuloPeriodoOS(periodo!)
              : 'Escolher datas...',
          selecionado: personalizado,
          aoTocar: _escolherPeriodoPersonalizado,
        ),
      ],
    );
  }

  Widget _dropdown({
    required List<String> itens,
    required String? valor,
    required ValueChanged<String?> onChanged,
  }) {
    // Garante que o valor atual exista na lista (evita erro do Dropdown).
    final lista = [...itens];

    if (valor != null && !lista.contains(valor)) lista.add(valor);

    OutlineInputBorder borda(Color cor) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: cor),
      );
    }

    return DropdownButtonFormField<String>(
      value: valor ?? '',
      isExpanded: true,
      dropdownColor: AppCores.cardEscuro,
      iconEnabledColor: AppCores.textoSecundario,
      style: const TextStyle(color: AppCores.textoBranco, fontSize: 14),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppCores.superficie,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        enabledBorder: borda(AppCores.bordaEscura),
        focusedBorder: borda(AppCores.primaria),
      ),
      items: [
        const DropdownMenuItem<String>(value: '', child: Text('Todos')),
        for (final item in lista)
          DropdownMenuItem<String>(
            value: item,
            child: Text(item, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => onChanged((v == null || v.isEmpty) ? null : v),
    );
  }
}