/// ======================================================
/// FILTRO "OS DO MÊS"
/// ======================================================
///
/// Regra única usada pelo painel do técnico e pelo painel
/// administrativo, para os dois sempre contarem igual.
///
/// A data de referência de uma OS é o início da janela
/// agendada. Se ela não existir, usa a data do agendamento
/// e, por último, a data de criação.

const List<String> _camposData = [
  'janela_inicio_agendada',
  'data_agendada',
  'created_at',
  'criado_em',
];

const List<String> _nomesMeses = [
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

/// Data de referência da OS no horário local, ou null se não houver.
DateTime? dataReferenciaOS(Map<String, dynamic> os) {
  for (final campo in _camposData) {
    final valor = os[campo];

    if (valor == null) continue;

    final data = DateTime.tryParse(valor.toString());

    if (data != null) return data.toLocal();
  }

  return null;
}

/// True quando a OS pertence ao mês de [mes] (padrão: mês atual).
bool osDoMes(Map<String, dynamic> os, [DateTime? mes]) {
  final ref = mes ?? DateTime.now();
  final data = dataReferenciaOS(os);

  if (data == null) return false;

  return data.year == ref.year && data.month == ref.month;
}

/// Ex.: "dezembro de 2026".
String nomeDoMes([DateTime? mes]) {
  final ref = mes ?? DateTime.now();

  return '${_nomesMeses[ref.month - 1]} de ${ref.year}';
}
