
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/contas_recorrentes_controller.dart';

class FiltrosFrequenciaWidget extends StatelessWidget {
  final FiltroFrequenciaConta filtroSelecionado;
  final ValueChanged<FiltroFrequenciaConta> onFiltroAlterado;

  const FiltrosFrequenciaWidget({
    super.key,
    required this.filtroSelecionado,
    required this.onFiltroAlterado,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 9,
      runSpacing: 9,
      children: [
        _botaoFiltro(
          titulo: 'Todas',
          filtro: FiltroFrequenciaConta.todas,
        ),
        _botaoFiltro(
          titulo: 'Semanais',
          filtro: FiltroFrequenciaConta.semanal,
        ),
        _botaoFiltro(
          titulo: 'Quinzenais',
          filtro: FiltroFrequenciaConta.quinzenal,
        ),
        _botaoFiltro(
          titulo: 'Mensais',
          filtro: FiltroFrequenciaConta.mensal,
        ),
        _botaoFiltro(
          titulo: 'Anuais',
          filtro: FiltroFrequenciaConta.anual,
        ),
        _botaoFiltro(
          titulo: 'Recorrentes',
          filtro: FiltroFrequenciaConta.recorrente,
        ),
      ],
    );
  }

  Widget _botaoFiltro({
    required String titulo,
    required FiltroFrequenciaConta filtro,
  }) {
    final selecionado = filtroSelecionado == filtro;

    return ChoiceChip(
      label: Text(titulo),
      selected: selecionado,
      onSelected: (_) => onFiltroAlterado(filtro),
      selectedColor: Colors.blueAccent.withValues(alpha: 0.20),
      backgroundColor: AppCores.cardEscuro,
      side: BorderSide(
        color: selecionado
            ? Colors.blueAccent
            : AppCores.bordaEscura,
      ),
      labelStyle: TextStyle(
        color: selecionado
            ? Colors.blueAccent
            : AppCores.textoSecundario,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
