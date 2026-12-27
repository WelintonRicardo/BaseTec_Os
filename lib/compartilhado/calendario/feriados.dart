/// ======================================================
/// FERIADOS DO BRASIL
/// ======================================================
///
/// - Nacionais: calculados (fixos + os que dependem da Páscoa).
/// - Estaduais: lista base por UF (datas fixas mais conhecidas).
/// - Estaduais/municipais da base: cadastrados pelo gestor
///   na tabela feriados_locais.

enum TipoFeriado { nacional, estadual, municipal }

class Feriado {
  final DateTime data;
  final String nome;
  final TipoFeriado tipo;

  /// Preenchidos só nos feriados cadastrados pelo gestor.
  final String? id;
  final bool recorrente;

  const Feriado({
    required this.data,
    required this.nome,
    required this.tipo,
    this.id,
    this.recorrente = false,
  });

  String get rotuloTipo {
    switch (tipo) {
      case TipoFeriado.nacional:
        return 'Feriado nacional';
      case TipoFeriado.estadual:
        return 'Feriado estadual';
      case TipoFeriado.municipal:
        return 'Feriado municipal';
    }
  }
}

DateTime _pascoa(int ano) {
  final a = ano % 19;
  final b = ano ~/ 100;
  final c = ano % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final mes = (h + l - 7 * m + 114) ~/ 31;
  final dia = ((h + l - 7 * m + 114) % 31) + 1;

  return DateTime(ano, mes, dia);
}

List<Feriado> feriadosNacionais(int ano) {
  Feriado f(DateTime d, String nome) =>
      Feriado(data: d, nome: nome, tipo: TipoFeriado.nacional);

  final pascoa = _pascoa(ano);

  return [
    f(DateTime(ano, 1, 1), 'Confraternização Universal'),
    f(pascoa.subtract(const Duration(days: 48)), 'Carnaval (segunda)'),
    f(pascoa.subtract(const Duration(days: 47)), 'Carnaval (terça)'),
    f(pascoa.subtract(const Duration(days: 2)), 'Sexta-feira Santa'),
    f(DateTime(ano, 4, 21), 'Tiradentes'),
    f(DateTime(ano, 5, 1), 'Dia do Trabalho'),
    f(pascoa.add(const Duration(days: 60)), 'Corpus Christi'),
    f(DateTime(ano, 9, 7), 'Independência do Brasil'),
    f(DateTime(ano, 10, 12), 'Nossa Senhora Aparecida'),
    f(DateTime(ano, 11, 2), 'Finados'),
    f(DateTime(ano, 11, 15), 'Proclamação da República'),
    if (ano >= 2024) f(DateTime(ano, 11, 20), 'Consciência Negra'),
    f(DateTime(ano, 12, 25), 'Natal'),
  ];
}

class _Fixo {
  final int mes;
  final int dia;
  final String nome;

  const _Fixo(this.mes, this.dia, this.nome);
}

/// Datas fixas de feriados estaduais mais conhecidas, por UF.
/// Confira a sua UF e complemente em "Feriados da base".
const Map<String, List<_Fixo>> _feriadosEstaduais = {
  'AC': [_Fixo(6, 15, 'Aniversário do Acre')],
  'AL': [_Fixo(9, 16, 'Emancipação Política de Alagoas')],
  'AM': [_Fixo(9, 5, 'Elevação do Amazonas à Província')],
  'AP': [
    _Fixo(3, 19, 'São José, padroeiro do Amapá'),
    _Fixo(9, 13, 'Criação do Território do Amapá'),
  ],
  'BA': [_Fixo(7, 2, 'Independência da Bahia')],
  'CE': [_Fixo(3, 25, 'Data Magna do Ceará')],
  'DF': [_Fixo(11, 30, 'Dia do Evangélico')],
  'MA': [_Fixo(7, 28, 'Adesão do Maranhão à Independência')],
  'MS': [_Fixo(10, 11, 'Criação do Estado de Mato Grosso do Sul')],
  'PA': [_Fixo(8, 15, 'Adesão do Grão-Pará à Independência')],
  'PB': [_Fixo(8, 5, 'Fundação do Estado da Paraíba')],
  'PE': [_Fixo(3, 6, 'Revolução Pernambucana')],
  'PI': [_Fixo(10, 19, 'Dia do Piauí')],
  'PR': [_Fixo(12, 19, 'Emancipação Política do Paraná')],
  'RJ': [_Fixo(4, 23, 'Dia de São Jorge')],
  'RN': [_Fixo(10, 3, 'Mártires de Cunhaú e Uruaçu')],
  'RO': [_Fixo(1, 4, 'Criação do Estado de Rondônia')],
  'RR': [_Fixo(10, 5, 'Criação do Estado de Roraima')],
  'RS': [_Fixo(9, 20, 'Revolução Farroupilha')],
  'SC': [_Fixo(8, 11, 'Dia de Santa Catarina')],
  'SE': [_Fixo(7, 8, 'Autonomia Política de Sergipe')],
  'SP': [_Fixo(7, 9, 'Revolução Constitucionalista')],
  'TO': [_Fixo(10, 5, 'Criação do Estado do Tocantins')],
};

List<Feriado> feriadosEstaduaisDoDia(String? uf, DateTime dia) {
  if (uf == null) return const [];

  final lista = _feriadosEstaduais[uf.toUpperCase()] ?? const [];

  return [
    for (final x in lista)
      if (x.mes == dia.month && x.dia == dia.day)
        Feriado(
          data: DateTime(dia.year, x.mes, x.dia),
          nome: x.nome,
          tipo: TipoFeriado.estadual,
        ),
  ];
}

const Map<String, String> _nomeParaUf = {
  'acre': 'AC',
  'alagoas': 'AL',
  'amapa': 'AP',
  'amazonas': 'AM',
  'bahia': 'BA',
  'ceara': 'CE',
  'distrito federal': 'DF',
  'espirito santo': 'ES',
  'goias': 'GO',
  'maranhao': 'MA',
  'mato grosso': 'MT',
  'mato grosso do sul': 'MS',
  'minas gerais': 'MG',
  'para': 'PA',
  'paraiba': 'PB',
  'parana': 'PR',
  'pernambuco': 'PE',
  'piaui': 'PI',
  'rio de janeiro': 'RJ',
  'rio grande do norte': 'RN',
  'rio grande do sul': 'RS',
  'rondonia': 'RO',
  'roraima': 'RR',
  'santa catarina': 'SC',
  'sao paulo': 'SP',
  'sergipe': 'SE',
  'tocantins': 'TO',
};

String _semAcento(String s) => s
    .toLowerCase()
    .trim()
    .replaceAll(RegExp('[áàâãä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[íìîï]'), 'i')
    .replaceAll(RegExp('[óòôõö]'), 'o')
    .replaceAll(RegExp('[úùûü]'), 'u')
    .replaceAll('ç', 'c');

/// Aceita "SP", "sp" ou "São Paulo".
String? normalizarUf(dynamic valor) {
  final texto = (valor ?? '').toString().trim();

  if (texto.isEmpty) return null;

  if (texto.length == 2) return texto.toUpperCase();

  return _nomeParaUf[_semAcento(texto)];
}
