
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/despesas_controller.dart';

class FiltrosDespesas extends StatelessWidget {
  final DespesasController controller;

  const FiltrosDespesas({
    super.key,
    required this.controller,
  });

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

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final mobile = largura < 850;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.filter_list_rounded,
                color: AppCores.primaria,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Filtros de despesas',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: controller.limparFiltros,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('Limpar'),
                style: TextButton.styleFrom(
                  foregroundColor: AppCores.textoCinza,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _campo(
                largura: mobile ? largura - 82 : 170,
                titulo: 'Período',
                child: _dropdown(
                  valor: controller.periodicidade,
                  itens: const [
                    'dia',
                    'mensal',
                    'anual',
                  ],
                  rotulos: const {
                    'dia': 'Dia',
                    'mensal': 'Mês',
                    'anual': 'Ano',
                  },
                  onChanged: (valor) {
                    if (valor != null) {
                      controller.selecionarPeriodicidade(valor);
                    }
                  },
                ),
              ),

              _campo(
                largura: mobile ? largura - 82 : 190,
                titulo: controller.periodicidade == 'dia'
                    ? 'Data'
                    : controller.periodicidade == 'anual'
                        ? 'Ano'
                        : 'Mês',
                child: _seletorPeriodo(context),
              ),

              _campo(
                largura: mobile ? largura - 82 : 190,
                titulo: 'Categoria',
                child: _dropdown(
                  valor: controller.categoriaSelecionada,
                  itens: controller.categorias,
                  onChanged: controller.selecionarCategoria,
                ),
              ),

              _campo(
                largura: mobile ? largura - 82 : 190,
                titulo: 'Técnico',
                child: _dropdown(
                  valor: controller.tecnicoSelecionado,
                  itens: controller.tecnicos,
                  onChanged: controller.selecionarTecnico,
                ),
              ),

              _campo(
                largura: mobile ? largura - 82 : 190,
                titulo: 'Status',
                child: _dropdown(
                  valor: controller.statusSelecionado,
                  itens: controller.statusDisponiveis,
                  onChanged: controller.selecionarStatus,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _seletorPeriodo(BuildContext context) {
    if (controller.periodicidade == 'dia') {
      return InkWell(
        onTap: () async {
          final data = await showDatePicker(
            context: context,
            initialDate: controller.dataReferencia,
            firstDate: DateTime(2020),
            lastDate: DateTime(2100),
            builder: (context, child) {
              return Theme(
                data: Theme.of(context).copyWith(
                  colorScheme: const ColorScheme.dark(
                    primary: AppCores.primaria,
                    surface: AppCores.fundoEscuro,
                  ),
                ),
                child: child!,
              );
            },
          );

          if (data != null) {
            controller.selecionarData(data);
          }
        },
        child: _valorPeriodo(
          '${controller.dataReferencia.day.toString().padLeft(2, '0')}/'
          '${controller.dataReferencia.month.toString().padLeft(2, '0')}/'
          '${controller.dataReferencia.year}',
          Icons.calendar_month_rounded,
        ),
      );
    }

    if (controller.periodicidade == 'anual') {
      return _dropdown(
        valor: controller.dataReferencia.year.toString(),
        itens: List.generate(
          11,
          (index) => (DateTime.now().year - 5 + index).toString(),
        ),
        onChanged: (valor) {
          if (valor != null) {
            controller.selecionarAno(int.parse(valor));
          }
        },
      );
    }

    return _dropdown(
      valor: controller.dataReferencia.month.toString(),
      itens: List.generate(12, (index) => '${index + 1}'),
      rotulos: {
        for (int i = 0; i < 12; i++) '${i + 1}': _meses[i],
      },
      onChanged: (valor) {
        if (valor != null) {
          controller.selecionarMes(int.parse(valor));
        }
      },
    );
  }

  Widget _campo({
    required double largura,
    required String titulo,
    required Widget child,
  }) {
    return SizedBox(
      width: largura.clamp(150, 220).toDouble(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoCinza,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _dropdown({
    required String valor,
    required List<String> itens,
    required ValueChanged<String?> onChanged,
    Map<String, String> rotulos = const {},
  }) {
    final valorValido = itens.contains(valor) ? valor : itens.first;

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: valorValido,
          isExpanded: true,
          dropdownColor: AppCores.fundoEscuro,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppCores.textoCinza,
          ),
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 13,
          ),
          items: itens.map((item) {
            return DropdownMenuItem<String>(
              value: item,
              child: Text(
                rotulos[item] ?? item,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _valorPeriodo(String valor, IconData icone) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              valor,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 13,
              ),
            ),
          ),
          Icon(
            icone,
            color: AppCores.textoCinza,
            size: 18,
          ),
        ],
      ),
    );
  }
}

