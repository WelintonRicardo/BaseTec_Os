import 'package:flutter/material.dart';

import '../tema_cores.dart';
import 'feriados.dart';

/// Cor de cada tipo de feriado (vem do tema_cores).
Color corDoFeriado(TipoFeriado tipo) {
  switch (tipo) {
    case TipoFeriado.nacional:
      return AppCores.calendarioFeriadoNacional;
    case TipoFeriado.estadual:
      return AppCores.calendarioFeriadoEstadual;
    case TipoFeriado.municipal:
      return AppCores.calendarioFeriadoMunicipal;
  }
}

/// Cor do dia. Prioridade: feriado nacional, estadual, municipal,
/// domingo, sábado, dia de semana.
Color corDoDia(DateTime dia, List<Feriado> feriados) {
  for (final tipo in TipoFeriado.values) {
    if (feriados.any((f) => f.tipo == tipo)) return corDoFeriado(tipo);
  }

  if (dia.weekday == DateTime.sunday) return AppCores.calendarioDomingo;

  if (dia.weekday == DateTime.saturday) return AppCores.calendarioSabado;

  return AppCores.calendarioDiaSemana;
}

/// Texto do tooltip: "Feriado municipal: Aniversário da cidade".
String descricaoFeriados(List<Feriado> feriados) {
  return feriados.map((f) => '${f.rotuloTipo}: ${f.nome}').join('\n');
}
