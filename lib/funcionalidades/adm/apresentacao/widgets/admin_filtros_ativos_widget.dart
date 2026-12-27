import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/utils/cartao_os.dart';
import 'busca_filtro_os.dart';
import 'filtro_os_painel.dart';

/// Mostra "Mostrando X de Y OS" e uma etiqueta para cada filtro ativo,
/// que pode ser removida com um toque. Coloque abaixo da barra de busca
/// (no corpo da tela, não dentro da AppBar).
class AdminFiltrosAtivosWidget extends StatelessWidget {
  final FiltroOS filtro;
  final ValueChanged<FiltroOS> onChanged;

  /// Total de OS carregadas e quantas estão sendo exibidas.
  final int total;
  final int exibidas;

  /// Texto digitado na busca (usado só para decidir se mostra a faixa).
  final String termoBusca;

  const AdminFiltrosAtivosWidget({
    super.key,
    required this.filtro,
    required this.onChanged,
    required this.total,
    required this.exibidas,
    this.termoBusca = '',
  });

  @override
  Widget build(BuildContext context) {
    final buscando = termoBusca.trim().isNotEmpty;

    if (!filtro.ativo && !buscando) return const SizedBox.shrink();

    final etiquetas = <Widget>[
      if (filtro.cartao != null) ...[
        _etiqueta(
          rotuloCartaoOS(filtro.cartao!),
          () => onChanged(filtro.copiar(cartao: null)),
        ),
        if (filtro.cartao != CartaoOS.atrasadas) ...[
          _periodoCartao('Este mês', true),
          _periodoCartao('Últimos 90 dias', false),
        ],
      ],
      for (final status in filtro.status)
        _etiqueta(
          'Status: ${rotuloStatusOS(status)}',
          () => onChanged(
            filtro.copiar(status: {...filtro.status}..remove(status)),
          ),
        ),
      if (filtro.periodo != null)
        _etiqueta(
          'Data: ${rotuloPeriodoOS(filtro.periodo!)}',
          () => onChanged(filtro.copiar(periodo: null)),
        ),
      if (filtro.tecnico != null)
        _etiqueta(
          'Técnico: ${filtro.tecnico}',
          () => onChanged(filtro.copiar(tecnico: null)),
        ),
      if (filtro.seguradora != null)
        _etiqueta(
          'Seguradora: ${filtro.seguradora}',
          () => onChanged(filtro.copiar(seguradora: null)),
        ),
      if (filtro.tipoServico != null)
        _etiqueta(
          'Serviço: ${filtro.tipoServico}',
          () => onChanged(filtro.copiar(tipoServico: null)),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            exibidas == 1
                ? 'Mostrando 1 de $total OS'
                : 'Mostrando $exibidas de $total OS',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12.5,
            ),
          ),
          ...etiquetas,
          if (filtro.ativo)
            TextButton(
              onPressed: () => onChanged(FiltroOS.vazio),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
              ),
              child: Text(
                filtro.cartao != null
                    ? 'Voltar para a agenda'
                    : 'Limpar filtros',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }

  // Período da lista aberta por um card: o mês (igual ao card) ou os 90 dias.
  Widget _periodoCartao(String texto, bool soMes) {
    final ativo = filtro.cartaoSoMes == soMes;

    return ChoiceChip(
      label: Text(texto),
      selected: ativo,
      showCheckmark: false,
      onSelected: (_) => onChanged(filtro.copiar(cartaoSoMes: soMes)),
      backgroundColor: AppCores.fundoEscuro,
      selectedColor: AppCores.primaria,
      side: BorderSide(
        color: ativo ? AppCores.primaria : AppCores.bordaEscura,
      ),
      labelStyle: TextStyle(
        color: ativo ? Colors.white : AppCores.textoSecundario,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _etiqueta(String texto, VoidCallback aoRemover) {
    return InputChip(
      label: Text(texto),
      onDeleted: aoRemover,
      deleteIcon: const Icon(Icons.close_rounded, size: 16),
      deleteIconColor: AppCores.primaria,
      backgroundColor: AppCores.primaria.withValues(alpha: 0.14),
      side: BorderSide(color: AppCores.primaria.withValues(alpha: 0.45)),
      labelStyle: const TextStyle(
        color: AppCores.textoBranco,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}