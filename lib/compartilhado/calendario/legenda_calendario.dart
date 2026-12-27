import 'package:flutter/material.dart';

import '../tema_cores.dart';
import 'feriados.dart';
import 'cores_calendario.dart';

/// Legenda das cores do calendário.
class LegendaCalendario extends StatelessWidget {
  final bool compacta;

  const LegendaCalendario({super.key, this.compacta = false});

  @override
  Widget build(BuildContext context) {
    final cores = <Color>[
      AppCores.calendarioDiaSemana,
      AppCores.calendarioSabado,
      AppCores.calendarioDomingo,
      corDoFeriado(TipoFeriado.nacional),
      corDoFeriado(TipoFeriado.estadual),
      corDoFeriado(TipoFeriado.municipal),
    ];

    const nomes = [
      'Dia de semana',
      'Sábado',
      'Domingo',
      'Nacional',
      'Estadual',
      'Municipal',
    ];

    return Wrap(
      spacing: compacta ? 10 : 14,
      runSpacing: 6,
      children: [
        for (var i = 0; i < nomes.length; i++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: cores[i], shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                nomes[i],
                style: TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: compacta ? 10 : 11,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
